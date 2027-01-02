//! Frame Boost and the upscaler. Copies each finished picture of the game, and
//! shows it, enlarged and sharpened, on a layer above the game's own. Whenever the
//! screen refreshes and the game has nothing new, it shows a picture made from the
//! game's last two. With both turned off, it costs nothing.
use super::sys::{at_once, now, ns_string, sleep_until, text_of, urgent, Obj, Rect, Size};
use super::{boost_on, lock, note, wanted, LAYER, SHARP};
use crate::metal;
use crate::pace::{Beat, Frame, Guard, Meter, Pacer, Ring, Show, Worth, SLOTS};
use crate::plan::{CELLS, ENLARGE, GAUGE, LIFT, Fit, fit, for_soft, kind, params, placed_by, Image, Kind, Plan, Step, REFINE, MERGE, SHADERS};
use block2::RcBlock;
use objc2::rc::{autoreleasepool, Retained};
use objc2::runtime::{AnyClass, AnyObject, Imp, Sel};
use objc2::{class, msg_send, sel};
use std::cell::Cell;
use std::sync::atomic::{AtomicBool, AtomicPtr, AtomicU32, AtomicU64, AtomicUsize, Ordering::Relaxed};
use std::sync::{Condvar, Mutex, Once, OnceLock};
use std::time::Duration;

static OURS: AtomicPtr<AnyObject> = AtomicPtr::new(std::ptr::null_mut());
static TOP: Mutex<Option<Obj>> = Mutex::new(None);
static RING: Mutex<Option<Ring>> = Mutex::new(None);
/// The engine's large pictures for those copies, with the numbers of the pictures, see large.rs.
static MERGED: Mutex<[Option<(u64, Obj)>; SLOTS]> = Mutex::new([const { None }; SLOTS]);
static COPIES: Mutex<[Option<Obj>; SLOTS]> = Mutex::new([const { None }; SLOTS]);
static SHOWN: Mutex<Option<Meter>> = Mutex::new(None);
static PRESENTED: AtomicU64 = AtomicU64::new(0);
static VISIBLE: AtomicBool = AtomicBool::new(false);
/// Pictures between the game's own are being made.
static MAKING: AtomicBool = AtomicBool::new(false);
static HOOKED: AtomicBool = AtomicBool::new(false);
/// Counts the game's finished pictures, to wake up when one arrives.
static ARRIVED: (Mutex<u64>, Condvar) = (Mutex::new(0), Condvar::new());
static CAPTURED: AtomicU32 = AtomicU32::new(0);
static GUARD: Mutex<Option<Guard>> = Mutex::new(None);
/// Frame Boost waits, because the game keeps up by itself.
static RESTING: AtomicBool = AtomicBool::new(true);
/// The upscaler found nothing to enlarge: the game draws all that the screen shows.
static FULL: AtomicBool = AtomicBool::new(false);
static IDLE: AtomicBool = AtomicBool::new(false);
/// Our pictures that were seen: the refresh each was meant for, and when it came.
static SEEN: Mutex<Vec<(f64, f64)>> = Mutex::new(Vec::new());
/// How many were made, and how many came a whole refresh late or more.
static MADE: AtomicU64 = AtomicU64::new(0);
static LATE: AtomicU64 = AtomicU64::new(0);
pub fn counts() -> (u64, u64) { (MADE.load(Relaxed), LATE.load(Relaxed)) }
/// The size that the upscaler makes, as width and height in one number.
static LARGE: AtomicU64 = AtomicU64::new(0);
/// The upscaler is on.
pub fn enlarges() -> bool { SHARP.load(Relaxed) }
pub fn enlarged() -> Option<(u64, u64)> { let v = LARGE.load(Relaxed); (v != 0 && VISIBLE.load(Relaxed)).then_some((v >> 32, v & 0xffff_ffff)) }
fn say_size(input: (usize, usize), output: (usize, usize)) {
    FULL.store(output == input, Relaxed);
    SMALL.store((input.0 as u64) << 32 | input.1 as u64, Relaxed);
    LARGE.store(if output == input { 0 } else { (output.0 as u64) << 32 | output.1 as u64 }, Relaxed);
}
/// Whether the upscaler takes noise out as well, and what is known about that.
static CLEAN: AtomicBool = AtomicBool::new(false);
static WORTH: Mutex<Option<Worth>> = Mutex::new(None);
/// The size that goes into the upscaler, like LARGE.
static SMALL: AtomicU64 = AtomicU64::new(0);

/// How the upscaler is doing, for everyone who asks.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Upscaler { Off, Broken, Waiting, Restart, Full, On { from: (u64, u64), to: (u64, u64), clean: Option<bool> } }
pub fn upscaler() -> Upscaler {
    if !SHARP.load(Relaxed) { return Upscaler::Off; }
    if lock(&BROKEN).is_some() { return Upscaler::Broken; }
    if CAPTURED.load(Relaxed) == 0 { return if lock(&ASKED).is_some_and(|t| now() - t > 4.0) { Upscaler::Restart } else { Upscaler::Waiting }; }
    if FULL.load(Relaxed) { return Upscaler::Full; }
    let Some(to) = enlarged() else { return Upscaler::Waiting };
    let from = SMALL.load(Relaxed);
    Upscaler::On { from: (from >> 32, from & 0xffff_ffff), to, clean: lock(&WORTH).as_ref().and_then(|w| w.settled()) }
}
/// The graphics chip is full: one made picture for each of the game's, not more.
static LIGHT: AtomicBool = AtomicBool::new(false);
static BROKEN: Mutex<Option<String>> = Mutex::new(None);
static ASKED: Mutex<Option<f64>> = Mutex::new(None);

/// Whether our layer covers the game's, which then need not wait for the screen.
pub fn covers() -> bool { VISIBLE.load(Relaxed) }
/// What one of our pictures costs the graphics chip, in seconds.
static COST: AtomicU64 = AtomicU64::new(0);
pub fn cost() -> f64 { f64::from_bits(COST.load(Relaxed)) }
/// The same without the time that it waited its turn there.
static PURE: AtomicU64 = AtomicU64::new(0);
pub fn pure_cost() -> f64 { f64::from_bits(PURE.load(Relaxed)) }
pub fn resting() -> bool { RESTING.load(Relaxed) }
pub fn is_ours(layer: *mut AnyObject) -> bool { layer == OURS.load(Relaxed) && !layer.is_null() }
pub fn shown() -> f64 { if VISIBLE.load(Relaxed) { lock(&SHOWN).as_ref().map(|m| m.fps(now())).unwrap_or(0.0) } else { 0.0 } }
fn fail(why: &str) {
    note(&format!("Frame Boost failed: {why}"));
    lock(&BROKEN).get_or_insert_with(|| why.to_string());
}

/// What the menu says about Frame Boost and the upscaler, if there is something.
pub fn note_text() -> String {
    let (on, sharp) = (boost_on(), SHARP.load(Relaxed));
    if !on && !sharp { return String::new(); }
    let what = if on { "Frame Boost" } else { "The upscaler" };
    if lock(&BROKEN).is_some() { return format!("{what} does not work in this game."); }
    if on && IDLE.load(Relaxed) && !sharp { return "Frame Boost is waiting: the game keeps up with the screen by itself.".into(); }
    let waited = lock(&ASKED).is_some_and(|t| now() - t > 4.0);
    if CAPTURED.load(Relaxed) == 0 { return if waited { format!("{what} needs a restart, or Graphics set to DXMT.") } else { String::new() }; }
    if !on { return String::new(); }
    if MAKING.load(Relaxed) { if LIGHT.load(Relaxed) { "The graphics chip is full, so Frame Boost makes one picture for each of the game's. A smaller picture gives it room for more.".into() } else { String::new() } }
    else { "Frame Boost is waiting: the game keeps up by itself.".into() }
}

// ---- on the game's threads

type Present = unsafe extern "C-unwind" fn(*mut AnyObject, Sel, *mut AnyObject);
type PresentAt = unsafe extern "C-unwind" fn(*mut AnyObject, Sel, *mut AnyObject, f64);
static PRESENT: OnceLock<Present> = OnceLock::new();
static PRESENT_AT: OnceLock<PresentAt> = OnceLock::new();
static PRESENT_AFTER: OnceLock<PresentAt> = OnceLock::new();
thread_local!(static INSIDE: Cell<bool> = const { Cell::new(false) });

/// Before the game draws a picture: makes sure that it can be copied later.
pub unsafe fn prepare(layer: *mut AnyObject) {
    if lock(&BROKEN).is_some() { return; }
    let closed: bool = msg_send![layer, framebufferOnly];
    if closed { let _: () = msg_send![layer, setFramebufferOnly: false]; }
    hook(layer);
}
/// Gets to know when the game hands over a picture.
pub unsafe fn hook(layer: *mut AnyObject) {
    if HOOKED.load(Relaxed) { return; }
    let device: Option<Retained<AnyObject>> = msg_send![layer, device];
    let Some(device) = device else { return };
    HOOKED.store(true, Relaxed);
    // The class behind "command buffer" depends on the graphics chip.
    let queue: Option<Retained<AnyObject>> = msg_send![&*device, newCommandQueue];
    let buffer: Option<Retained<AnyObject>> = queue.as_ref().and_then(|q| msg_send![&**q, commandBuffer]);
    let Some(buffer) = buffer else { return fail("no command buffer") };
    let class: &AnyClass = buffer.class();
    let (Some(a), Some(b), Some(c)) = (class.instance_method(sel!(presentDrawable:)), class.instance_method(sel!(presentDrawable:atTime:)), class.instance_method(sel!(presentDrawable:afterMinimumDuration:))) else { return fail("no present methods") };
    let _ = PRESENT.set(std::mem::transmute::<Imp, Present>(a.implementation()));
    let _ = PRESENT_AT.set(std::mem::transmute::<Imp, PresentAt>(b.implementation()));
    let _ = PRESENT_AFTER.set(std::mem::transmute::<Imp, PresentAt>(c.implementation()));
    a.set_implementation(std::mem::transmute::<Present, Imp>(present));
    b.set_implementation(std::mem::transmute::<PresentAt, Imp>(present_at));
    c.set_implementation(std::mem::transmute::<PresentAt, Imp>(present_after));
    if let Some(d) = class.instance_method(sel!(commit)) {
        let _ = COMMIT.set(std::mem::transmute::<Imp, Commit>(d.implementation()));
        d.set_implementation(std::mem::transmute::<Commit, Imp>(commit));
    }
    note("Frame Boost ready");
}

/// The game's last command buffer that shows a picture, until it is handed over.
static SHOWS: AtomicPtr<AnyObject> = AtomicPtr::new(std::ptr::null_mut());
type Commit = unsafe extern "C-unwind" fn(*mut AnyObject, Sel);
static COMMIT: OnceLock<Commit> = OnceLock::new();
unsafe extern "C-unwind" fn commit(this: *mut AnyObject, sel: Sel) {
    let last = SHOWS.load(Relaxed) == this && SHOWS.compare_exchange(this, std::ptr::null_mut(), Relaxed, Relaxed).is_ok();
    COMMIT.get().expect("set before use")(this, sel);
    if last { super::guarded(super::hold_back); }
}

unsafe extern "C-unwind" fn present(this: *mut AnyObject, sel: Sel, drawable: *mut AnyObject) {
    around(this, drawable, || PRESENT.get().expect("set before use")(this, sel, drawable));
}
unsafe extern "C-unwind" fn present_at(this: *mut AnyObject, sel: Sel, drawable: *mut AnyObject, t: f64) {
    around(this, drawable, || PRESENT_AT.get().expect("set before use")(this, sel, drawable, t));
}
unsafe extern "C-unwind" fn present_after(this: *mut AnyObject, sel: Sel, drawable: *mut AnyObject, t: f64) {
    // Nobody sees the game's own layer now, so there is nothing to wait for.
    let t = if covers() { 0.0 } else { t };
    around(this, drawable, || PRESENT_AFTER.get().expect("set before use")(this, sel, drawable, t));
}
/// One of these methods may call another one, which must not copy again.
unsafe fn around(buffer: *mut AnyObject, drawable: *mut AnyObject, original: impl FnOnce()) {
    let outer = !INSIDE.with(|i| i.replace(true));
    if outer && super::holds() && !drawable.is_null() { super::guarded(|| count(&*buffer, &*drawable)); }
    if outer && wanted() && !drawable.is_null() { super::guarded(|| {
        if directly() { if let Err(why) = enlarge(&*buffer, &*drawable) { fail(&why); show(false); } }
        else { capture(&*buffer, &*drawable); }
    }); }
    original();
    if outer { INSIDE.with(|i| i.set(false)); }
}

/// Tells the hold about a picture, and when the graphics chip is done with it.
unsafe fn count(buffer: &AnyObject, drawable: &AnyObject) {
    let layer: *mut AnyObject = msg_send![drawable, layer];
    if layer != super::LAYER_AT.load(Relaxed) { return; }
    let number = lock(&super::HOLD.0).get_or_insert_default().begin();
    SHOWS.store(buffer as *const AnyObject as *mut AnyObject, Relaxed);
    let done = RcBlock::new(move |_: *mut AnyObject| super::guarded(|| {
        lock(&super::HOLD.0).get_or_insert_default().finish(number, now());
        super::HOLD.1.notify_all();
    }));
    let _: () = msg_send![buffer, addCompletedHandler: &*done];
}

unsafe fn size_of(t: &AnyObject) -> (usize, usize, usize) {
    (msg_send![t, width], msg_send![t, height], msg_send![t, pixelFormat])
}
fn known_format(f: usize) -> bool { matches!(f, 70 | 71 | 80 | 81 | 90 | 94 | RGBA16F) } // 8, 10 and 16 bits per color

/// The upscaler alone needs no copies and no thread: it is one more step of the
/// game's own work, so nothing waits in line behind the game's next pictures.
struct Direct { tools: Tools, levels: Option<Levels> }
static DIRECT: Mutex<Option<Direct>> = Mutex::new(None);
fn directly() -> bool { (SHARP.load(Relaxed) || raises()) && (!boost_on() || resting()) }

unsafe fn enlarge(buffer: &AnyObject, drawable: &AnyObject) -> Result<(), String> {
    let layer: *mut AnyObject = msg_send![drawable, layer];
    if layer != super::LAYER_AT.load(Relaxed) || lock(&BROKEN).is_some() { return Ok(()); }
    let Some(game) = lock(&LAYER).clone() else { return Ok(()) };
    let texture: Option<Retained<AnyObject>> = msg_send![drawable, texture];
    let texture = Obj(texture.ok_or("no texture")?);
    let closed: bool = msg_send![&*texture, isFramebufferOnly];
    let size = size_of(&texture);
    if closed || size.0 < 320 || size.1 < 200 { show(false); return Ok(()); }
    if !known_format(size.2) { return Err(format!("unknown picture format {}", size.2)); }
    let picture = plain_view(&texture).ok_or("no view")?;
    let signal = Signal::of(&game, size.2)?;
    let sharp = SHARP.load(Relaxed);
    if !sharp && signal.lift.is_none() { show(false); return Ok(()); }
    let format = signal.format;
    let mut kept = lock(&DIRECT);
    if kept.as_ref().is_none_or(|d| d.tools.format != format) {
        let device: Option<Retained<AnyObject>> = msg_send![&*texture, device];
        *kept = Some(Direct { tools: Tools::new(&*device.ok_or("no device")?, format)?, levels: None });
    }
    let direct = kept.as_mut().ok_or("no tools")?;
    let output = if sharp { output_size(&game, (size.0, size.1)) } else { (size.0, size.1) };
    say_size((size.0, size.1), output);
    let device: Option<Retained<AnyObject>> = msg_send![&*texture, device];
    let device = device.ok_or("no device")?;
    let top = our_layer(&game, &device, output, &signal)?;
    if direct.levels.as_ref().is_none_or(|l| l.plan.lift != signal.lift.is_some() || l.plan.input != (size.0 as u32, size.1 as u32) || l.plan.output != (output.0 as u32, output.1 as u32)) {
        direct.levels = Some(Levels::small(&device, (size.0, size.1), output, format, signal.lift.is_some()).ok_or("no memory")?);
    }
    CLEAN.store(lock(&WORTH).get_or_insert_default().frame(now()), Relaxed);
    // On the game's own thread it must not wait for the screen where the game does not.
    follow_sync(&top, super::FREE.load(Relaxed));
    let into: Option<Retained<AnyObject>> = msg_send![&*top, nextDrawable];
    let Some(into) = into else { return Ok(()) };
    let target: Option<Retained<AnyObject>> = msg_send![&*into, texture];
    let target = Obj(target.ok_or("no texture")?);
    if size_of(&target) != (output.0, output.1, format) { return Ok(()); }
    let levels = direct.levels.as_mut().ok_or("no levels")?;
    levels.light = signal.lift.unwrap_or_default();
    let mut steps = levels.plan.ready();
    if let Some(large) = super::large::picture().filter(|_| sharp && output != (size.0, size.1)) {
        let own = if signal.lift.is_some() { levels.run(&direct.tools, buffer, &steps, 1.0, |i| match i { Image::Color { .. } => Look::Is(&picture), _ => Look::Usual })?; &levels.lit[0] } else { &picture };
        merge(&direct.tools, buffer, own, large, &target, signal.lift.map_or(0.0, |l| l.1))?;
        present_ours(&into, 0.0, |d| { let _: () = msg_send![buffer, presentDrawable: d]; });
        show(true);
        return Ok(());
    }
    if sharp { steps.extend(levels.plan.polish(CLEAN.load(Relaxed), Image::Output)); }
    else if let Some(last) = steps.last_mut() { last.into = Image::Output; }
    levels.run(&direct.tools, buffer, &steps, 1.0, |i| match i { Image::Color { .. } => Look::Is(&picture), Image::Output => Look::Is(&target), _ => Look::Usual })?;
    present_ours(&into, 0.0, |d| { let _: () = msg_send![buffer, presentDrawable: d]; });
    if CAPTURED.fetch_add(1, Relaxed) == 0 { note("The upscaler enlarges pictures"); }
    show(true);
    Ok(())
}
unsafe fn merge(tools: &Tools, buffer: &AnyObject, own: &Obj, large: *mut AnyObject, into: &Obj, light: f32) -> Result<(), String> {
    let large = Obj(Retained::retain(large).ok_or("no large picture")?);
    let (w, h, _) = size_of(own);
    tools.pass(buffer, MERGE, [Some(own), Some(&large), None, None, None], [Some(into), None], [0.0, 0.0, 0.0, 0.0, 1.0, light, w as f32, h as f32])
}
unsafe fn follow_sync(top: &AnyObject, free: bool) {
    let synced: bool = msg_send![top, displaySyncEnabled];
    if synced == free { let _: () = msg_send![top, setDisplaySyncEnabled: !free]; }
}
/// Hands one of our pictures over, and hears when it was seen.
unsafe fn present_ours(drawable: &AnyObject, meant: f64, hand_over: impl FnOnce(&AnyObject)) {
    let seen = RcBlock::new(move |d: *mut AnyObject| {
        let t: f64 = if d.is_null() { 0.0 } else { msg_send![d, presentedTime] };
        if t > 0.0 { PRESENTED.store(t.to_bits(), Relaxed); super::guarded(|| { lock(&SHOWN).get_or_insert_default().tick(t); if meant > 0.0 { lock(&SEEN).push((meant, t)); } }); }
    });
    let _: () = msg_send![drawable, addPresentedHandler: &*seen];
    hand_over(drawable);
}

unsafe fn capture(buffer: &AnyObject, drawable: &AnyObject) -> Option<()> {
    let layer: *mut AnyObject = msg_send![drawable, layer];
    if is_ours(layer) || layer != super::LAYER_AT.load(Relaxed) || lock(&BROKEN).is_some() { return None; }
    let texture: Retained<AnyObject> = { let t: Option<Retained<AnyObject>> = msg_send![drawable, texture]; t? };
    let closed: bool = msg_send![&*texture, isFramebufferOnly];
    let size = size_of(&texture);
    if closed || size.0 < 320 || size.1 < 200 { return None; }
    if !known_format(size.2) { fail(&format!("unknown picture format {}", size.2)); return None; }
    let (slot, number) = lock(&RING).get_or_insert_default().begin()?;
    let undo = || lock(&RING).get_or_insert_default().finish(slot, number, 0.0, false);
    let copy = {
        let mut all = lock(&COPIES);
        if all[slot].as_ref().is_none_or(|c| size_of(c) != size) {
            let device: Option<Retained<AnyObject>> = msg_send![&*texture, device];
            all[slot] = device.and_then(|d| new_texture(&d, size, 1));
        }
        all[slot].clone()
    };
    let Some(copy) = copy else { undo(); return None };
    let blit: Option<Retained<AnyObject>> = msg_send![buffer, blitCommandEncoder];
    let Some(blit) = blit else { undo(); return None };
    let _: () = msg_send![&*blit, copyFromTexture: &*texture, toTexture: &*copy];
    let _: () = msg_send![&*blit, endEncoding];
    if let Err(why) = keep_large(buffer, &texture, size, slot, number) { note(&why); }
    let done = RcBlock::new(move |b: *mut AnyObject| {
        const COMPLETED: usize = 4;
        let status: usize = if b.is_null() { 0 } else { msg_send![b, status] };
        super::guarded(|| {
            lock(&RING).get_or_insert_default().finish(slot, number, now(), status == COMPLETED);
            *lock(&ARRIVED.0) += 1;
            ARRIVED.1.notify_all();
        });
    });
    let _: () = msg_send![buffer, addCompletedHandler: &*done];
    if CAPTURED.fetch_add(1, Relaxed) == 0 { note("Frame Boost copies pictures"); }
    Some(())
}

/// `usage`: 1 to read, 4 to draw to.
/// Frame Boost shows pictures later, when the engine's large one is gone. So it is used up at once.
unsafe fn keep_large(buffer: &AnyObject, texture: &AnyObject, size: (usize, usize, usize), slot: usize, number: u64) -> Result<(), String> {
    let Some(large) = super::large::picture().filter(|_| SHARP.load(Relaxed) && size.2 != RGBA16F) else { return Ok(()) };
    let Some(game) = lock(&LAYER).clone() else { return Ok(()) };
    let output = output_size(&game, (size.0, size.1));
    if output == (size.0, size.1) { return Ok(()); }
    let device: Option<Retained<AnyObject>> = msg_send![texture, device];
    let device = device.ok_or("no device")?;
    let own = plain_view(&Obj(Retained::retain(texture as *const AnyObject as *mut AnyObject).ok_or("no texture")?)).ok_or("no view")?;
    let format = plain(size.2);
    let mut kept = lock(&DIRECT);
    if kept.as_ref().is_none_or(|d| d.tools.format != format) { *kept = Some(Direct { tools: Tools::new(&device, format)?, levels: None }); }
    let tools = &kept.as_ref().ok_or("no tools")?.tools;
    let mut all = lock(&MERGED);
    let into = match all[slot].take() {
        Some((_, t)) if size_of(&t) == (output.0, output.1, format) => t,
        _ => new_texture(&device, (output.0, output.1, format), 1 | 4).ok_or("no memory")?,
    };
    merge(tools, buffer, &own, large, &into, 0.0)?;
    all[slot] = Some((number, into));
    Ok(())
}
unsafe fn new_texture(device: &AnyObject, (w, h, format): (usize, usize, usize), usage: usize) -> Option<Obj> {
    let d: Option<Retained<AnyObject>> = msg_send![class!(MTLTextureDescriptor), texture2DDescriptorWithPixelFormat: format, width: w, height: h, mipmapped: false];
    let d = d?;
    const PRIVATE: usize = 2;
    let _: () = msg_send![&*d, setStorageMode: PRIVATE];
    let _: () = msg_send![&*d, setUsage: usage];
    let t: Option<Retained<AnyObject>> = msg_send![device, newTextureWithDescriptor: &*d];
    t.map(Obj)
}

// ---- on a thread of its own

pub fn start() {
    static ONCE: Once = Once::new();
    ONCE.call_once(|| {
        *lock(&ASKED) = Some(now());
        let _ = std::thread::Builder::new().name("winepress-boost".into()).spawn(|| {
            urgent();
            let mut w = Worker::default();
            loop {
                let mut wait = 0.1;
                let ok = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| wait = autoreleasepool(|_| unsafe { w.turn() })));
                if ok.is_err() { fail("internal error"); }
                if wait > 0.0 { std::thread::sleep(std::time::Duration::from_secs_f64(wait)); }
            }
        });
    });
}

/// Watches over what Frame Boost costs. Called twice a second.
pub fn balance(game: f64) {
    let mut guard = lock(&GUARD);
    let guard = guard.get_or_insert_default();
    if !boost_on() { *guard = Guard::default(); RESTING.store(true, Relaxed); LIGHT.store(false, Relaxed); IDLE.store(false, Relaxed); return; }
    if CAPTURED.load(Relaxed) == 0 && lock(&ASKED).is_none_or(|t| now() - t < 1.0) { return; }
    let run = guard.update(game, shown(), VISIBLE.load(Relaxed) && MAKING.load(Relaxed), 1.0 / super::ui::refresh_period());
    RESTING.store(!run, Relaxed);
    IDLE.store(guard.idle, Relaxed);
    if LIGHT.swap(guard.light, Relaxed) != guard.light { note(if guard.light { "Frame Boost makes fewer pictures: the graphics chip is full" } else { "Frame Boost fills every refresh again" }); }
}

/// Keeps the layer the size of the game's. Called twice a second.
pub fn follow() {
    let (Some(top), Some(game)) = (lock(&TOP).clone(), lock(&LAYER).clone()) else { return };
    unsafe {
        let (want, has): (Rect, Rect) = (msg_send![&*game, bounds], msg_send![&*top, frame]);
        if want != has { at_once(|| { let _: () = msg_send![&*top, setFrame: want]; }); }
    }
}

/// A CGColorSpace, only handed from one layer to the other.
#[repr(C)]
struct Space { _private: [u8; 0] }
unsafe impl objc2::encode::RefEncode for Space {
    const ENCODING_REF: objc2::encode::Encoding = objc2::encode::Encoding::Pointer(&objc2::encode::Encoding::Struct("CGColorSpace", &[]));
}

struct Tools { queue: Obj, sampler: Obj, pipes: Vec<Obj>, format: usize }
struct Levels {
    plan: Plan,
    luma: Vec<Vec<Obj>>, rest: Vec<Obj>, learned: [u64; SLOTS],
    motion: Vec<[Obj; 4]>, motion_of: (u64, u64),
    chosen: [Obj; 2], fine: [Obj; 4], camera: Obj, clean: Obj, detail: Obj, gauge: Obj, thoughts: Vec<Obj>, blank: Obj,
    /// The game's last pictures, enlarged, with their numbers. Empty while nothing gets enlarged.
    /// They get their memory when they are needed.
    polished: Vec<(u64, Option<Obj>)>,
    /// The game's pictures after `lift`, if they need that, and how it is done.
    lit: Vec<Obj>, light: (f32, f32),
    /// The finest motion of the two pictures before.
    past: [Obj; 2],
}
#[derive(Default)]
struct Worker {
    tools: Option<Tools>, levels: Option<Levels>, pacer: Pacer, beat: Beat,
    /// What the graphics chip still works on, since when, and from which copies.
    busy: Vec<(Obj, f64, Vec<usize>)>,
}

/// The layer is set up for plain values, so pictures are read as such too: the
/// upscaler expects them the way the eye sees them.
fn plain(format: usize) -> usize { match format { 71 => 70, 81 => 80, f => f } }
unsafe fn plain_view(t: &Obj) -> Option<Obj> {
    let format = size_of(t).2;
    if plain(format) == format { return Some(t.clone()); }
    let v: Option<Retained<AnyObject>> = msg_send![&**t, newTextureViewWithPixelFormat: plain(format)];
    v.map(Obj)
}

unsafe fn show(on: bool) {
    if VISIBLE.swap(on, Relaxed) == on { return; }
    if on { note("Frame Boost shows pictures"); }
    if let Some(top) = lock(&TOP).clone() { at_once(|| { let _: () = msg_send![&*top, setHidden: !on]; }); }
}

impl Worker {
    /// Handles one refresh of the screen. Returns how long to rest before the next.
    unsafe fn turn(&mut self) -> f64 {
        if !wanted() || lock(&BROKEN).is_some() {
            show(false);
            MAKING.store(false, Relaxed);
            lock(&RING).get_or_insert_default().clear();
            self.pacer = Pacer::default();
            return 0.1;
        }
        if directly() { // the game's own thread does it
            MAKING.store(false, Relaxed);
            lock(&RING).get_or_insert_default().clear();
            self.pacer = Pacer::default();
            return 0.05;
        }
        let Some(game) = lock(&LAYER).clone() else { return 0.1 };
        let refresh = super::ui::refresh_period();
        let phase = f64::from_bits(PRESENTED.load(Relaxed));
        for (meant, t) in std::mem::take(&mut *lock(&SEEN)) {
            self.beat.presented(meant, t, refresh);
            if t - meant > refresh * 0.9 { LATE.fetch_add(1, Relaxed); }
        }
        let lead = self.beat.lead(refresh);
        let at = self.beat.next(now(), phase, refresh);
        // Right after the game's picture is the chip's only quiet moment. If no newer
        // one is due before this refresh, there is no reason to wait any longer.
        let mut early = false;
        while now() < at - lead {
            let seen = *lock(&ARRIVED.0);
            early = self.pacer.settled(lock(&RING).get_or_insert_default().latest().0, at - lead);
            if early { break; }
            let left = at - lead - now() - 0.001;
            if left < 0.0005 || !boost_on() || resting() { sleep_until(at - lead); break; }
            let mut count = lock(&ARRIVED.0);
            while *count == seen && now() < at - lead - 0.001 {
                let left = (at - lead - 0.001 - now()).max(0.0001);
                count = ARRIVED.1.wait_timeout(count, Duration::from_secs_f64(left)).unwrap_or_else(|e| e.into_inner()).0;
            }
        }
        // Measures what is finished. Too much at once would only pile up.
        const COMPLETED: usize = 4;
        let mut longest = None;
        self.busy.retain(|(buffer, began, _)| {
            let status: usize = msg_send![&**buffer, status];
            if status < COMPLETED { return true; }
            let end: f64 = msg_send![&**buffer, GPUEndTime];
            let start: f64 = msg_send![&**buffer, GPUStartTime];
            PURE.store((end - start).clamp(0.0, 0.5).to_bits(), Relaxed);
            longest = Some((end - began).clamp(0.0, 0.03).max(longest.unwrap_or(0.0)));
            false
        });
        if let Some(took) = longest {
            self.beat.took(took);
            COST.store(self.beat.cost.to_bits(), Relaxed);
        }
        if self.busy.len() >= 2 {
            if now() < at - 0.002 { std::thread::sleep(Duration::from_micros(300)); } else { self.beat.done = at; }
            return 0.0;
        }
        self.beat.done = at;
        let show_at = if early { Some(at - refresh * 0.5) } else { None };
        let decision = {
            // In one go, so that the game cannot reuse a chosen picture in between.
            let mut r = lock(&RING);
            let r = r.get_or_insert_default();
            let (newest, previous) = r.latest();
            self.pacer.light = LIGHT.load(Relaxed);
            let d = self.pacer.decide(newest, previous, at, refresh, lead, boost_on() && !resting(), SHARP.load(Relaxed));
            MAKING.store(self.pacer.fills(), Relaxed);
            let mut using = vec![];
            if matches!(d, Show::Real(_) | Show::Made { .. }) { using.extend([newest, previous].iter().flatten().map(|f| f.slot)); }
            // The copies that the chip still reads must not be given back to the game.
            r.read(&self.busy.iter().flat_map(|b| b.2.iter().copied()).chain(using.iter().copied()).collect::<Vec<_>>());
            (d, newest, previous, using)
        };
        let (decision, newest, previous, using) = decision;
        let pair = newest.zip(previous).filter(|_| self.pacer.fills());
        let result = match decision {
            Show::Nothing => { show(false); return 0.0; }
            Show::Same => return 0.0,
            Show::Real(f) => self.draw(&game, f, pair, None, (at, show_at), using),
            Show::Made { newest, t, .. } => self.draw(&game, newest, pair, Some(t as f32), (at, show_at), using),
        };
        if let Err(why) = result { fail(&why); }
        0.0
    }

    /// Shows `frame`, or the moment `t` of `pair` (the newest and the one before).
    unsafe fn draw(&mut self, game: &Obj, frame: Frame, pair: Option<(Frame, Frame)>, t: Option<f32>, (meant, show_at): (f64, Option<f64>), using: Vec<usize>) -> Result<(), String> {
        let copy = |f: Frame| lock(&COPIES)[f.slot].clone().and_then(|t| plain_view(&t));
        let Some(picture) = copy(frame) else { return Ok(()) };
        let size = size_of(&picture);
        // Both pictures, unless the game changed its resolution between them.
        let pair = pair.and_then(|(new, old)| Some(((new, copy(new)?), (old, copy(old)?)))).filter(|(a, b)| size_of(&a.1) == size && size_of(&b.1) == size);
        if t.is_some() && pair.is_none() { return Ok(()); }
        let device: Option<Retained<AnyObject>> = msg_send![&*picture, device];
        let device = device.ok_or("no device")?;
        let sharp = SHARP.load(Relaxed);
        let output = if sharp { output_size(game, (size.0, size.1)) } else { (size.0, size.1) };
        say_size((size.0, size.1), output);
        if !sharp { FULL.store(false, Relaxed); }
        let signal = Signal::of(game, size.2)?;
        let format = signal.format;
        let top = our_layer(game, &device, output, &signal)?;
        if self.tools.as_ref().is_none_or(|t| t.format != format) { self.tools = Some(Tools::new(&device, format)?); self.levels = None; }
        let as_u32 = |s: (usize, usize)| (s.0 as u32, s.1 as u32);
        if self.levels.as_ref().is_none_or(|l| l.plan.input != as_u32((size.0, size.1)) || l.plan.output != as_u32(output) || l.polished.is_empty() == sharp || l.plan.lift != signal.lift.is_some()) {
            self.levels = Some(Levels::new(&device, (size.0, size.1), output, format, sharp, signal.lift.is_some()).ok_or("no memory")?);
        }
        let (tools, levels) = (self.tools.as_ref().unwrap(), self.levels.as_mut().unwrap());
        levels.light = signal.lift.unwrap_or_default();

        follow_sync(&top, false);
        let drawable: Option<Retained<AnyObject>> = msg_send![&*top, nextDrawable];
        let Some(drawable) = drawable else { return Ok(()) };
        let target: Option<Retained<AnyObject>> = msg_send![&*drawable, texture];
        let target = Obj(target.ok_or("no texture")?);
        if size_of(&target) != (output.0, output.1, format) { return Ok(()); } // it was resized just now
        let buffer: Option<Retained<AnyObject>> = msg_send![&*tools.queue, commandBuffer];
        let buffer = Obj(buffer.ok_or("no command buffer")?);
        let began = now();
        if let Some(((new, new_picture), (old, old_picture))) = &pair {
            // What stood still gets counted from picture to picture, so each one is
            // looked at, also when nothing has to be made of it.
            for (f, c, before) in [(old, old_picture, None), (new, new_picture, Some((old, old_picture)))] {
                if levels.learned[f.slot] == f.number { continue; }
                let steps = levels.plan.learn.clone();
                let (was, was_picture, known) = before.map_or((f, c, 0.0), |(o, p)| (o, p, 1.0));
                levels.run(tools, &buffer, &steps, known, |i| match i {
                    Image::Color { newest } => Look::Is(if newest { c } else { was_picture }),
                    Image::Rest { newest: false } if known == 0.0 => Look::Blank,
                    Image::Rest { newest } | Image::Luma { newest, .. } | Image::Lit { newest } => Look::Slot(if newest { f.slot } else { was.slot }),
                    _ => Look::Usual,
                })?;
                levels.learned[f.slot] = f.number;
            }
            if t.is_some() {
                let polished = [levels.polish(tools, &buffer, new, new_picture, old.number)?, levels.polish(tools, &buffer, old, old_picture, new.number)?];
                let look = |i| match i {
                    Image::Color { newest } => Look::Is(if newest { new_picture } else { old_picture }),
                    Image::Polished { newest } => Look::Is(&polished[!newest as usize]),
                    Image::Rest { newest } | Image::Luma { newest, .. } | Image::Lit { newest } => Look::Slot(if newest { new.slot } else { old.slot }),
                    Image::Output => Look::Is(&target),
                    _ => Look::Usual,
                };
                if levels.motion_of != (new.number, old.number) {
                    let steps = levels.plan.compare.clone();
                    // What was found last time helps, if those pictures were the ones before.
                    let known = if levels.motion_of.0 == old.number { 1.0 } else { 0.0 };
                    for back in 0..2 { std::mem::swap(&mut levels.past[back], &mut levels.motion[0][1 + 2 * back]); }
                    levels.run(tools, &buffer, &steps, known, look)?;
                    levels.motion_of = (new.number, old.number);
                }
                levels.run(tools, &buffer, &levels.plan.make(), t.unwrap_or(0.5), look)?;
            }
        }
        if t.is_none() {
            if pair.is_none() { levels.run(tools, &buffer, &levels.plan.ready(), 1.0, |i| match i { Image::Color { .. } => Look::Is(&picture), Image::Lit { .. } => Look::Slot(frame.slot), _ => Look::Usual })?; }
            let merged = lock(&MERGED)[frame.slot].as_ref().is_some_and(|m| m.0 == frame.number);
            if pair.is_none() && sharp && !merged {
                // Nothing will be made from this one: straight to the screen.
                levels.run(tools, &buffer, &levels.plan.polish(CLEAN.load(Relaxed), Image::Output), 1.0, |i| match i { Image::Color { .. } => Look::Is(&picture), Image::Lit { .. } => Look::Slot(frame.slot), Image::Output => Look::Is(&target), _ => Look::Usual })?;
            } else {
                let from = levels.polish(tools, &buffer, &frame, &picture, 0)?;
                let blit: Option<Retained<AnyObject>> = msg_send![&*buffer, blitCommandEncoder];
                let blit = blit.ok_or("no encoder")?;
                let _: () = msg_send![&*blit, copyFromTexture: &*from, toTexture: &*target];
                let _: () = msg_send![&*blit, endEncoding];
            }
        }
        if t.is_some() { MADE.fetch_add(1, Relaxed); }
        present_ours(&drawable, meant, |d| match show_at {
            Some(at) => { let _: () = msg_send![&*buffer, presentDrawable: d, atTime: at]; }
            None => { let _: () = msg_send![&*buffer, presentDrawable: d]; }
        });
        let _: () = msg_send![&*buffer, commit];
        self.busy.push((buffer, began, using));
        show(true);
        Ok(())
    }
}

/// What kind of light the game's pictures carry, and what ours do.
struct Signal {
    format: usize, space: *mut Space, metadata: *mut AnyObject,
    /// More light than the white of a plain picture.
    bright: bool,
    /// How `lift` has to work, if it has to: the kind, and the light it goes up to.
    lift: Option<(f32, f32)>,
}
/// Color spaces with the curve of plain pictures that goes on above 1, by their linear kind.
const CURVED: [(&str, &str); 3] = [
    ("kCGColorSpaceExtendedLinearSRGB", "kCGColorSpaceExtendedSRGB"),
    ("kCGColorSpaceExtendedLinearDisplayP3", "kCGColorSpaceExtendedDisplayP3"),
    ("kCGColorSpaceLinearSRGB", "kCGColorSpaceExtendedSRGB"),
];
unsafe fn curved(i: usize) -> *mut Space {
    static KEPT: [AtomicPtr<Space>; 3] = [const { AtomicPtr::new(std::ptr::null_mut()) }; 3];
    let had = KEPT[i].load(Relaxed);
    if !had.is_null() { return had; }
    let Some(name) = ns_string(CURVED[i].1) else { return had };
    let Some(make) = super::sys::look::<unsafe extern "C" fn(*const AnyObject) -> *mut Space>(c"CGColorSpaceCreateWithName") else { return had };
    let made = make(&*name);
    KEPT[i].store(made, Relaxed); // kept for good
    made
}
unsafe fn name_of(space: *mut Space) -> String {
    if space.is_null() { return String::new(); }
    let Some(copy) = super::sys::look::<unsafe extern "C" fn(*mut Space) -> *mut AnyObject>(c"CGColorSpaceCopyName") else { return String::new() };
    let name: Option<Retained<AnyObject>> = Retained::from_raw(copy(space));
    name.map(|n| text_of(&n)).unwrap_or_default()
}
/// Games without HDR get some of it.
static RAISE: AtomicBool = AtomicBool::new(false);
pub fn raise(on: bool) -> bool { RAISE.swap(on, Relaxed) != on }
fn raises() -> bool { RAISE.load(Relaxed) && ROOM.load(Relaxed) }
static ROOM: AtomicBool = AtomicBool::new(false);
/// The layer of a game without HDR that was told to ask for room above plain white.
static ASKS: AtomicUsize = AtomicUsize::new(0);
/// Whether the game itself shows HDR. It never does so with 8 bits per color.
unsafe fn bright_itself(game: &AnyObject, format: usize) -> bool {
    let bright: bool = msg_send![game, wantsExtendedDynamicRangeContent];
    bright && !(ASKS.load(Relaxed) == game as *const AnyObject as usize && matches!(format, 70 | 71 | 80 | 81))
}
/// Once a second, on the main thread: is there room for HDR? Without it nothing is made, so
/// nothing is spent, but the game's layer keeps asking, or macOS would never say that there is.
pub fn look_for_room() {
    // Without the upscaler nothing else looks at what the game shows.
    if let Some(game) = lock(&LAYER).clone() { unsafe {
        let format: usize = msg_send![&*game, pixelFormat];
        let own = bright_itself(&game, format);
        if own != (hdr() == 1) { HDR.store(own as u32, Relaxed); }
    } }
    static STATE: Mutex<Option<crate::room::Room>> = Mutex::new(None);
    if !raising() {
        if ASKS.swap(0, Relaxed) != 0 { ask(false); }
        ROOM.store(false, Relaxed); *lock(&STATE) = None;
        return;
    }
    let (light, best) = super::headroom();
    let on = lock(&STATE).get_or_insert_default().step(now(), light, best);
    if ROOM.swap(on, Relaxed) != on { note(if on { "There is room for HDR" } else { "No room for HDR at this brightness" }); }
    if best > 1.05 { ask(true); }
}
fn ask(on: bool) {
    let Some(game) = lock(&LAYER).clone() else { return };
    unsafe {
        let format: usize = msg_send![&*game, pixelFormat];
        let has: bool = msg_send![&*game, wantsExtendedDynamicRangeContent];
        if has == on || !matches!(format, 70 | 71 | 80 | 81) { return; }
        at_once(|| { let _: () = msg_send![&*game, setWantsExtendedDynamicRangeContent: on]; });
        if on { ASKS.store(Retained::as_ptr(&game.0) as usize, Relaxed); }
    }
}
pub fn hdr_text() -> String { let (light, best) = super::headroom(); crate::room::text(hdr(), raising(), light, best) }
pub fn raising() -> bool { RAISE.load(Relaxed) }
static HDR: AtomicU32 = AtomicU32::new(0);
/// 0: plain, 1: the game's own HDR, 2: made by Winepress.
pub fn hdr() -> u32 { HDR.load(Relaxed) }

impl Signal {
    unsafe fn of(game: &AnyObject, format: usize) -> Result<Signal, String> {
        let space: *mut Space = msg_send![game, colorspace];
        let own = bright_itself(game, format);
        let bright: bool = msg_send![game, wantsExtendedDynamicRangeContent];
        let metadata: *mut AnyObject = msg_send![game, EDRMetadata];
        let as_is = Signal { format: plain(format), space, metadata, bright, lift: None };
        let out = if format == RGBA16F {
            // Linear light in most cases. Anything with a curve of its own stays as it is.
            let name = name_of(space);
            let at = if space.is_null() { Some(0) } else { CURVED.iter().position(|c| c.0 == name) };
            match at {
                Some(i) => Signal { space: curved(i), lift: Some((0.0, 1.0)), ..as_is },
                None if name.contains("Linear") => return Err(format!("unknown color space {name}")),
                None => as_is,
            }
        } else if raises() && !own {
            // Without a color space the values go to the screen untouched, and Macs' screens are P3.
            let wide = space.is_null() || name_of(space).contains("P3");
            static PEAK: AtomicU32 = AtomicU32::new(0);
            let was = f32::from_bits(PEAK.load(Relaxed)).max(1.0);
            let peak = was + (super::headroom().0.clamp(1.0, 2.5) as f32 - was) * 0.06;
            PEAK.store(peak.to_bits(), Relaxed);
            Signal { format: RGBA16F, space: curved(wide as usize), metadata: std::ptr::null_mut(), bright: true, lift: Some((1.0, peak)) }
        } else { as_is };
        let kind = if own { 1 } else if out.lift.is_some() { 2 } else { 0 };
        if HDR.swap(kind, Relaxed) != kind { note(["Plain colors", "The game shows HDR", "Winepress makes HDR from the game's colors"][kind as usize]); }
        Ok(out)
    }
    /// Sets the layer up for it. Games change this while they run.
    unsafe fn apply(&self, top: &AnyObject) {
        let has: *mut Space = msg_send![top, colorspace];
        if has != self.space { let _: () = msg_send![top, setColorspace: self.space]; }
        let was: bool = msg_send![top, wantsExtendedDynamicRangeContent];
        if was != self.bright { let _: () = msg_send![top, setWantsExtendedDynamicRangeContent: self.bright]; }
        let had: *mut AnyObject = msg_send![top, EDRMetadata];
        if had != self.metadata { let _: () = msg_send![top, setEDRMetadata: self.metadata]; }
    }
}

/// The layer above the game's, set up like it.
unsafe fn our_layer(game: &Obj, device: &AnyObject, size: (usize, usize), signal: &Signal) -> Result<Obj, String> {
    static OF: AtomicUsize = AtomicUsize::new(0);
    let here = Retained::as_ptr(&game.0) as usize;
    let (want, format) = (Size { w: size.0 as f64, h: size.1 as f64 }, signal.format);
    if let Some(top) = lock(&TOP).clone() {
        let has: Size = msg_send![&*top, drawableSize];
        let was: usize = msg_send![&*top, pixelFormat];
        if OF.load(Relaxed) == here && has == want && was == format { signal.apply(&top); return Ok(top); }
        VISIBLE.store(false, Relaxed);
        at_once(|| { let _: () = msg_send![&*top, removeFromSuperlayer]; });
    }
    let top: Option<Retained<AnyObject>> = msg_send![class!(CAMetalLayer), layer];
    let top = Obj(top.ok_or("no layer")?);
    OURS.store(Retained::as_ptr(&top.0) as *mut AnyObject, Relaxed);
    let bounds: Rect = msg_send![&**game, bounds];
    let scale: f64 = msg_send![&**game, contentsScale];
    at_once(|| {
        let _: () = msg_send![&*top, setDevice: device];
        let _: () = msg_send![&*top, setPixelFormat: format];
        let _: () = msg_send![&*top, setFramebufferOnly: false];
        let _: () = msg_send![&*top, setOpaque: true];
        let _: () = msg_send![&*top, setHidden: true];
        let _: () = msg_send![&*top, setContentsScale: scale];
        let _: () = msg_send![&*top, setDrawableSize: want];
        let _: () = msg_send![&*top, setFrame: bounds];
        let _: () = msg_send![&*top, setZPosition: 100.0f64];
        signal.apply(&top);
        let _: () = msg_send![&**game, addSublayer: &*top];
    });
    OF.store(here, Relaxed);
    *lock(&TOP) = Some(top.clone());
    Ok(top)
}

const R8: usize = 10; const RGBA8: usize = 70; const RG8: usize = 30; const RGBA16F: usize = 115; const RGBA32F: usize = 125;

/// How much of what the upscaler's network adds goes into the picture, as bits; 0: not known yet.
static STRENGTH: AtomicU32 = AtomicU32::new(0);
/// The game's picture is so soft that the other network does better.
static SOFT: AtomicBool = AtomicBool::new(false);
fn fits() -> Option<Fit> { match STRENGTH.load(Relaxed) { 0 => None, b => Some(Fit { strength: f32::from_bits(b), soft: SOFT.load(Relaxed) }) } }
/// For tests: with WINEPRESS_TRACE set, a file "look" that says "soft" picks that network.
fn asked_soft() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("WINEPRESS_TRACE").is_some()) && std::fs::read_to_string(super::setup().folder.join("look")).is_ok_and(|t| t.trim() == "soft")
}
fn strong() -> f32 { fits().map_or(0.8, |f| f.strength) }
/// Now and then is enough, but soon after the start.
fn gauges() -> bool { static N: AtomicU32 = AtomicU32::new(0); let n = N.fetch_add(1, Relaxed); n < 2 || n % 12 == 0 }
/// Reads what `gauge` drew, once the graphics chip is done with it.
unsafe fn read_gauge(buffer: &AnyObject, cells: &Obj) -> Option<()> {
    const ROW: usize = CELLS * 16;
    #[repr(C)] struct Three(usize, usize, usize);
    unsafe impl objc2::Encode for Three { const ENCODING: objc2::Encoding = objc2::Encoding::Struct("?", &[usize::ENCODING, usize::ENCODING, usize::ENCODING]); }
    let device: Option<Retained<AnyObject>> = msg_send![&**cells, device];
    let memory: Option<Retained<AnyObject>> = msg_send![&*device?, newBufferWithLength: ROW * CELLS, options: 0usize];
    let memory = Obj(memory?);
    let blit: Option<Retained<AnyObject>> = msg_send![buffer, blitCommandEncoder];
    let blit = blit?;
    let _: () = msg_send![&*blit, copyFromTexture: &**cells, sourceSlice: 0usize, sourceLevel: 0usize, sourceOrigin: Three(0, 0, 0), sourceSize: Three(CELLS, CELLS, 1), toBuffer: &*memory, destinationOffset: 0usize, destinationBytesPerRow: ROW, destinationBytesPerImage: ROW * CELLS];
    let _: () = msg_send![&*blit, endEncoding];
    let done = RcBlock::new(move |b: *mut AnyObject| {
        const COMPLETED: usize = 4;
        let status: usize = if b.is_null() { 0 } else { msg_send![b, status] };
        let at: *const std::ffi::c_void = msg_send![&*memory, contents];
        if status != COMPLETED || at.is_null() { return; }
        super::guarded(|| {
            let cells = std::slice::from_raw_parts(at.cast::<f32>(), CELLS * CELLS * 4);
            if let Some(f) = fit(cells, fits()).map(|f| Fit { soft: f.soft || asked_soft(), ..f }) { SOFT.store(f.soft, Relaxed); STRENGTH.store(f.strength.to_bits(), Relaxed); }
        });
    });
    let _: () = msg_send![buffer, addCompletedHandler: &*done];
    Some(())
}

/// Our pictures are small work with a deadline, the game's are big work without one. So ours
/// go first, or they would wait behind a whole frame of the game and come late.
unsafe fn first_in_line(queue: &AnyObject) {
    const HIGH: usize = 0;
    let ask = sel!(setGPUPriority:);
    let can: bool = msg_send![queue, respondsToSelector: ask];
    if !can { return; }
    let done: bool = msg_send![queue, setGPUPriority: HIGH];
    if done { note("Winepress's pictures go first on the graphics chip"); }
}

impl Tools {
    unsafe fn new(device: &AnyObject, format: usize) -> Result<Tools, String> {
        let source = ns_string(metal::METAL).ok_or("no shader source")?;
        let mut error: *mut AnyObject = std::ptr::null_mut();
        let library: Option<Retained<AnyObject>> = msg_send![device, newLibraryWithSource: &*source, options: std::ptr::null::<AnyObject>(), error: &mut error];
        let why = |e: *mut AnyObject| if e.is_null() { "no shaders".to_string() } else { text_of(&*e) };
        let library = library.ok_or_else(|| why(error))?;
        let function = |name: &str| -> Result<Retained<AnyObject>, String> {
            let real = metal::NAMES.iter().find(|n| n.0 == name).map(|n| n.1).unwrap_or(name);
            let n = ns_string(real).ok_or("no name")?;
            let f: Option<Retained<AnyObject>> = msg_send![&*library, newFunctionWithName: &*n];
            f.ok_or_else(|| format!("no shader {name}"))
        };
        let mut pipes = vec![];
        for (i, name) in SHADERS.iter().enumerate() {
            let d: Option<Retained<AnyObject>> = msg_send![class!(MTLRenderPipelineDescriptor), new];
            let d = d.ok_or("no descriptor")?;
            let part = function(name)?;
            let place = function(placed_by(i))?;
            let _: () = msg_send![&*d, setVertexFunction: &*place];
            let _: () = msg_send![&*d, setFragmentFunction: &*part];
            let list: Option<Retained<AnyObject>> = msg_send![&*d, colorAttachments];
            let list = list.ok_or("no attachments")?;
            let first: Option<Retained<AnyObject>> = msg_send![&*list, objectAtIndexedSubscript: 0usize];
            let into = match kind(i) { Kind::Rest => RGBA8, Kind::Luma => RG8, Kind::Motion => RGBA16F, Kind::Thought => RGBA16F, Kind::Gauge => RGBA32F, Kind::Color => format };
            let _: () = msg_send![&*first.ok_or("no attachment")?, setPixelFormat: into];
            if kind(i) == Kind::Thought {
                let second: Option<Retained<AnyObject>> = msg_send![&*list, objectAtIndexedSubscript: 1usize];
                let _: () = msg_send![&*second.ok_or("no attachment")?, setPixelFormat: into];
            }
            let mut error: *mut AnyObject = std::ptr::null_mut();
            let p: Option<Retained<AnyObject>> = msg_send![device, newRenderPipelineStateWithDescriptor: &*d, error: &mut error];
            pipes.push(Obj(p.ok_or_else(|| why(error))?));
        }
        let d: Option<Retained<AnyObject>> = msg_send![class!(MTLSamplerDescriptor), new];
        let d = d.ok_or("no descriptor")?;
        const LINEAR: usize = 1; // it stops at the picture's edges by default
        let _: () = msg_send![&*d, setMinFilter: LINEAR];
        let _: () = msg_send![&*d, setMagFilter: LINEAR];
        let sampler: Option<Retained<AnyObject>> = msg_send![device, newSamplerStateWithDescriptor: &*d];
        let queue: Option<Retained<AnyObject>> = msg_send![device, newCommandQueue];
        let queue = Obj(queue.ok_or("no queue")?);
        first_in_line(&queue);
        Ok(Tools { queue, sampler: Obj(sampler.ok_or("no sampler")?), pipes, format })
    }

    unsafe fn pass(&self, buffer: &AnyObject, shader: usize, from: [Option<&Obj>; 5], into: [Option<&Obj>; 2], values: [f32; 8]) -> Result<(), String> {
        let d: Option<Retained<AnyObject>> = msg_send![class!(MTLRenderPassDescriptor), renderPassDescriptor];
        let d = d.ok_or("no pass")?;
        let list: Option<Retained<AnyObject>> = msg_send![&*d, colorAttachments];
        let list = list.ok_or("no attachments")?;
        for (i, into) in into.iter().enumerate() {
            let Some(into) = into else { continue };
            let place: Option<Retained<AnyObject>> = msg_send![&*list, objectAtIndexedSubscript: i];
            let place = place.ok_or("no attachment")?;
            let _: () = msg_send![&*place, setTexture: &***into];
            const DONT_CARE: usize = 0; const STORE: usize = 1;
            let _: () = msg_send![&*place, setLoadAction: DONT_CARE];
            let _: () = msg_send![&*place, setStoreAction: STORE];
        }
        let e: Option<Retained<AnyObject>> = msg_send![buffer, renderCommandEncoderWithDescriptor: &*d];
        let e = e.ok_or("no encoder")?;
        let _: () = msg_send![&*e, setRenderPipelineState: &*self.pipes[shader]];
        let asks = placed_by(shader) != "whole";
        for (i, t) in from.iter().enumerate() {
            if let Some(t) = t { let _: () = msg_send![&*e, setFragmentTexture: &***t, atIndex: i]; }
            if let Some(t) = t.filter(|_| asks) { let _: () = msg_send![&*e, setVertexTexture: &**t, atIndex: i]; }
        }
        if asks { let _: () = msg_send![&*e, setVertexSamplerState: &*self.sampler, atIndex: 0usize]; }
        let _: () = msg_send![&*e, setFragmentSamplerState: &*self.sampler, atIndex: 0usize];
        let _: () = msg_send![&*e, setFragmentBytes: values.as_ptr().cast::<std::ffi::c_void>(), length: std::mem::size_of_val(&values), atIndex: 0usize];
        const TRIANGLE: usize = 3;
        let _: () = msg_send![&*e, drawPrimitives: TRIANGLE, vertexStart: 0usize, vertexCount: 3usize];
        let _: () = msg_send![&*e, endEncoding];
        Ok(())
    }
}

/// Which texture stands for one of the plan's images.
#[derive(Clone, Copy)]
enum Look<'a> { Is(&'a Obj), Slot(usize), Blank, Usual }

/// How many pixels to draw for the screen: all it has under the game. macOS would
/// only stretch the rest, and blur it. On a 5K screen it stops where enlarging would
/// cost more than it is worth.
unsafe fn output_size(game: &Obj, input: (usize, usize)) -> (usize, usize) {
    let bounds: Rect = msg_send![&**game, bounds];
    let scale = f64::from_bits(super::SCALE.load(Relaxed)).clamp(1.0, 3.0);
    let (w, h) = (input.0 as f64, input.1 as f64);
    let most = (5.3e6 / (w * h)).sqrt().min(3.0);
    let by = (bounds.size.w * scale / w).min(bounds.size.h * scale / h).min(most);
    // Hardly larger: sharpening alone does it.
    if by.is_nan() || by < 1.1 { return input; }
    ((w * by / 2.0).round() as usize * 2, (h * by / 2.0).round() as usize * 2)
}

impl Levels {
    unsafe fn new(device: &AnyObject, input: (usize, usize), output: (usize, usize), format: usize, sharp: bool, lift: bool) -> Option<Levels> {
        const DRAWN: usize = 1 | 4;
        let plan = Plan::new((input.0 as u32, input.1 as u32), (output.0 as u32, output.1 as u32), lift);
        let one = |s: (u32, u32), format| new_texture(device, (s.0 as usize, s.1 as usize, format), DRAWN);
        let (mut luma, mut rest) = (vec![], vec![]);
        for _ in 0..SLOTS {
            luma.push(plan.levels.iter().map(|l| one(*l, RG8)).collect::<Option<Vec<_>>>()?);
            rest.push(one(plan.rest_size(), RGBA8)?);
        }
        let mut motion = vec![];
        for level in 0..plan.levels.len() {
            let m = || one(Plan::motion_size(&plan.levels, level), RGBA16F);
            motion.push([m()?, m()?, m()?, m()?]);
        }
        let half = || one(plan.chosen_size(), RGBA16F);
        let (chosen, fine) = ([half()?, half()?], [half()?, half()?, half()?, half()?]);
        let coarse = || one(Plan::motion_size(&plan.levels, 0), RGBA16F);
        let past = [coarse()?, coarse()?];
        let (camera, blank) = (one((2, 1), RGBA16F)?, one((1, 1), R8)?);
        let (clean, detail, thoughts) = if input == output { (blank.clone(), blank.clone(), vec![]) } else { (one(plan.input, format)?, one(plan.input, RGBA16F)?, vec![one(plan.input, RGBA16F)?, one(plan.input, RGBA16F)?, one(plan.input, RGBA16F)?, one(plan.input, RGBA16F)?]) };
        let gauge = one((CELLS as u32, CELLS as u32), RGBA32F)?;
        let mut polished = vec![];
        if sharp { for _ in 0..3 { polished.push((0, None)); } }
        let lit = if lift { (0..SLOTS).map(|_| one(plan.input, format)).collect::<Option<Vec<_>>>()? } else { vec![] };
        Some(Levels { lit, light: (0.0, 1.0), plan, luma, rest, learned: [0; SLOTS], motion, motion_of: (0, 0), chosen, fine, camera, clean, detail, gauge, thoughts, blank, past, polished })
    }

    /// Only what enlarging one picture takes.
    unsafe fn small(device: &AnyObject, input: (usize, usize), output: (usize, usize), format: usize, lift: bool) -> Option<Levels> {
        let plan = Plan::new((input.0 as u32, input.1 as u32), (output.0 as u32, output.1 as u32), lift);
        let blank = new_texture(device, (1, 1, R8), 1 | 4)?;
        let clean = new_texture(device, (input.0, input.1, format), 1 | 4)?;
        let more = || new_texture(device, (input.0, input.1, RGBA16F), 1 | 4);
        let (detail, thoughts) = if input == output { (blank.clone(), vec![]) } else { (more()?, vec![more()?, more()?, more()?, more()?]) };
        let gauge = new_texture(device, (CELLS, CELLS, RGBA32F), 1 | 4)?;
        let past = [blank.clone(), blank.clone()];
        let lit = if lift { vec![new_texture(device, (input.0, input.1, format), 1 | 4)?] } else { vec![] };
        Some(Levels { lit, light: (0.0, 1.0), past, plan, luma: vec![], rest: vec![], learned: [0; SLOTS], motion: vec![], motion_of: (0, 0), chosen: [blank.clone(), blank.clone()], fine: std::array::from_fn(|_| blank.clone()), camera: blank.clone(), clean, detail, gauge, thoughts, blank, polished: vec![] })
    }

    /// One of the game's pictures the way it gets shown. Each one is enlarged once, however
    /// many pictures are made from it. `keep` is the number of another one that is needed as well.
    unsafe fn polish(&mut self, tools: &Tools, buffer: &AnyObject, frame: &Frame, picture: &Obj, keep: u64) -> Result<Obj, String> {
        if self.polished.is_empty() { return Ok(if self.plan.lift { self.lit[frame.slot].clone() } else { picture.clone() }); }
        if let Some(p) = self.polished.iter().find(|p| p.0 == frame.number) { if let Some(p) = &p.1 { return Ok(p.clone()); } }
        let (w, h) = (self.plan.output.0 as usize, self.plan.output.1 as usize);
        let merged = lock(&MERGED)[frame.slot].clone().filter(|m| m.0 == frame.number && size_of(&m.1).0 == w && size_of(&m.1).1 == h).map(|m| m.1);
        if let Some(m) = merged.as_ref().filter(|m| !self.plan.lift && size_of(m).2 == tools.format) { return Ok(m.clone()); }
        let oldest = (0..self.polished.len()).filter(|&i| self.polished[i].0 != keep || keep == 0).min_by_key(|&i| self.polished[i].0).ok_or("no place")?;
        let into = match &self.polished[oldest].1 {
            Some(t) => t.clone(),
            None => { let device: Option<Retained<AnyObject>> = msg_send![&**picture, device]; new_texture(&*device.ok_or("no device")?, (w, h, tools.format), 1 | 4).ok_or("no memory")? }
        };
        self.polished[oldest] = (frame.number, Some(into.clone()));
        if let Some(m) = merged {
            tools.pass(buffer, LIFT, [Some(&m), None, None, None, None], [Some(&into), None], [0.0, 0.0, 0.0, 0.0, self.light.0, self.light.1, w as f32, h as f32])?;
            return Ok(into);
        }
        self.run(tools, buffer, &self.plan.polish(CLEAN.load(Relaxed), Image::Output), 1.0, |i| match i { Image::Color { .. } => Look::Is(picture), Image::Lit { .. } => Look::Slot(frame.slot), Image::Output => Look::Is(&into), _ => Look::Usual })?;
        Ok(into)
    }

    unsafe fn run<'a>(&self, tools: &Tools, buffer: &AnyObject, steps: &[Step], t: f32, look: impl Fn(Image) -> Look<'a>) -> Result<(), String> {
        let get = |i: Image| -> Option<Obj> {
            if i == Image::None { return None; }
            Some(match (look(i), i) {
                (Look::Is(t), _) => t.clone(),
                (Look::Slot(s), Image::Rest { .. }) => self.rest[s].clone(),
                (Look::Slot(s), Image::Lit { .. }) => self.lit[s].clone(),
                (_, Image::Lit { .. }) => self.lit.first().unwrap_or(&self.blank).clone(),
                (Look::Slot(s), Image::Luma { level, .. }) => self.luma[s][level].clone(),
                (_, Image::Motion { level, smooth, back }) => self.motion[level][smooth as usize + 2 * back as usize].clone(),
                (_, Image::Past { back }) => self.past[back as usize].clone(),
                (_, Image::Chosen { smooth }) => self.chosen[smooth as usize].clone(),
                (_, Image::Fine { smooth, back }) => self.fine[smooth as usize + 2 * back as usize].clone(),
                (_, Image::Camera) => self.camera.clone(),
                (_, Image::Clean) => self.clean.clone(),
                (_, Image::Detail) => self.detail.clone(),
                (_, Image::Gauge) => self.gauge.clone(),
                (_, Image::Thought { step, part }) => self.thoughts.get(step * 2 + part).unwrap_or(&self.blank).clone(),
                _ => self.blank.clone(),
            })
        };
        let soft = SOFT.load(Relaxed);
        for s in steps {
            if s.shader == GAUGE && !gauges() { continue; }
            let from = [get(s.cur), get(s.prev), get(s.motion), get(s.back), get(s.mask)];
            let (into, also) = (get(s.into).ok_or("no target")?, get(s.also));
            let t = if s.shader == REFINE { CLEAN.load(Relaxed) as u8 as f32 } else if s.shader == LIFT { self.light.0 } else if s.shader == ENLARGE { self.plan.enlarging(soft) } else { t };
            // Enlarging brings its own sharpness: before it, only noise goes.
            let sharpness = if s.shader == LIFT { self.light.1 } else if s.shader == ENLARGE { strong() } else if s.into == Image::Clean { 0.0 } else { 0.5 };
            tools.pass(buffer, if soft { for_soft(s.shader) } else { s.shader }, from.each_ref().map(|f| f.as_ref()), [Some(&into), also.as_ref()], params(s, t, sharpness))?;
            if s.shader == GAUGE { read_gauge(buffer, &into); }
        }
        Ok(())
    }
}

impl Upscaler {
    /// On, off, or on without an effect.
    pub fn working(&self) -> Option<bool> { match self { Upscaler::Off => Some(false), Upscaler::On { .. } => Some(true), _ => None } }
    pub fn text(&self) -> String {
        match self {
            Upscaler::Off => "Upscaler off".into(),
            Upscaler::Broken => "Upscaler on, but this game does not allow it".into(),
            Upscaler::Waiting => "Upscaler on, getting ready".into(),
            Upscaler::Restart => "Upscaler on after a restart".into(),
            Upscaler::Full => "Upscaler on, but the game fills the screen by itself".into(),
            Upscaler::On { from, to, .. } if super::large::used() => format!("Upscaler on: {}×{} › {}×{}, detail from several frames", from.0, from.1, to.0, to.1),
            Upscaler::On { from, to, clean } => format!("Upscaler on: {}×{} › {}×{}, denoiser {}", from.0, from.1, to.0, to.1, match clean { Some(true) => "on", Some(false) => "off", None => "testing" }),
        }
    }
}

/// Which of the two networks looks at the game's picture, and how much of what it says is taken.
pub fn look_text() -> String {
    if super::large::used() { return String::new(); }
    fits().filter(|_| enlarged().is_some()).map_or(String::new(), |f| format!(", network for {} pictures at {:.0} %", if f.soft { "soft" } else { "crisp" }, f.strength * 100.0))
}

/// Leaves a line for the Winepress app about what the upscaler does.
pub fn tell() {
    static SAID: Mutex<String> = Mutex::new(String::new());
    if CAPTURED.load(Relaxed) == 0 && super::LAYER_AT.load(Relaxed).is_null() { return; }
    let (now, mut said) = (upscaler().text(), lock(&SAID));
    if *said != now && std::fs::write(super::setup().folder.join("upscaler"), &now).is_ok() { *said = now; }
}
