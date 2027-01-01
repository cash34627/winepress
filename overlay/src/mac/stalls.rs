//! Notes when the game's picture stood still, and what the Mac was doing meanwhile:
//! compiling shaders, fetching memory back, or reading from the disk.
use super::sys::now;
use super::{lock, setup};
use crate::report::{stalls, Stall};
use objc2::rc::Retained;
use objc2::runtime::{AnyClass, AnyObject, Imp, Sel};
use objc2::{msg_send, sel};
use std::cell::Cell;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering::Relaxed};
use std::sync::{Mutex, OnceLock};

const MOST: usize = 200;
static SEEN: Mutex<(Vec<Stall>, bool)> = Mutex::new((Vec::new(), false));
static LAST: AtomicU64 = AtomicU64::new(0);
static BEGAN: AtomicU64 = AtomicU64::new(0);
/// What was counted half a second ago at most.
static BEFORE: Mutex<Option<Counts>> = Mutex::new(None);
/// Pipelines made so far, and the microseconds that took.
static MADE: AtomicU64 = AtomicU64::new(0);
static TOOK: AtomicU64 = AtomicU64::new(0);

#[derive(Clone, Copy, Default)]
struct Counts { made: u64, took: u64, fetched: u64, read: u64 }

extern "C" { fn mach_host_self() -> u32; fn host_statistics64(host: u32, kind: i32, out: *mut u32, count: *mut u32) -> i32; }
fn count() -> Counts {
    let mut c = Counts { made: MADE.load(Relaxed), took: TOOK.load(Relaxed), ..Default::default() };
    // Pages brought back from the disk, and those unpacked in memory.
    let (mut vm, mut len) = ([0u32; 64], 64u32);
    const VM: i32 = 4;
    static HOST: OnceLock<u32> = OnceLock::new();
    unsafe {
        if host_statistics64(*HOST.get_or_init(|| mach_host_self()), VM, vm.as_mut_ptr(), &mut len) == 0 && len as usize >= std::mem::size_of::<libc::vm_statistics64>() / 4 {
            let v: libc::vm_statistics64 = std::ptr::read_unaligned(vm.as_ptr().cast());
            c.fetched = (v.swapins + v.decompressions) * libc::sysconf(libc::_SC_PAGESIZE).max(4096) as u64;
        }
        let mut use_: libc::rusage_info_v4 = std::mem::zeroed();
        if libc::proc_pid_rusage(libc::getpid(), libc::RUSAGE_INFO_V4, (&mut use_ as *mut libc::rusage_info_v4).cast()) == 0 { c.read = use_.ri_diskio_bytesread; }
    }
    c
}

/// The game begins a frame.
pub fn frame(t: f64) {
    let last = f64::from_bits(LAST.swap(t.to_bits(), Relaxed));
    if last == 0.0 { BEGAN.store(t.to_bits(), Relaxed); return; }
    let gap = t - last;
    if gap < 0.15 { return; }
    let (now, before) = (count(), lock(&BEFORE).unwrap_or_default());
    let mut seen = lock(&SEEN);
    if seen.0.len() >= MOST { return; }
    seen.0.push(Stall {
        at: last - f64::from_bits(BEGAN.load(Relaxed)), took: gap,
        shaders: now.made - before.made, compiling: (now.took - before.took) as f64 / 1e6,
        fetched: now.fetched.saturating_sub(before.fetched) as f64 / 1048576.0, read: now.read.saturating_sub(before.read) as f64 / 1048576.0,
    });
    seen.1 = true;
}

/// Twice a second, away from the game's threads.
pub fn tick() {
    if LAST.load(Relaxed) == 0 { return; }
    // Not while it stands still: what led to that would be lost.
    if now() - f64::from_bits(LAST.load(Relaxed)) < 0.1 { *lock(&BEFORE) = Some(count()); }
    let text = {
        let mut seen = lock(&SEEN);
        if !std::mem::take(&mut seen.1) { return; }
        stalls(&seen.0).join("\n") + "\n"
    };
    let _ = std::fs::write(setup().folder.join("stalls"), text);
}
pub fn all() -> Vec<Stall> { lock(&SEEN).0.clone() }
pub fn lines() -> Vec<String> { stalls(&lock(&SEEN).0) }

type Made = unsafe extern "C-unwind" fn(*mut AnyObject, Sel, *mut AnyObject, *mut *mut AnyObject) -> *mut AnyObject;
type MadeMore = unsafe extern "C-unwind" fn(*mut AnyObject, Sel, *mut AnyObject, usize, *mut *mut AnyObject, *mut *mut AnyObject) -> *mut AnyObject;
static RENDER: OnceLock<Made> = OnceLock::new();
static RENDER_MORE: OnceLock<MadeMore> = OnceLock::new();
static MESH: OnceLock<MadeMore> = OnceLock::new();
static COMPUTE: OnceLock<Made> = OnceLock::new();
static COMPUTE_MORE: OnceLock<MadeMore> = OnceLock::new();
thread_local!(static INSIDE: Cell<bool> = const { Cell::new(false) });

/// One of these methods may call another.
unsafe fn timed(f: impl FnOnce() -> *mut AnyObject) -> *mut AnyObject {
    if INSIDE.with(|i| i.replace(true)) { return f(); }
    let from = now();
    let made = f();
    INSIDE.with(|i| i.set(false));
    MADE.fetch_add(1, Relaxed);
    TOOK.fetch_add(((now() - from) * 1e6) as u64, Relaxed);
    made
}
macro_rules! made { ($name:ident, $kept:ident) => {
    unsafe extern "C-unwind" fn $name(this: *mut AnyObject, sel: Sel, d: *mut AnyObject, e: *mut *mut AnyObject) -> *mut AnyObject { timed(|| $kept.get().expect("set before use")(this, sel, d, e)) }
} }
macro_rules! made_more { ($name:ident, $kept:ident) => {
    unsafe extern "C-unwind" fn $name(this: *mut AnyObject, sel: Sel, d: *mut AnyObject, o: usize, r: *mut *mut AnyObject, e: *mut *mut AnyObject) -> *mut AnyObject { timed(|| $kept.get().expect("set before use")(this, sel, d, o, r, e)) }
} }
made!(render, RENDER);
made!(compute, COMPUTE);
made_more!(render_more, RENDER_MORE);
made_more!(mesh, MESH);
made_more!(compute_more, COMPUTE_MORE);

/// The game has shown that it draws with Metal.
pub unsafe fn watch(layer: *mut AnyObject) {
    static DONE: AtomicBool = AtomicBool::new(false);
    let device: Option<Retained<AnyObject>> = msg_send![layer, device];
    let Some(device) = device else { return };
    if DONE.swap(true, Relaxed) { return; }
    // macOS may use as many processes for this program's shaders as the Mac has cores for.
    // (On other makers' chips that can crash.)
    const APPLE7: isize = 1007;
    let apple: bool = msg_send![&*device, supportsFamily: APPLE7];
    let can: bool = apple && msg_send![&*device, respondsToSelector: sel!(setShouldMaximizeConcurrentCompilation:)];
    if can { let _: () = msg_send![&*device, setShouldMaximizeConcurrentCompilation: true]; super::note("compiles shaders side by side"); }
    let class: &AnyClass = device.class();
    macro_rules! hook { ($name:expr, $kept:expr, $kind:ty, $new:expr) => {
        if let Some(m) = class.instance_method($name) {
            let _ = $kept.set(std::mem::transmute::<Imp, $kind>(m.implementation()));
            m.set_implementation(std::mem::transmute::<$kind, Imp>($new));
        }
    } }
    hook!(sel!(newRenderPipelineStateWithDescriptor:error:), RENDER, Made, render);
    hook!(sel!(newRenderPipelineStateWithDescriptor:options:reflection:error:), RENDER_MORE, MadeMore, render_more);
    hook!(sel!(newRenderPipelineStateWithMeshDescriptor:options:reflection:error:), MESH, MadeMore, mesh);
    hook!(sel!(newComputePipelineStateWithFunction:error:), COMPUTE, Made, compute);
    hook!(sel!(newComputePipelineStateWithDescriptor:options:reflection:error:), COMPUTE_MORE, MadeMore, compute_more);
}
