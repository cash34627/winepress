//! Small pieces of macOS: time, geometry, pictures.
use crate::paint::Canvas;
use objc2::encode::{Encode, Encoding};
use objc2::rc::Retained;
use objc2::runtime::AnyObject;
use objc2::{class, msg_send};
use std::ffi::{c_void, CStr};

/// An object that may be used from any thread, as Metal's and layers' may.
#[derive(Clone)]
pub struct Obj(pub Retained<AnyObject>);
unsafe impl Send for Obj {}
unsafe impl Sync for Obj {}
impl std::ops::Deref for Obj { type Target = AnyObject; fn deref(&self) -> &AnyObject { &self.0 } }

#[repr(C)] #[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Size { pub w: f64, pub h: f64 }
#[repr(C)] #[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Point { pub x: f64, pub y: f64 }
#[repr(C)] #[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Rect { pub at: Point, pub size: Size }
unsafe impl Encode for Size { const ENCODING: Encoding = Encoding::Struct("CGSize", &[f64::ENCODING, f64::ENCODING]); }
unsafe impl Encode for Point { const ENCODING: Encoding = Encoding::Struct("CGPoint", &[f64::ENCODING, f64::ENCODING]); }
unsafe impl Encode for Rect { const ENCODING: Encoding = Encoding::Struct("CGRect", &[Point::ENCODING, Size::ENCODING]); }
impl Rect { pub fn new(x: f64, y: f64, w: f64, h: f64) -> Rect { Rect { at: Point { x, y }, size: Size { w, h } } } }

extern "C" {
    fn mach_absolute_time() -> u64;
    fn mach_timebase_info(info: *mut [u32; 2]) -> i32;
    fn mach_wait_until(deadline: u64) -> i32;
    fn pthread_set_qos_class_self_np(class: u32, relative: i32) -> i32;
}
fn tick() -> f64 {
    static TICK: std::sync::OnceLock<f64> = std::sync::OnceLock::new();
    *TICK.get_or_init(|| { let mut i = [1u32; 2]; unsafe { mach_timebase_info(&mut i) }; i[0] as f64 / i[1].max(1) as f64 / 1e9 })
}
/// Seconds on the clock that Metal and Core Animation use.
pub fn now() -> f64 { unsafe { mach_absolute_time() as f64 * tick() } }
pub fn sleep_until(at: f64) { if at > now() { unsafe { mach_wait_until((at / tick()) as u64); } } }
pub fn urgent() { unsafe { pthread_set_qos_class_self_np(0x21, 0); } }

pub fn ns_string(s: &str) -> Option<Retained<AnyObject>> {
    let c = std::ffi::CString::new(s).ok()?;
    unsafe { msg_send![class!(NSString), stringWithUTF8String: c.as_ptr()] }
}
pub fn text_of(o: &AnyObject) -> String {
    unsafe {
        let s: Option<Retained<AnyObject>> = msg_send![o, description];
        let Some(s) = s else { return String::new() };
        let p: *const std::ffi::c_char = msg_send![&*s, UTF8String];
        if p.is_null() { String::new() } else { CStr::from_ptr(p).to_string_lossy().into_owned() }
    }
}

pub unsafe fn look<T: Copy>(name: &CStr) -> Option<T> {
    let p = libc::dlsym(libc::RTLD_DEFAULT, name.as_ptr());
    if p.is_null() { None } else { Some(std::mem::transmute_copy::<*mut c_void, T>(&p)) }
}

type P = *mut c_void;
/// Shows a drawing in a layer.
pub fn set_picture(layer: &AnyObject, c: &Canvas) -> Option<()> {
    unsafe {
        let data: unsafe extern "C" fn(P, *const u8, isize) -> P = look(c"CFDataCreate")?;
        let provider: unsafe extern "C" fn(P) -> P = look(c"CGDataProviderCreateWithCFData")?;
        let space: unsafe extern "C" fn() -> P = look(c"CGColorSpaceCreateDeviceRGB")?;
        #[allow(clippy::type_complexity)]
        let image: unsafe extern "C" fn(usize, usize, usize, usize, usize, P, u32, P, *const f64, bool, i32) -> P = look(c"CGImageCreate")?;
        let release: unsafe extern "C" fn(P) = look(c"CFRelease")?;
        let d = data(std::ptr::null_mut(), c.data.as_ptr(), c.data.len() as isize);
        if d.is_null() { return None; }
        let (p, s) = (provider(d), space());
        const PREMULTIPLIED_LAST: u32 = 1;
        let i = if p.is_null() || s.is_null() { std::ptr::null_mut() } else { image(c.w, c.h, 8, 32, c.w * 4, s, PREMULTIPLIED_LAST, p, std::ptr::null(), true, 0) };
        if !i.is_null() { let _: () = msg_send![layer, setContents: i.cast::<AnyObject>()]; }
        for o in [i, s, p, d] { if !o.is_null() { release(o); } }
        (!i.is_null()).then_some(())
    }
}

/// Changes layers at once, without the usual animations, from any thread.
pub fn at_once(f: impl FnOnce()) {
    unsafe {
        let _: () = msg_send![class!(CATransaction), begin];
        let _: () = msg_send![class!(CATransaction), setDisableActions: true];
        f();
        let _: () = msg_send![class!(CATransaction), commit];
        let _: () = msg_send![class!(CATransaction), flush];
    }
}
