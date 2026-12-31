//! The window's look on macOS: the page is see-through, and behind it lies the
//! system's own material, with a floating glass panel under the sidebar where
//! macOS has one (macOS 26 and newer). Every class is looked up by name, and
//! nothing here is needed for the app to work: if a step fails, the page keeps
//! its own plain background.
use objc2::rc::Retained;
use objc2::runtime::{AnyClass, AnyObject};
use objc2::{msg_send, sel};

#[repr(C)]
#[derive(Clone, Copy)]
struct Rect { x: f64, y: f64, w: f64, h: f64 }
unsafe impl objc2::Encode for Rect {
    const ENCODING: objc2::Encoding = objc2::Encoding::Struct(
        "CGRect",
        &[
            objc2::Encoding::Struct("CGPoint", &[f64::ENCODING, f64::ENCODING]),
            objc2::Encoding::Struct("CGSize", &[f64::ENCODING, f64::ENCODING]),
        ],
    );
}

/// The sidebar's width and the gap around it, the same as in ui.html.
const SIDEBAR: f64 = 232.0;
const GAP: f64 = 8.0;
const RADIUS: f64 = 18.0;

/// Puts the material behind the page. Returns which kind it is, for the page.
pub fn install(window: *mut std::ffi::c_void) -> Option<&'static str> {
    let done = objc2::exception::catch(std::panic::AssertUnwindSafe(|| unsafe { build(window.cast()) }));
    done.ok().flatten()
}

unsafe fn build(window: *mut AnyObject) -> Option<&'static str> {
    let window = window.as_ref()?;
    let content: Option<Retained<AnyObject>> = msg_send![window, contentView];
    let content = content?;
    let bounds: Rect = msg_send![&*content, bounds];
    const BELOW: isize = -1;
    const WIDTH: usize = 2; const RIGHT: usize = 4; const HEIGHT: usize = 16; // what may stretch

    let effect = AnyClass::get(c"NSVisualEffectView")?;
    let view: Option<Retained<AnyObject>> = msg_send![effect, new];
    let view = view?;
    const UNDER_WINDOW: isize = 21; const BEHIND_WINDOW: isize = 0; const FOLLOWS_WINDOW: isize = 0;
    let _: () = msg_send![&*view, setMaterial: UNDER_WINDOW];
    let _: () = msg_send![&*view, setBlendingMode: BEHIND_WINDOW];
    let _: () = msg_send![&*view, setState: FOLLOWS_WINDOW];
    let _: () = msg_send![&*view, setFrame: bounds];
    let _: () = msg_send![&*view, setAutoresizingMask: WIDTH | HEIGHT];
    let _: () = msg_send![&*content, addSubview: &*view, positioned: BELOW, relativeTo: std::ptr::null::<AnyObject>()];

    let Some(glass) = AnyClass::get(c"NSGlassEffectView") else { return Some("vibrant") };
    let panel: Option<Retained<AnyObject>> = msg_send![glass, new];
    let Some(panel) = panel else { return Some("vibrant") };
    let frame = Rect { x: GAP, y: GAP, w: SIDEBAR, h: bounds.h - 2.0 * GAP };
    let _: () = msg_send![&*panel, setFrame: frame];
    let _: () = msg_send![&*panel, setAutoresizingMask: RIGHT | HEIGHT];
    let rounds: bool = msg_send![&*panel, respondsToSelector: sel!(setCornerRadius:)];
    if rounds { let _: () = msg_send![&*panel, setCornerRadius: RADIUS]; }
    const ABOVE: isize = 1;
    let _: () = msg_send![&*content, addSubview: &*panel, positioned: ABOVE, relativeTo: &*view];
    Some("glass")
}
