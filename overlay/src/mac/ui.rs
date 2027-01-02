//! Shows the menu and the frame rate over the game, and takes the keyboard and
//! mouse while the menu is open.
use super::sys::{at_once, now, set_picture, Obj, Point, Rect};
use super::{boost, lock, report, note, setup, versus, GAME, HZ, LAYER};
use crate::button::{self, Button, Done, Show, Side};
use crate::menu::{Act, Menu};
use crate::paint;
use objc2::rc::Retained;
use objc2::runtime::{AnyClass, AnyObject, Imp, Sel};
use objc2::{class, msg_send, sel};
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering::Relaxed};
use std::sync::{Mutex, OnceLock};

struct Open { panel: Obj, arrow: Obj, scale: f64, pointer: (f32, f32) }
#[derive(Default)]
struct State { menu: Option<Menu>, open: Option<Open>, font: Option<fontdue::Font>, held: u32, counter: Option<(Obj, String)>, button: Option<Button>, shown: Option<(Obj, Look)>, since: f64 }
/// How the button looks right now; it is only drawn again when that changes.
#[derive(Clone, Copy, PartialEq)]
struct Look { over: bool, hint: bool, left: bool, free: bool, at: (f64, f64), wide: f64 }
static STATE: Mutex<Option<State>> = Mutex::new(None);
static OPEN: AtomicBool = AtomicBool::new(false);
static CLOSED_AT: AtomicU32 = AtomicU32::new(0);
/// Whether the button is there, so that most events cost nothing without it.
static BUTTON: AtomicBool = AtomicBool::new(false);

type Send_ = unsafe extern "C-unwind" fn(*mut AnyObject, Sel, *mut AnyObject);
static SEND: OnceLock<Send_> = OnceLock::new();

pub fn install(app: &AnyClass) -> bool {
    let Some(method) = app.instance_method(sel!(sendEvent:)) else { return false };
    unsafe {
        let _ = SEND.set(std::mem::transmute::<Imp, Send_>(method.implementation()));
        method.set_implementation(std::mem::transmute::<Send_, Imp>(send_event));
    }
    true
}

unsafe extern "C-unwind" fn send_event(this: *mut AnyObject, sel: Sel, event: *mut AnyObject) {
    let mut ours = false;
    if !event.is_null() { super::guarded(|| ours = take(&*event)); }
    if !ours { SEND.get().expect("set before use")(this, sel, event); }
}

const LEFT_DOWN: usize = 1; const LEFT_UP: usize = 2; const RIGHT_DOWN: usize = 3; const RIGHT_UP: usize = 4;
const MOVED: usize = 5; const DRAGGED: usize = 6; const KEY_DOWN: usize = 10; const SCROLL: usize = 22; const OTHER_DOWN: usize = 25; const OTHER_UP: usize = 26;

/// Looks at an event before the game does. True if it was for the menu.
unsafe fn take(event: &AnyObject) -> bool {
    let kind: usize = msg_send![event, type];
    static CHECKED: Mutex<f64> = Mutex::new(0.0);
    // The first event of any kind too: someone who plays with a gamepad may never press a key.
    static ASKED: AtomicBool = AtomicBool::new(false);
    if kind == KEY_DOWN || kind == LEFT_DOWN || !ASKED.swap(true, Relaxed) {
        let mut at = lock(&CHECKED);
        if now() - *at > 2.0 { *at = now(); super::update_screen(); }
    }
    if BUTTON.load(Relaxed) && !OPEN.load(Relaxed) && matches!(kind, LEFT_DOWN | LEFT_UP | MOVED | DRAGGED) {
        if let Some(ours) = on_button(event, kind) { return ours; }
    }
    // Most events: nothing to do, and no time to lose.
    if kind != KEY_DOWN && !OPEN.load(Relaxed) && CLOSED_AT.load(Relaxed) == 0 { return false; }
    let mut state = lock(&STATE);
    let s = state.get_or_insert_default();
    if kind == KEY_DOWN {
        let key: u16 = msg_send![event, keyCode];
        let again: bool = msg_send![event, isARepeat];
        let flags: usize = msg_send![event, modifierFlags];
        const ESCAPE: u16 = 53; const OPTION: usize = 1 << 19;
        if s.open.is_none() {
            // Esc alone always belongs to the game, whose own menu it opens.
            return key == ESCAPE && !again && flags & OPTION != 0 && open(s);
        }
        let act = match (key, again) {
            (ESCAPE, false) => Act::Close,
            (126, _) => { step(s, -1); Act::None }
            (125, _) | (48, _) => { step(s, 1); Act::None }
            (123, _) => press(s, -1, true),
            (124, _) => press(s, 1, true),
            (36 | 76 | 49, false) => press(s, 1, false),
            _ => Act::None,
        };
        finish(s, act);
        return true;
    }
    // Buttons that went down in the menu must come up unseen as well, and those
    // that the game saw go down must be seen coming up.
    let down = [LEFT_DOWN, RIGHT_DOWN, OTHER_DOWN].iter().position(|k| *k == kind);
    let up = [LEFT_UP, RIGHT_UP, OTHER_UP].iter().position(|k| *k == kind);
    if let Some(b) = up {
        let mine = s.held & (1 << b) != 0;
        s.held &= !(1 << b);
        if s.open.is_none() && s.held == 0 { CLOSED_AT.store(0, Relaxed); }
        return mine;
    }
    if s.open.is_none() { return false; }
    if let Some(b) = down {
        s.held |= 1 << b;
        let over = s.open.as_ref().and_then(|o| paint::row_at(s.menu.as_ref()?, o.pointer.0, o.pointer.1));
        if let Some(row) = over {
            if let Some(m) = s.menu.as_mut() { m.point(row); }
            let act = press(s, if b == 1 { -1 } else { 1 }, false);
            finish(s, act);
        }
        return true;
    }
    match kind {
        5 | 6 | 7 | 27 => { let dx: f64 = msg_send![event, deltaX]; let dy: f64 = msg_send![event, deltaY]; move_pointer(s, dx, dy); true }
        SCROLL => true,
        _ => false, // keys coming up, the app changing: all the game's
    }
}

/// Whether the game shows a pointer. While it does not, the mouse turns the
/// camera, and a click must never land on the button.
unsafe fn pointer_free() -> bool {
    static CONTROL: OnceLock<Option<(usize, Vec<isize>)>> = OnceLock::new();
    let found = CONTROL.get_or_init(|| {
        let class = AnyClass::get(c"WineApplicationController")?;
        let one: *mut AnyObject = msg_send![class, sharedController];
        let at = [c"cursorHidden", c"clientWantsCursorHidden"].iter().filter_map(|n| class.instance_variable(n)).map(|v| v.offset()).collect();
        (!one.is_null()).then_some((one as usize, at))
    });
    match found { Some((one, at)) => at.iter().all(|o| *((*one as *const u8).offset(*o)) == 0), None => true }
}

/// Where an event is in the game's picture, from the top left, and how large that is.
unsafe fn spot(event: &AnyObject, layer: &AnyObject) -> Option<((f64, f64), f64, f64)> {
    let view: *mut AnyObject = msg_send![layer, delegate];
    let view = view.as_ref()?;
    let (window, home): (*mut AnyObject, *mut AnyObject) = (msg_send![event, window], msg_send![view, window]);
    if window.is_null() || window != home { return None; }
    let at: Point = msg_send![event, locationInWindow];
    let at: Point = msg_send![view, convertPoint: at, fromView: std::ptr::null_mut::<AnyObject>()];
    let bounds: Rect = msg_send![view, bounds];
    let flipped: bool = msg_send![view, isFlipped];
    let (x, y) = (at.x - bounds.at.x, at.y - bounds.at.y);
    Some(((x, if flipped { y } else { bounds.size.h - y }), bounds.size.w, bounds.size.h))
}

/// An event while the button is there. `None` if it has nothing to do with it.
unsafe fn on_button(event: &AnyObject, kind: usize) -> Option<bool> {
    let layer = lock(&LAYER).clone()?;
    let mut state = lock(&STATE);
    let s = state.as_mut()?;
    let wide = s.shown.as_ref()?.1.wide;
    let b = s.button.as_mut()?;
    let spot = spot(event, &layer);
    if kind == LEFT_UP {
        if !b.held() { return None; }
        let (_, w, h) = spot.unwrap_or(((0.0, 0.0), 0.0, 0.0));
        let done = if w > 0.0 { b.release(w, h) } else { b.forget(); Done::Nothing };
        match done {
            Done::Clicked => { b.over = false; show_button(s, &layer); open(s); }
            Done::Moved => { let _ = std::fs::write(setup().folder.join("button.at"), b.text()); show_button(s, &layer); }
            Done::Nothing => show_button(s, &layer),
        }
        return Some(true);
    }
    let (at, w, h) = spot?;
    if !b.held() && !pointer_free() { return None; }
    let before = b.over;
    let ours = if kind == LEFT_DOWN { b.press(at, wide, w, h) } else { b.moved(at, wide, w, h) };
    if b.dragged() || b.over != before { show_button(s, &layer); }
    ours.then_some(true)
}

/// Puts the button where it belongs, or takes it away.
unsafe fn show_button(s: &mut State, layer: &Obj) {
    let free = pointer_free();
    let wanted = match button::show(&std::fs::read_to_string(setup().folder.join("button")).unwrap_or_default()) {
        Show::Always => true, Show::WithPointer => free, Show::Never => false,
    } && s.open.is_none();
    if s.button.is_none() { s.button = Some(Button::read(&std::fs::read_to_string(setup().folder.join("button.at")).unwrap_or_default())); }
    let bounds: Rect = msg_send![&**layer, bounds];
    // A launcher's small window has no room for it.
    if !wanted || bounds.size.w < 480.0 || bounds.size.h < 320.0 {
        if let Some(b) = s.button.as_mut() { b.forget(); }
        BUTTON.store(false, Relaxed);
        if let Some((l, _)) = s.shown.take() { at_once(|| { let _: () = msg_send![&*l, removeFromSuperlayer]; }); }
        return;
    }
    if s.since == 0.0 { s.since = now(); }
    let hint = now() - s.since < 12.0;
    let font = s.font.get_or_insert_with(paint::font);
    let Some(b) = s.button.as_ref() else { return };
    let wide = paint::button_width(font, hint) as f64;
    let look = Look { over: b.over || b.held(), hint, left: b.side == Side::Left, free, at: b.place(wide, bounds.size.w, bounds.size.h), wide };
    if s.shown.is_none() {
        let Some(l) = new_layer() else { return };
        s.shown = Some((l, Look { wide: -1.0, ..look }));
        note("menu button shown");
    }
    let Some((l, old)) = s.shown.as_mut() else { return };
    let parent: *mut AnyObject = msg_send![&**l, superlayer];
    let lost = !std::ptr::eq(parent, &*layer.0);
    if *old != look || lost {
        let same = (old.over, old.hint, old.left, old.wide) == (look.over, look.hint, look.left, look.wide);
        at_once(|| {
            let _: () = msg_send![&**l, setZPosition: 950.0f64];
            if lost { let _: () = msg_send![&**layer, addSublayer: &**l]; }
            place(l, layer, look.at.0, look.at.1, look.wide, button::SIZE);
            if !same || lost { set_picture(l, &paint::button(font, look.over, look.hint, look.left, 2.0)); }
            let _: () = msg_send![&**l, setOpacity: if look.over || look.hint { 1.0f32 } else if look.free { 0.6 } else { 0.3 }];
        });
        *old = look;
    }
    BUTTON.store(true, Relaxed);
}

fn status() -> String {
    let game = lock(&GAME).as_ref().map(|m| m.fps(now())).unwrap_or(0.0);
    let shown = boost::shown();
    let speed = if shown > game + 2.0 { format!("{game:.0} › {shown:.0} FPS") } else { format!("{game:.0} FPS") };
    let mode = match setup().mode.as_str() { "d3dmetal" => "D3DMetal", "dxmt" => "Winepress", "dxvk" => "DXVK", "d9vk" => "D9VK", _ => "WineD3D" };
    let size = super::way();
    // The upscaler's own line below says what it makes of that.
    let size = size.rsplit_once(" › ").filter(|_| boost::enlarged().is_some()).map_or(size.clone(), |s| s.0.to_string());
    if size == "-" { format!("{speed} · {mode}") } else { format!("{speed} · {mode} · {size}") }
}

fn upscaler(up: &(String, Option<bool>)) -> (&str, Option<bool>) { (&up.0, up.1) }
fn rates() -> Vec<f32> { lock(&GAME).as_ref().map(|m| m.rates()[m.rates().len().saturating_sub(40)..].to_vec()).unwrap_or_default() }

fn remark(menu: &Menu) -> String {
    let hdr = boost::hdr_text();
    if !hdr.is_empty() && matches!(menu.rows.get(menu.at), Some(crate::menu::Row::Setting { key: "hdr", .. })) { return hdr; }
    let boost = boost::note_text();
    if !boost.is_empty() { return boost; }
    if hdr.contains("brightness") { return hdr; }
    let game = lock(&GAME).as_ref().map(|m| m.fps(now())).unwrap_or(0.0);
    let load = std::fs::read_to_string(setup().folder.join("load")).unwrap_or_default();
    crate::menu::advice(&load, game, HZ.load(Relaxed) as f64, f64::from_bits(super::LIMIT.load(Relaxed)), super::waited()).into()
}

unsafe fn new_layer() -> Option<Obj> {
    let l: Option<Retained<AnyObject>> = msg_send![class!(CALayer), layer];
    l.map(Obj)
}
/// Places a layer by its distance from the top left, whichever way up its parent is.
unsafe fn place(layer: &AnyObject, parent: &AnyObject, x: f64, y: f64, w: f64, h: f64) {
    let flipped: bool = msg_send![parent, contentsAreFlipped];
    let bounds: Rect = msg_send![parent, bounds];
    let y = if flipped { y } else { bounds.size.h - y - h };
    let _: () = msg_send![layer, setFrame: Rect::new(x, y, w, h)];
}

unsafe fn open(s: &mut State) -> bool {
    let Some(game) = lock(&LAYER).clone() else { return false };
    let font = s.font.get_or_insert_with(paint::font);
    let menu = s.menu.get_or_insert_with(|| Menu::new(setup().folder.clone(), &setup().modes, &setup().sizes, &setup().versus));
    menu.comparing(versus::waiting());
    menu.opened();
    let bounds: Rect = msg_send![&*game, bounds];
    let (w, h) = (paint::WIDTH as f64, paint::height(menu) as f64);
    let scale = ((bounds.size.h - 16.0) / h).min((bounds.size.w - 16.0) / w).min(1.0);
    if scale < 0.3 { return false; }
    let (Some(panel), Some(arrow)) = (new_layer(), new_layer()) else { return false };
    let up = boost::upscaler();
    let up = (up.text(), up.working());
    let picture = paint::menu(font, menu, &status(), upscaler(&up), &remark(menu), &rates(), 2.0);
    let pointer = (w as f32 / 2.0, paint::HEAD + 18.0); // on "Resume"
    at_once(|| {
        let _: () = msg_send![&*panel, setZPosition: 1000.0f64];
        let _: () = msg_send![&*game, addSublayer: &*panel];
        place(&panel, &game, ((bounds.size.w - w * scale) / 2.0).round(), ((bounds.size.h - h * scale) / 2.0).round(), w * scale, h * scale);
        set_picture(&panel, &picture);
        let _: () = msg_send![&*panel, addSublayer: &*arrow];
        set_picture(&arrow, &paint::pointer(2.0));
    });
    s.open = Some(Open { panel, arrow, scale, pointer });
    move_pointer(s, 0.0, 0.0);
    let _: () = msg_send![class!(NSCursor), hide];
    OPEN.store(true, Relaxed);
    note("menu opened");
    show_button(s, &game);
    true
}

unsafe fn close(s: &mut State) {
    let Some(o) = s.open.take() else { return };
    at_once(|| { let _: () = msg_send![&*o.panel, removeFromSuperlayer]; });
    let _: () = msg_send![class!(NSCursor), unhide];
    CLOSED_AT.store((s.held != 0) as u32, Relaxed);
    OPEN.store(false, Relaxed);
    if let Some(game) = lock(&LAYER).clone() { show_button(s, &game); }
}

fn redraw(s: &State) {
    let (Some(o), Some(m), Some(f)) = (&s.open, &s.menu, &s.font) else { return };
    let up = boost::upscaler();
    let up = (up.text(), up.working());
    let picture = paint::menu(f, m, &status(), upscaler(&up), &remark(m), &rates(), 2.0);
    at_once(|| { set_picture(&o.panel, &picture); });
}
fn step(s: &mut State, by: isize) { if let Some(m) = s.menu.as_mut() { m.step(by); } redraw(s); }
fn press(s: &mut State, by: isize, arrow: bool) -> Act {
    let act = s.menu.as_mut().map(|m| m.press(by, arrow)).unwrap_or(Act::None);
    if act == Act::Changed { super::apply_settings(); }
    redraw(s);
    act
}
unsafe fn finish(s: &mut State, act: Act) {
    if matches!(act, Act::Close | Act::Restart | Act::Quit | Act::Report | Act::Compare | Act::Stop) { close(s); }
    // Of the game, not of the menu.
    match act { Act::Report => report::begin(), Act::Compare => versus::begin(), Act::Stop => versus::stop(), _ => {} }
}

unsafe fn move_pointer(s: &mut State, dx: f64, dy: f64) {
    let Some(menu) = s.menu.as_mut() else { return };
    let Some(o) = s.open.as_mut() else { return };
    let high = paint::height(menu);
    o.pointer.0 = (o.pointer.0 + (dx / o.scale) as f32).clamp(0.0, paint::WIDTH - 4.0);
    o.pointer.1 = (o.pointer.1 + (dy / o.scale) as f32).clamp(0.0, high - 4.0);
    let (x, y, k) = (o.pointer.0 as f64, o.pointer.1 as f64, o.scale);
    let e = paint::POINTER_EDGE as f64;
    let (pw, ph) = (paint::POINTER.0 as f64, paint::POINTER.1 as f64);
    at_once(|| place(&o.arrow, &o.panel, (x - e) * k, (y - e) * k, pw * k, ph * k));
    let before = menu.at;
    if dx != 0.0 || dy != 0.0 { if let Some(row) = paint::row_at(menu, o.pointer.0, o.pointer.1) { menu.point(row); } }
    if menu.at != before { redraw(s); }
}

/// Twice a second, on a thread of its own.
pub fn tick() {
    let live = super::apply_settings();
    boost::follow();
    static ROUND: AtomicU32 = AtomicU32::new(0);
    let round = ROUND.fetch_add(1, Relaxed);
    if round % 20 == 19 { super::save_results(&live); }
    super::large::tick();
    if round % 2 == 1 { super::update_screen(); boost::look_for_room(); }
    let mut state = lock(&STATE);
    let s = state.get_or_insert_default();
    if s.open.is_some() { redraw(s); }
    let game = lock(&GAME).as_ref().map(|m| m.fps(now())).unwrap_or(0.0);
    boost::balance(game);
    super::note_boost(game);
    super::trace(game);
    report::tick();
    versus::tick();
    boost::tell();
    let Some(layer) = lock(&LAYER).clone() else { return };
    super::tell_away();
    unsafe {
        show_button(s, &layer);
        let said = report::message().or_else(versus::message);
        if !live.fps && said.is_none() {
            if let Some((l, _)) = s.counter.take() { at_once(|| { let _: () = msg_send![&*l, removeFromSuperlayer]; }); }
            return;
        }
        let shown = boost::shown();
        let text = if shown > game + 2.0 { format!("{game:.0} › {shown:.0} FPS") } else { format!("{game:.0} FPS") };
        let text = said.unwrap_or_else(|| match boost::upscaler().working() { Some(true) => text + " · Upscaler on", Some(false) => text + " · Upscaler off", None => text + " · Upscaler idle" });
        if s.counter.is_none() { s.counter = new_layer().map(|l| (l, String::new())); }
        let font = s.font.get_or_insert_with(paint::font);
        let Some((l, old)) = s.counter.as_mut() else { return };
        let parent: *mut AnyObject = msg_send![&**l, superlayer];
        if *old == text && std::ptr::eq(parent, &*layer.0) { return; }
        let c = paint::counter(font, &text, 2.0);
        at_once(|| {
            let _: () = msg_send![&**l, setZPosition: 900.0f64];
            if !std::ptr::eq(parent, &*layer.0) { let _: () = msg_send![&*layer, addSublayer: &**l]; }
            place(l, &layer, 12.0, 12.0, c.w as f64 / 2.0, c.h as f64 / 2.0);
            set_picture(l, &c);
        });
        *old = text;
    }
}

pub fn refresh_period() -> f64 { 1.0 / HZ.load(Relaxed).max(24) as f64 }
