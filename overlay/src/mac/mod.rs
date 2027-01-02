//! The part that touches macOS. Everything is looked up while running, so this
//! library loads into any program and does nothing where it has no business.
mod boost;
mod large;
mod report;
mod stalls;
mod sys;
mod ui;
mod versus;

use crate::pace::{Hold, Limiter, Meter, Waits};
use objc2::rc::Retained;
use objc2::runtime::{AnyClass, AnyObject, Imp, Sel};
use objc2::{class, msg_send, sel};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicPtr, AtomicU64, AtomicU8, AtomicUsize, Ordering::Relaxed};
use std::sync::{Condvar, Mutex, MutexGuard, OnceLock};
use sys::{now, Obj};

pub struct Setup { folder: PathBuf, mode: String, setup: String, modes: String, sizes: String, versus: String, trial: bool }
static SETUP: OnceLock<Setup> = OnceLock::new();
fn setup() -> &'static Setup { SETUP.get().expect("set at the start") }

/// The layer that the game draws to, and what is known about it.
static LAYER: Mutex<Option<Obj>> = Mutex::new(None);
static LAYER_AT: AtomicPtr<AnyObject> = AtomicPtr::new(std::ptr::null_mut());
static GAME: Mutex<Option<Meter>> = Mutex::new(None);
static WAITS: Mutex<Option<Waits>> = Mutex::new(None);
static LIMITER: Mutex<Limiter> = Mutex::new(Limiter { next: 0.0 });
/// Frame Boost.
static BOOST: AtomicBool = AtomicBool::new(false);
/// The upscaler.
static SHARP: AtomicBool = AtomicBool::new(false);
/// Pixels per point of the screen, as an f64's bits. Retina until known better.
static SCALE: AtomicU64 = AtomicU64::new(0x4000_0000_0000_0000);
/// 0: off, 1: as far as it costs no frames, 2: in any case.
static QUICK: AtomicU8 = AtomicU8::new(0);
/// The game does not wait for the screen to refresh.
static FREE: AtomicBool = AtomicBool::new(false);
static LIMIT: AtomicU64 = AtomicU64::new(0);
static HZ: AtomicU64 = AtomicU64::new(60);

/// Keeps the game's pictures from waiting in line, and says when one is done.
static HOLD: (Mutex<Option<Hold>>, Condvar) = (Mutex::new(None), Condvar::new());
/// Apple's translator needs that from here. Winepress's engine does it by itself, and
/// DXVK has a setting for it.
fn holds() -> bool { QUICK.load(Relaxed) != 0 && SETUP.get().is_some_and(|s| s.mode == "d3dmetal") }

fn boost_on() -> bool { BOOST.load(Relaxed) && !versus::running() }
/// Whether the game's pictures are needed.
fn wanted() -> bool { SHARP.load(Relaxed) || boost::raising() || (boost_on() && !boost::resting()) }

/// A panic elsewhere must not take the game along.
fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> { m.lock().unwrap_or_else(|e| e.into_inner()) }
fn guarded(f: impl FnOnce()) { let _ = std::panic::catch_unwind(std::panic::AssertUnwindSafe(f)); }

/// Notes a step that worked, or did not, for the report. Each one once.
fn note(what: &str) {
    static SAID: Mutex<Vec<String>> = Mutex::new(Vec::new());
    let mut said = lock(&SAID);
    if said.iter().any(|s| s == what) { return; }
    said.push(what.into());
    use std::io::Write;
    if let Ok(mut f) = std::fs::OpenOptions::new().append(true).create(true).open(setup().folder.join("overlay.log")) {
        let _ = writeln!(f, "{what}");
    }
}

#[used]
#[cfg_attr(target_os = "macos", link_section = "__DATA,__mod_init_func")]
#[cfg_attr(target_os = "linux", link_section = ".init_array")] // for tests
static START: extern "C" fn() = start;

extern "C" fn start() {
    let env = |k: &str| std::env::var(k).unwrap_or_default();
    let folder = PathBuf::from(env("WINEPRESS_GAME"));
    let program = std::env::current_exe().ok().and_then(|p| p.file_name().map(|n| n.to_string_lossy().into_owned())).unwrap_or_default();
    if !program.starts_with("wine") || program.starts_with("wineserver") || !folder.is_absolute() || !folder.is_dir() { return; }
    let _ = SETUP.set(Setup { folder, mode: env("WINEPRESS_MODE"), setup: env("WINEPRESS_SETUP"), modes: env("WINEPRESS_MODES"), sizes: env("WINEPRESS_SIZES"), versus: env("WINEPRESS_VERSUS"), trial: env("WINEPRESS_TRIAL") == "1" });
    versus::start();
    let _ = std::thread::Builder::new().name("winepress".into()).spawn(|| {
        // Wine loads its Mac part only once a program opens a window.
        let app = loop {
            if let Some(c) = AnyClass::get(c"WineApplication") { break c; }
            std::thread::sleep(std::time::Duration::from_millis(200));
        };
        guarded(|| {
            note("loaded");
            if ui::install(app) && install_layer() { note("menu ready"); } else { note("menu failed: this version of macOS or Wine is different"); }
        });
        loop {
            guarded(|| objc2::rc::autoreleasepool(|_| ui::tick()));
            guarded(stalls::tick);
            std::thread::sleep(std::time::Duration::from_millis(500));
        }
    });
}

type Next = unsafe extern "C-unwind" fn(*mut AnyObject, Sel) -> *mut AnyObject;
static NEXT: OnceLock<Next> = OnceLock::new();

fn install_layer() -> bool {
    let Some(class) = AnyClass::get(c"CAMetalLayer") else { return false };
    let Some(method) = class.instance_method(sel!(nextDrawable)) else { return false };
    unsafe {
        // Stored first: the game may call it from another thread right away.
        let _ = NEXT.set(std::mem::transmute::<Imp, Next>(method.implementation()));
        method.set_implementation(std::mem::transmute::<Next, Imp>(next_drawable));
    }
    true
}

/// The game asks for its next picture to draw on.
unsafe extern "C-unwind" fn next_drawable(this: *mut AnyObject, sel: Sel) -> *mut AnyObject {
    let original = NEXT.get().expect("set before use");
    if boost::is_ours(this) { return original(this, sel); }
    guarded(|| before_frame(this));
    if this == LAYER_AT.load(Relaxed) { report::frame(); stalls::frame(now()); }
    let asked = now();
    let got = original(this, sel);
    if !got.is_null() {
        guarded(|| {
            lock(&WAITS).get_or_insert_default().tick(asked, now());
            lock(&GAME).get_or_insert_default().tick(now());
            // Tells Winepress that the game really runs: past any error window.
            static DRAWN: AtomicUsize = AtomicUsize::new(0);
            if DRAWN.load(Relaxed) < 90 && DRAWN.fetch_add(1, Relaxed) == 89 { let _ = std::fs::write(setup().folder.join("drawn"), "1"); }
        });
    }
    got
}

unsafe fn before_frame(layer: *mut AnyObject) {
    hurry();
    if LAYER_AT.load(Relaxed) != layer {
        let Some(kept) = Retained::retain(layer) else { return };
        *lock(&LAYER) = Some(Obj(kept));
        LAYER_AT.store(layer, Relaxed);
        note("draws with Metal");
        // Winepress looks at this process to tell what holds it up.
        let _ = std::fs::write(setup().folder.join("pid"), std::process::id().to_string());
        stay_awake();
        stalls::watch(layer);
    }
    let mut limit = f64::from_bits(LIMIT.load(Relaxed));
    // Our layer covers the game's, so waiting for the screen only costs time. More
    // than the screen can show would be a waste, though.
    let free = versus::running(); // as fast as it can
    let covered = boost::covers() || FREE.load(Relaxed) || free;
    if free { limit = 0.0; } else if covered { let hz = HZ.load(Relaxed) as f64; limit = if limit > 0.0 { limit.min(hz) } else { hz }; }
    // Looked at for every frame: Winepress's engine asks not to wait whenever the size
    // changes, and a picture that is swapped halfway down the screen looks torn.
    let waits: bool = msg_send![layer, displaySyncEnabled];
    if waits == covered { let _: () = msg_send![layer, setDisplaySyncEnabled: !covered]; }
    if limit > 0.0 {
        let came = now();
        let at = lock(&LIMITER).wait_until(came, limit);
        sys::sleep_until(at);
    }
    if wanted() { boost::prepare(layer); }
    if holds() { boost::hook(layer); }
}

/// The game handed a picture over. Waits until the graphics chip is done with the ones
/// before it, so that what the game does next is not outdated once it is drawn.
fn hold_back() {
    let mut hold = lock(&HOLD.0);
    let came = now();
    let h = hold.get_or_insert_default();
    h.always = QUICK.load(Relaxed) == 2;
    let until = came + h.patience(came);
    while until > came && hold.as_ref().is_some_and(|h| h.full()) {
        let left = until - now();
        if left <= 0.0 { if let Some(h) = hold.as_mut() { h.gave_up(); } break; }
        hold = HOLD.1.wait_timeout(hold, std::time::Duration::from_secs_f64(left)).unwrap_or_else(|e| e.into_inner()).0;
    }
    if let Some(h) = hold.as_mut() {
        h.went_on(now(), now() - came);
        static SETTLED: AtomicU64 = AtomicU64::new(0);
        let to = h.settled();
        if to > 0 && SETTLED.swap(to, Relaxed) != to { note(&format!("Quick response keeps {to} in the works")); }
    }
}

/// Asks macOS to keep its hands off: no napping, no lumping together of timers.
unsafe fn stay_awake() {
    static ASKED: AtomicBool = AtomicBool::new(false);
    if ASKED.swap(true, Relaxed) { return; }
    let info: Option<Retained<AnyObject>> = msg_send![class!(NSProcessInfo), processInfo];
    let reason: Option<Retained<AnyObject>> = msg_send![class!(NSString), stringWithUTF8String: c"A game is running".as_ptr()];
    let (Some(info), Some(reason)) = (info, reason) else { return };
    const USER_STARTED: u64 = 0x00ff_ffff; const NO_DELAY: u64 = 0xff_0000_0000;
    let kept: Option<Retained<AnyObject>> = msg_send![&*info, beginActivityWithOptions: USER_STARTED | NO_DELAY, reason: &*reason];
    std::mem::forget(kept); // for as long as the game runs
}

/// Puts the thread that hands over the pictures among those that macOS serves first.
fn hurry() {
    thread_local!(static DONE: std::cell::Cell<bool> = const { std::cell::Cell::new(false) });
    extern "C" { fn pthread_set_qos_class_self_np(class: u32, relative: i32) -> i32; }
    const USER_INTERACTIVE: u32 = 0x21;
    if !DONE.replace(true) { unsafe { pthread_set_qos_class_self_np(USER_INTERACTIVE, 0); } }
}

fn apply_settings() -> crate::menu::Live {
    let live = crate::menu::live(&setup().folder);
    let quick = QUICK.swap(live.quick, Relaxed) != live.quick;
    if quick { if let Some(h) = lock(&HOLD.0).as_mut() { h.forget(); } }
    let changed = (BOOST.swap(live.boost, Relaxed) != live.boost)
        | (SHARP.swap(live.sharp, Relaxed) != live.sharp) | boost::raise(live.raise)
        | quick
        | (FREE.swap(live.free, Relaxed) != live.free)
        | (LIMIT.swap(live.limit.to_bits(), Relaxed) != live.limit.to_bits());
    if changed { if let Some(m) = lock(&GAME).as_mut() { m.restart(); } }
    if live.boost || live.sharp || live.raise { boost::start(); }
    live
}

fn waited() -> Option<crate::pace::Waited> { lock(&WAITS).as_ref().and_then(|w| w.summary(ui::refresh_period())) }

/// How large the game's pictures really are, whatever its settings claim.
fn drawn_size() -> String {
    let Some(layer) = lock(&LAYER).clone() else { return "-".into() };
    let size: sys::Size = unsafe { msg_send![&*layer, drawableSize] };
    format!("{:.0}x{:.0}", size.w, size.h)
}
/// The way of a picture to the screen: what the game draws, and what the upscaler makes
/// of it. For the menu.
fn way() -> String {
    let size = drawn_size();
    let Some((w, h)) = size.split_once('x').and_then(|(w, h)| Some((w.parse::<f64>().ok()?, h.parse::<f64>().ok()?))) else { return size };
    let mut out = format!("{w:.0}×{h:.0}");
    if let Some((w, h)) = boost::enlarged() { out += &format!(" › {w}×{h}"); }
    out
}

/// Keeps the speed that this combination of settings reached, to compare later.
fn save_results(live: &crate::menu::Live) {
    if let Some(w) = waited() {
        // In hundredths of a millisecond: whole numbers are easier to read back.
        let _ = std::fs::write(setup().folder.join("waits"), format!("{:.0} {:.0} {:.0} {}\n", w.frame * 1e5, w.wait * 1e5, w.in_step, drawn_size()));
    }
    if live.limit > 0.0 || setup().setup.is_empty() { return; }
    let Some((typical, low, seconds)) = lock(&GAME).as_ref().and_then(Meter::summary) else { return };
    let folder = setup().folder.join("results");
    let _ = std::fs::create_dir_all(&folder);
    let boost = if live.boost { ".boost" } else { "" };
    let name = format!("{}{boost}{}", setup().setup, if live.sharp { ".sharp" } else { "" });
    let part = folder.join(format!(".{name}.{}", std::process::id()));
    if std::fs::write(&part, format!("{typical:.0} {low:.0} {seconds}\n")).is_ok() { let _ = std::fs::rename(&part, folder.join(name)); }
}

/// Leaves a file while the player is in another app, so that Winepress wakes the
/// apps that it paused. Only the program that draws the game speaks up.
fn tell_away() {
    static ROUNDS: AtomicUsize = AtomicUsize::new(0);
    static SAID: AtomicU8 = AtomicU8::new(2);
    let Some(class) = AnyClass::get(c"NSApplication") else { return };
    let active: bool = unsafe {
        let app: *mut AnyObject = msg_send![class, sharedApplication];
        let Some(app) = app.as_ref() else { return };
        msg_send![app, isActive]
    };
    let file = setup().folder.join("away");
    if active {
        ROUNDS.store(0, Relaxed);
        if SAID.swap(0, Relaxed) != 0 { let _ = std::fs::remove_file(file); }
    } else if ROUNDS.fetch_add(1, Relaxed) >= 1 && SAID.load(Relaxed) != 1 {
        let mine = std::fs::read_to_string(setup().folder.join("pid")).is_ok_and(|p| p.trim() == std::process::id().to_string());
        if mine { SAID.store(1, Relaxed); let _ = std::fs::write(file, "1"); }
    }
}

/// Notes the frame rates once Frame Boost ran for a few seconds.
fn note_boost(game: f64) {
    static ROUNDS: AtomicUsize = AtomicUsize::new(0);
    let shown = boost::shown();
    if game < 1.0 || shown < game * 1.2 { ROUNDS.store(0, Relaxed); }
    else if ROUNDS.fetch_add(1, Relaxed) == 8 { note(&format!("Frame Boost reached {shown:.0} from {game:.0} FPS")); }
}

/// For measuring: with WINEPRESS_TRACE set, two lines a second about how it runs.
fn trace(game: f64) {
    static ON: OnceLock<bool> = OnceLock::new();
    if !*ON.get_or_init(|| std::env::var_os("WINEPRESS_TRACE").is_some()) || game < 1.0 { return; }
    if std::fs::remove_file(setup().folder.join("take")).is_ok() { report::begin(); }
    if std::fs::remove_file(setup().folder.join("compare")).is_ok() { versus::begin(); }
    let w = waited().unwrap_or_default();
    let load = std::fs::read_to_string(setup().folder.join("load")).unwrap_or_default();
    use std::io::Write;
    if let Ok(mut f) = std::fs::OpenOptions::new().append(true).create(true).open(setup().folder.join("trace")) {
        let _ = writeln!(f, "game {game:.1} shown {:.1} frame {:.2} wait {:.2} in-step {:.0} cost {:.2} rest {} size {} pure {:.2} load {}",
            boost::shown(), w.frame * 1e3, w.wait * 1e3, w.in_step, boost::cost() * 1e3, boost::resting() as u8, drawn_size(), boost::pure_cost() * 1e3, load.trim());
    }
}

/// How many times brighter than the white of plain pictures the screen can be: right now, and at best.
static HEADROOM: [AtomicU64; 2] = [const { AtomicU64::new(0) }; 2];
fn headroom() -> (f64, f64) {
    // For trying it out on a screen that has none.
    static SET: OnceLock<Option<f64>> = OnceLock::new();
    if let Some(h) = SET.get_or_init(|| std::env::var("WINEPRESS_HEADROOM").ok()?.parse().ok()) { return (*h, *h); }
    let v = |i: usize| f64::from_bits(HEADROOM[i].load(Relaxed)).max(1.0);
    (v(0), v(1))
}

/// How fast the screen refreshes, and how bright it gets. Only the main thread may ask.
fn update_screen() {
    unsafe {
        let screen: Option<Retained<AnyObject>> = msg_send![class!(NSScreen), mainScreen];
        if let Some(s) = screen {
            let hz: isize = msg_send![&*s, maximumFramesPerSecond];
            if (24..=500).contains(&hz) { HZ.store(hz as u64, Relaxed); }
            let scale: f64 = msg_send![&*s, backingScaleFactor];
            if (1.0..=4.0).contains(&scale) { SCALE.store(scale.to_bits(), Relaxed); }
            let (now, best): (f64, f64) = (msg_send![&*s, maximumExtendedDynamicRangeColorComponentValue], msg_send![&*s, maximumPotentialExtendedDynamicRangeColorComponentValue]);
            HEADROOM[0].store(now.to_bits(), Relaxed); HEADROOM[1].store(best.to_bits(), Relaxed);
        }
    }
}
