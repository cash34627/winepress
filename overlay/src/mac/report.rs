//! "Take a report" in the menu: for some seconds it notes every frame, every step of
//! the graphics chip's work and how long it took, and every thread. Then it writes that
//! down, with the Mac, the game's settings and what each part of Winepress is doing.
//! Nothing here runs before the button was pressed.
use super::sys::{now, text_of, Obj, Size};
use super::{boost, lock, note, setup, GAME, HOLD, HZ, LAYER, SCALE};
use crate::report::{causes, costs, findings, format, frames, pace, passes, threads, Facts, Pass};
use super::versus;
use block2::RcBlock;
use objc2::encode::{Encode, Encoding};
use objc2::rc::Retained;
use objc2::runtime::{AnyClass, AnyObject, Imp, Sel};
use objc2::{class, msg_send, sel};
use std::cell::Cell;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering::Relaxed};
use std::sync::{Mutex, OnceLock};

const LASTING: f64 = 10.0;
const SAMPLES: usize = 4096;
static ON: AtomicBool = AtomicBool::new(false);
static FRAME: AtomicU64 = AtomicU64::new(0);
static RECORD: Mutex<Option<Record>> = Mutex::new(None);
/// What to tell the player, and until when.
static SAY: Mutex<Option<(String, f64)>> = Mutex::new(None);

struct Record {
    begun: f64, stopped: f64, last: f64, times: Vec<f64>,
    passes: Vec<(Pass, Option<usize>, bool)>, // where its times are, and whether it draws
    buffers: Vec<(f64, f64)>, commits: usize,
    clock: Option<Obj>, used: usize, rate: Option<(u64, u64)>, device: Obj,
    threads: Vec<(u64, String, f64)>,
    /// Only for comparing engines: no single steps, and nothing to write down.
    compare: bool,
}

pub fn message() -> Option<String> {
    if let Some(r) = lock(&RECORD).as_ref().filter(|r| !r.compare) { return Some(format!("Taking a report: {:.0} s", (LASTING - (now() - r.begun)).max(0.0).ceil())); }
    let mut say = lock(&SAY);
    if say.as_ref().is_some_and(|s| now() > s.1) { *say = None; }
    say.as_ref().map(|s| s.0.clone())
}

pub fn busy() -> bool { ON.load(Relaxed) || lock(&RECORD).is_some() }
/// How many seconds of measuring are left.
pub fn left() -> f64 { lock(&RECORD).as_ref().map_or(0.0, |r| (LASTING - (now() - r.begun)).max(0.0).ceil()) }
pub fn begin() { if !versus::busy() { record(false); } }
pub fn compare() -> bool { record(true) }
fn record(compare: bool) -> bool {
    if busy() { return false; }
    let Some(layer) = lock(&LAYER).clone() else { return false };
    unsafe {
        let device: Option<Retained<AnyObject>> = msg_send![&*layer, device];
        let Some(device) = device.map(Obj) else { return false };
        install(&device);
        let clock = if compare { None } else { clock(&device) };
        *lock(&RECORD) = Some(Record { begun: now(), stopped: 0.0, last: 0.0, times: vec![], passes: vec![], buffers: vec![], commits: 0, rate: clock.as_ref().map(|_| stamps(&device)), clock, used: 0, device, threads: all_threads(), compare });
    }
    ON.store(true, Relaxed);
    true
}

/// The game begins a frame.
pub fn frame() {
    if !ON.load(Relaxed) { return; }
    FRAME.fetch_add(1, Relaxed);
    if let Some(r) = lock(&RECORD).as_mut() {
        let t = now();
        if r.last > 0.0 { r.times.push(t - r.last); }
        r.last = t;
    }
}

/// Twice a second, away from the game's threads.
pub fn tick() {
    let mut record = lock(&RECORD);
    let Some(r) = record.as_mut() else { return };
    if r.stopped == 0.0 {
        if now() - r.begun >= LASTING { ON.store(false, Relaxed); r.stopped = now(); }
        return;
    }
    // The last pictures are still being drawn.
    if now() - r.stopped < 0.7 { return; }
    let Some(r) = record.take() else { return };
    drop(record);
    if r.compare {
        let (mut r, after) = (r, unsafe { all_threads() });
        // From a little later than the recording itself, which is the same for both engines.
        let most = after.iter().map(|(id, _, used)| used - r.threads.iter().find(|b| b.0 == *id).map_or(0.0, |b| b.2)).fold(0.0, f64::max);
        let share = most / (now() - r.begun) * (r.stopped - r.begun);
        return versus::measured(&r.times, crate::report::busy(&mut r.buffers), share);
    }
    let (text, first) = unsafe { write_down(r) };
    let done = keep(&setup().folder, &text);
    // The most important finding right away, without its mark.
    let said = if done.is_ok() { format!("{}. More in Winepress, under Reports.", first.split_at_checked(2).map_or("Report saved", |p| p.1).split(": ").next().unwrap_or("").trim_end_matches('.')) } else { "The report could not be saved".into() };
    note(if done.is_ok() { "report taken" } else { "report failed" });
    *lock(&SAY) = Some((said, now() + 12.0));
}

/// The last dozen stay, each under the second it was taken. The newest has a name of its own as well.
fn keep(folder: &std::path::Path, text: &str) -> std::io::Result<()> {
    const MOST: usize = 12;
    let all = folder.join("reports");
    std::fs::create_dir_all(&all)?;
    let at = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_secs());
    std::fs::write(all.join("new"), text)?;
    std::fs::rename(all.join("new"), all.join(at.to_string()))?;
    let mut old: Vec<u64> = std::fs::read_dir(&all)?.flatten().filter_map(|e| e.file_name().to_str()?.parse().ok()).collect();
    old.sort_unstable();
    for o in &old[..old.len().saturating_sub(MOST)] { let _ = std::fs::remove_file(all.join(o.to_string())); }
    std::fs::write(folder.join("report.new"), text).and_then(|_| std::fs::rename(folder.join("report.new"), folder.join("report.txt")))
}

// ---- the graphics chip's clock

#[repr(C)] #[derive(Clone, Copy)]
struct Range { at: usize, len: usize }
unsafe impl Encode for Range { const ENCODING: Encoding = Encoding::Struct("_NSRange", &[usize::ENCODING, usize::ENCODING]); }

unsafe fn can(o: &AnyObject, s: Sel) -> bool { msg_send![o, respondsToSelector: s] }

unsafe fn clock(device: &AnyObject) -> Option<Obj> {
    if !can(device, sel!(supportsCounterSampling:)) { return None; }
    const AT_STAGES: usize = 0;
    let works: bool = msg_send![device, supportsCounterSampling: AT_STAGES];
    if !works { return None; }
    let sets: Option<Retained<AnyObject>> = msg_send![device, counterSets];
    let sets = sets?;
    let n: usize = msg_send![&*sets, count];
    for i in 0..n {
        let set: Option<Retained<AnyObject>> = msg_send![&*sets, objectAtIndex: i];
        let set = set?;
        let name: Option<Retained<AnyObject>> = msg_send![&*set, name];
        if text_of(&*name?) != "timestamp" { continue; }
        let d: Option<Retained<AnyObject>> = msg_send![AnyClass::get(c"MTLCounterSampleBufferDescriptor")?, new];
        let d = d?;
        let _: () = msg_send![&*d, setCounterSet: &*set];
        const SHARED: usize = 0;
        let _: () = msg_send![&*d, setStorageMode: SHARED];
        let _: () = msg_send![&*d, setSampleCount: SAMPLES];
        let none: *mut *mut AnyObject = std::ptr::null_mut();
        let b: Option<Retained<AnyObject>> = msg_send![device, newCounterSampleBufferWithDescriptor: &*d, error: none];
        return b.map(Obj);
    }
    None
}
/// The processor's and the graphics chip's clock at the same moment.
unsafe fn stamps(device: &AnyObject) -> (u64, u64) {
    let (mut cpu, mut gpu) = (0u64, 0u64);
    let _: () = msg_send![device, sampleTimestamps: &mut cpu as *mut u64, gpuTimestamp: &mut gpu as *mut u64];
    (cpu, gpu)
}

// ---- every step that the game's engine gives the graphics chip

type With = unsafe extern "C-unwind" fn(*mut AnyObject, Sel, *mut AnyObject) -> *mut AnyObject;
type Kind = unsafe extern "C-unwind" fn(*mut AnyObject, Sel, usize) -> *mut AnyObject;
type Bare = unsafe extern "C-unwind" fn(*mut AnyObject, Sel) -> *mut AnyObject;
type Commit = unsafe extern "C-unwind" fn(*mut AnyObject, Sel);
static RENDER: OnceLock<With> = OnceLock::new();
static COMPUTE: OnceLock<With> = OnceLock::new();
static COMPUTE_KIND: OnceLock<Kind> = OnceLock::new();
static COMPUTE_BARE: OnceLock<Bare> = OnceLock::new();
static BLIT: OnceLock<With> = OnceLock::new();
static BLIT_BARE: OnceLock<Bare> = OnceLock::new();
static COMMIT: OnceLock<Commit> = OnceLock::new();
thread_local!(static INSIDE: Cell<bool> = const { Cell::new(false) });

unsafe fn install(device: &AnyObject) {
    static DONE: AtomicBool = AtomicBool::new(false);
    if DONE.swap(true, Relaxed) { return; }
    let queue: Option<Retained<AnyObject>> = msg_send![device, newCommandQueue];
    let buffer: Option<Retained<AnyObject>> = queue.as_ref().and_then(|q| msg_send![&**q, commandBuffer]);
    let Some(buffer) = buffer else { return };
    let class: &AnyClass = buffer.class();
    macro_rules! hook { ($name:expr, $kept:expr, $kind:ty, $new:expr) => {
        if let Some(m) = class.instance_method($name) {
            let _ = $kept.set(std::mem::transmute::<Imp, $kind>(m.implementation()));
            m.set_implementation(std::mem::transmute::<$kind, Imp>($new));
        }
    } }
    hook!(sel!(renderCommandEncoderWithDescriptor:), RENDER, With, render);
    hook!(sel!(computeCommandEncoderWithDescriptor:), COMPUTE, With, compute);
    hook!(sel!(computeCommandEncoderWithDispatchType:), COMPUTE_KIND, Kind, compute_kind);
    hook!(sel!(computeCommandEncoder), COMPUTE_BARE, Bare, compute_bare);
    hook!(sel!(blitCommandEncoderWithDescriptor:), BLIT, With, blit);
    hook!(sel!(blitCommandEncoder), BLIT_BARE, Bare, blit_bare);
    hook!(sel!(commit), COMMIT, Commit, commit);
}

/// Runs `f` unless this is one of these methods calling another.
fn watching(f: impl FnOnce()) { if ON.load(Relaxed) && !INSIDE.with(|i| i.get()) { super::guarded(f); } }
unsafe fn within<T>(f: impl FnOnce() -> T) -> T {
    let was = INSIDE.with(|i| i.replace(true));
    let r = f();
    INSIDE.with(|i| i.set(was));
    r
}

/// Room for a step's times: four moments for drawing, two for the rest.
fn room(r: &mut Record, draws: bool) -> Option<usize> {
    let n = if draws { 4 } else { 2 };
    r.clock.as_ref()?;
    if r.used + n > SAMPLES { return None; }
    r.used += n;
    Some(r.used - n)
}
/// Asks for a step's times, unless the engine wants them itself.
unsafe fn attach(d: &AnyObject, draws: bool, clock: &Obj, at: usize) -> Option<Retained<AnyObject>> {
    if !can(d, sel!(sampleBufferAttachments)) { return None; }
    let list: Option<Retained<AnyObject>> = msg_send![d, sampleBufferAttachments];
    let one: Option<Retained<AnyObject>> = msg_send![&*list?, objectAtIndexedSubscript: 0usize];
    let one = one?;
    let taken: Option<Retained<AnyObject>> = msg_send![&*one, sampleBuffer];
    if taken.is_some() { return None; }
    let _: () = msg_send![&*one, setSampleBuffer: &**clock];
    if draws {
        let _: () = msg_send![&*one, setStartOfVertexSampleIndex: at];
        let _: () = msg_send![&*one, setEndOfVertexSampleIndex: at + 1];
        let _: () = msg_send![&*one, setStartOfFragmentSampleIndex: at + 2];
        let _: () = msg_send![&*one, setEndOfFragmentSampleIndex: at + 3];
    } else {
        let _: () = msg_send![&*one, setStartOfEncoderSampleIndex: at];
        let _: () = msg_send![&*one, setEndOfEncoderSampleIndex: at + 1];
    }
    Some(one)
}
unsafe fn noted(d: *mut AnyObject, draws: bool, what: impl FnOnce(&AnyObject) -> String) -> Option<Retained<AnyObject>> {
    let mut held = None;
    watching(|| {
        let Some(d) = d.as_ref() else { return };
        let what = what(d);
        let mut record = lock(&RECORD);
        let Some(r) = record.as_mut() else { return };
        if r.compare || r.passes.len() > 60_000 { return; }
        let at = room(r, draws).filter(|at| { held = r.clock.clone().and_then(|c| attach(d, draws, &c, *at)); held.is_some() });
        r.passes.push((Pass { what, frame: FRAME.load(Relaxed), took: None }, at, draws));
    });
    held
}
/// The descriptor belongs to the engine, which may use it again.
unsafe fn give_back(held: Option<Retained<AnyObject>>) {
    if let Some(one) = held { let none: *mut AnyObject = std::ptr::null_mut(); let _: () = msg_send![&*one, setSampleBuffer: none]; }
}

unsafe fn describe(d: &AnyObject) -> String {
    let (mut formats, mut loads, mut stores, mut size) = (vec![], String::new(), String::new(), None);
    let mut look = |a: &AnyObject| {
        let t: Option<Retained<AnyObject>> = msg_send![a, texture];
        let Some(t) = t else { return };
        let (w, h, f, n): (usize, usize, usize, usize) = (msg_send![&*t, width], msg_send![&*t, height], msg_send![&*t, pixelFormat], msg_send![&*t, sampleCount]);
        let level: usize = msg_send![a, level];
        size.get_or_insert(((w >> level).max(1), (h >> level).max(1), n));
        let (load, store): (usize, usize) = (msg_send![a, loadAction], msg_send![a, storeAction]);
        formats.push(format(f));
        loads.push(match load { 1 => 'L', 2 => 'C', _ => '-' });
        stores.push(match store { 0 => '-', 1 => 'S', 2 => 'R', _ => '+' });
    };
    let colors: Option<Retained<AnyObject>> = msg_send![d, colorAttachments];
    if let Some(c) = colors { for i in 0..8usize { let a: Option<Retained<AnyObject>> = msg_send![&*c, objectAtIndexedSubscript: i]; if let Some(a) = a { look(&a); } } }
    let depth: Option<Retained<AnyObject>> = msg_send![d, depthAttachment];
    if let Some(a) = depth { look(&a); }
    let Some((w, h, n)) = size else { return "drawing into nothing".into() };
    format!("{w}×{h}{} {}  load {loads}  store {stores}", if n > 1 { format!(" ×{n}") } else { String::new() }, formats.join(", "))
}

unsafe extern "C-unwind" fn render(this: *mut AnyObject, sel: Sel, d: *mut AnyObject) -> *mut AnyObject {
    let held = noted(d, true, |d| describe(d));
    let e = within(|| RENDER.get().expect("set before use")(this, sel, d));
    give_back(held);
    e
}
unsafe extern "C-unwind" fn compute(this: *mut AnyObject, sel: Sel, d: *mut AnyObject) -> *mut AnyObject {
    let held = noted(d, false, |_| "computing".into());
    let e = within(|| COMPUTE.get().expect("set before use")(this, sel, d));
    give_back(held);
    e
}
/// Steps that were asked for without a descriptor get one, so that they can be timed.
unsafe fn described(this: *mut AnyObject, name: &std::ffi::CStr, sel: Sel, original: Option<&With>, what: &str, kind: Option<usize>) -> Option<*mut AnyObject> {
    if !ON.load(Relaxed) || INSIDE.with(|i| i.get()) { return None; }
    let original = original?;
    let d: Option<Retained<AnyObject>> = msg_send![AnyClass::get(name)?, new];
    let d = d?;
    if let Some(k) = kind { let _: () = msg_send![&*d, setDispatchType: k]; }
    let held = noted(Retained::as_ptr(&d) as *mut AnyObject, false, |_| what.into());
    let e = within(|| original(this, sel, Retained::as_ptr(&d) as *mut AnyObject));
    give_back(held);
    Some(e)
}
unsafe extern "C-unwind" fn compute_kind(this: *mut AnyObject, sel: Sel, kind: usize) -> *mut AnyObject {
    described(this, c"MTLComputePassDescriptor", sel!(computeCommandEncoderWithDescriptor:), COMPUTE.get(), "computing", Some(kind))
        .unwrap_or_else(|| within(|| COMPUTE_KIND.get().expect("set before use")(this, sel, kind)))
}
unsafe extern "C-unwind" fn compute_bare(this: *mut AnyObject, sel: Sel) -> *mut AnyObject {
    described(this, c"MTLComputePassDescriptor", sel!(computeCommandEncoderWithDescriptor:), COMPUTE.get(), "computing", None)
        .unwrap_or_else(|| within(|| COMPUTE_BARE.get().expect("set before use")(this, sel)))
}
unsafe extern "C-unwind" fn blit(this: *mut AnyObject, sel: Sel, d: *mut AnyObject) -> *mut AnyObject {
    let held = noted(d, false, |_| "copying".into());
    let e = within(|| BLIT.get().expect("set before use")(this, sel, d));
    give_back(held);
    e
}
unsafe extern "C-unwind" fn blit_bare(this: *mut AnyObject, sel: Sel) -> *mut AnyObject {
    described(this, c"MTLBlitPassDescriptor", sel!(blitCommandEncoderWithDescriptor:), BLIT.get(), "copying", None)
        .unwrap_or_else(|| within(|| BLIT_BARE.get().expect("set before use")(this, sel)))
}
unsafe extern "C-unwind" fn commit(this: *mut AnyObject, sel: Sel) {
    watching(|| {
        if let Some(r) = lock(&RECORD).as_mut() { r.commits += 1; }
        let done = RcBlock::new(|b: *mut AnyObject| super::guarded(|| {
            let Some(b) = b.as_ref() else { return };
            let (from, to): (f64, f64) = (msg_send![b, GPUStartTime], msg_send![b, GPUEndTime]);
            if let Some(r) = lock(&RECORD).as_mut() { if to > from && from > 0.0 { r.buffers.push((from, to)); } }
        }));
        let _: () = msg_send![this, addCompletedHandler: &*done];
    });
    COMMIT.get().expect("set before use")(this, sel);
}

// ---- the program and the Mac

extern "C" {
    fn mach_thread_self() -> u32;
    static mach_task_self_: u32;
    fn task_threads(task: u32, list: *mut *mut u32, count: *mut u32) -> i32;
    fn thread_info(thread: u32, kind: i32, out: *mut i32, count: *mut u32) -> i32;
    fn mach_port_deallocate(task: u32, name: u32) -> i32;
    fn vm_deallocate(task: u32, at: usize, size: usize) -> i32;
    fn pthread_from_mach_thread_np(thread: u32) -> usize;
}
/// Each thread's number, name, and the processor time it used so far.
unsafe fn all_threads() -> Vec<(u64, String, f64)> {
    let (mut list, mut n) = (std::ptr::null_mut::<u32>(), 0u32);
    if task_threads(mach_task_self_, &mut list, &mut n) != 0 || list.is_null() { return vec![]; }
    let mut out = vec![];
    for i in 0..n as usize {
        let t = *list.add(i);
        // user s, user µs, system s, system µs, and six more
        let (mut basic, mut len) = ([0i32; 10], 10u32);
        // 64-bit number, handle, queue
        let (mut id, mut id_len) = ([0i32; 6], 6u32);
        const BASIC: i32 = 3; const IDENTIFIER: i32 = 4;
        if thread_info(t, BASIC, basic.as_mut_ptr(), &mut len) == 0 && thread_info(t, IDENTIFIER, id.as_mut_ptr(), &mut id_len) == 0 {
            let number = id[0] as u32 as u64 | (id[1] as u32 as u64) << 32;
            let mut name = [0 as std::ffi::c_char; 64];
            let p = pthread_from_mach_thread_np(t);
            if p != 0 { libc::pthread_getname_np(p as libc::pthread_t, name.as_mut_ptr(), name.len()); }
            let name = std::ffi::CStr::from_ptr(name.as_ptr()).to_string_lossy().into_owned();
            out.push((number, name, basic[0] as f64 + basic[2] as f64 + (basic[1] as f64 + basic[3] as f64) / 1e6));
        }
        mach_port_deallocate(mach_task_self_, t);
    }
    vm_deallocate(mach_task_self_, list as usize, n as usize * 4);
    let _ = mach_thread_self;
    out
}
fn system(name: &str) -> String {
    let Ok(c) = std::ffi::CString::new(name) else { return "?".into() };
    let (mut data, mut len) = ([0u8; 128], 128usize);
    if unsafe { libc::sysctlbyname(c.as_ptr(), data.as_mut_ptr().cast(), &mut len, std::ptr::null_mut(), 0) } != 0 || len > data.len() { return "?".into(); }
    match len {
        4 if !name.contains("string") => u32::from_ne_bytes(data[..4].try_into().unwrap_or_default()).to_string(),
        8 if !name.contains("string") => u64::from_ne_bytes(data[..8].try_into().unwrap_or_default()).to_string(),
        _ => String::from_utf8_lossy(&data[..len]).trim_end_matches('\0').to_string(),
    }
}

/// The report, and the first line of what it found.
unsafe fn write_down(mut r: Record) -> (String, String) {
    let mut facts = Facts { pace: pace(&r.times), own_engine: setup().mode == "dxmt", ..Default::default() };
    let seconds = r.stopped - r.begun;
    let gb = |b: f64| b / 1073741824.0;
    // The moments that the chip noted, in seconds.
    if let (Some(clock), Some((cpu, gpu)), true) = (&r.clock, r.rate, r.used > 0) {
        let (cpu2, gpu2) = stamps(&r.device);
        let tick = if gpu2 > gpu && cpu2 > cpu { (cpu2 - cpu) as f64 / (gpu2 - gpu) as f64 / 1e9 } else { 1e-9 };
        let data: Option<Retained<AnyObject>> = msg_send![&**clock, resolveCounterRange: Range { at: 0, len: r.used }];
        if let Some(data) = data {
            let (at, len): (*const std::ffi::c_void, usize) = (msg_send![&*data, bytes], msg_send![&*data, length]);
            if !at.is_null() {
                let all: Vec<u64> = (0..len / 8).map(|i| at.cast::<u64>().add(i).read_unaligned()).collect();
                let span = |i: usize| match (all.get(i), all.get(i + 1)) {
                    (Some(&a), Some(&b)) if a != 0 && b != u64::MAX && b >= a && (b - a) as f64 * tick < 1.0 => Some((b - a) as f64 * tick),
                    _ => None,
                };
                for (p, place, draws) in &mut r.passes {
                    let Some(i) = *place else { continue };
                    p.took = if *draws { let (v, f) = (span(i), span(i + 2)); (v.is_some() || f.is_some()).then(|| (v.unwrap_or(0.0), f.unwrap_or(0.0))) } else { span(i).map(|t| (t, 0.0)) };
                }
            }
        }
    }
    let s = setup();
    let read = |k: &str| std::fs::read_to_string(s.folder.join(k)).map(|t| t.trim().to_string()).unwrap_or_default();
    let head = format!("In-game report of Winepress {}", env!("CARGO_PKG_VERSION"));
    let mut out = vec![];
    let mut say = |t: String| out.push(t);

    say("\n-- Speed".into());
    say(frames(&r.times));
    let busy = crate::report::busy(&mut r.buffers);
    let n = r.times.len().max(1) as f64;
    say(format!("Graphics chip: busy {:.0} % of the time, {:.2} ms a frame, in {:.1} packages", busy / seconds * 100.0, busy / n * 1e3, r.commits as f64 / n));
    (facts.chip, facts.chip_ms) = (busy / seconds * 100.0, busy / n * 1e3);
    facts.swap = read("load").split_whitespace().nth(2).and_then(|v| v.parse().ok()).unwrap_or(0.0);
    (facts.hz, facts.limit) = (HZ.load(Relaxed) as f64, read("limit").parse().unwrap_or(0.0));
    say(format!("Load that Winepress measured (chip %, busiest thread %, swap GB): {}", read("load")));
    if let Some(w) = super::waited() { (facts.wait, facts.in_step) = (w.wait * 1e3, w.in_step); say(format!("The game waits {:.2} ms a frame for the screen, in step {:.0} %", w.wait * 1e3, w.in_step)); }
    say(format!("Quick response: {} in the works", lock(&HOLD.0).as_ref().map_or("the engine's own".into(), |h| match h.settled() { 0 => "undecided, 3".into(), n => n.to_string() })));

    say("\n-- Standstills since the game started".into());
    facts.causes = causes(&super::stalls::all());
    super::stalls::lines().into_iter().for_each(&mut say);

    say("\n-- Picture".into());
    say(format!("Way to the screen: {}", super::way()));
    let upscaler = boost::upscaler();
    say(upscaler.text() + &boost::look_text());
    if let Some(t) = super::large::text() { say(format!("Detail from several frames: {t}")); }
    if super::SHARP.load(Relaxed) { facts.upscaler = Some((upscaler.working() == Some(true), upscaler.text())); }
    let (made, late) = boost::counts();
    facts.boost = super::boost_on().then_some((made, late));
    say(format!("Frame Boost: {}, {made} pictures made, {late} came late. {}", if super::boost_on() { "on" } else { "off" }, boost::note_text()));
    say(format!("One picture of Winepress's own costs {:.2} ms", boost::pure_cost() * 1e3));
    if let Some(layer) = lock(&LAYER).clone() {
        let (size, f, count, sync, scale): (Size, usize, usize, bool, f64) = (msg_send![&*layer, drawableSize], msg_send![&*layer, pixelFormat], msg_send![&*layer, maximumDrawableCount], msg_send![&*layer, displaySyncEnabled], msg_send![&*layer, contentsScale]);
        facts.drawn = (size.w as u64, size.h as u64);
        facts.smaller = smaller(facts.drawn, &s.sizes);
        say(format!("The game's layer: {:.0}×{:.0} {}, {count} pictures, waits for the screen: {sync}, scale {scale}", size.w, size.h, format(f)));
    }
    let (light, best) = super::headroom();
    say(format!("Screen: {} Hz, {} pixels per point, HDR up to {light:.1} times plain white now and {best:.1} at best", HZ.load(Relaxed), f64::from_bits(SCALE.load(Relaxed))));
    let hdr = boost::hdr_text();
    say(format!("HDR: {} ({})", ["no", "the game's own", "made by Winepress"][boost::hdr().min(2) as usize], if hdr.is_empty() { "switched off or left to the game" } else { &hdr }));

    say("\n-- Engine".into());
    say(format!("{}; this start: {}; sizes: {}", s.mode, s.setup, s.sizes));
    for l in read("versus").lines() { say(format!("Compared (ms a picture, chip, thread, slowest, doubt): {l}")); }
    let steps: Vec<Pass> = r.passes.into_iter().map(|p| p.0).collect();
    facts.costs = costs(&steps);
    if r.clock.is_none() { say("This Mac does not tell how long each step takes.".into()); }
    passes(&steps).into_iter().for_each(&mut say);

    say("\n-- Processor".into());
    let busiest = threads(&r.threads, &all_threads(), seconds + 0.7);
    facts.thread = busiest.get(1).and_then(|l| l.split_whitespace().next()?.parse().ok()).unwrap_or(0.0);
    busiest.into_iter().for_each(&mut say);

    say("\n-- Mac".into());
    say(format!("{}, macOS {} ({})", system("hw.model"), system("kern.osproductversion"), system("kern.osversion")));
    let name: Option<Retained<AnyObject>> = msg_send![&*r.device, name];
    let family = |f: isize| -> bool { msg_send![&*r.device, supportsFamily: f] };
    let newest = (1001..=1012).rev().find(|f| family(*f)).map_or("none".into(), |f| format!("Apple{}", f - 1000));
    say(format!("{}, family {newest}, Metal 3 {}, Metal 4 {}", name.map_or("?".into(), |n| text_of(&n)), family(5001), family(5002)));
    say(format!("Cores: {} ({} fast, {} saving), memory {:.0} GB, Rosetta {}", system("hw.ncpu"), system("hw.perflevel0.physicalcpu"), system("hw.perflevel1.physicalcpu"), gb(system("hw.memsize").parse().unwrap_or(0.0)), system("sysctl.proc_translated")));
    let (used, room): (usize, u64) = (msg_send![&*r.device, currentAllocatedSize], msg_send![&*r.device, recommendedMaxWorkingSetSize]);
    say(format!("Graphics memory: {:.2} GB in use, {:.1} GB recommended at most", gb(used as f64), gb(room as f64)));
    let info: Option<Retained<AnyObject>> = msg_send![class!(NSProcessInfo), processInfo];
    if let Some(i) = info {
        let (heat, low): (isize, bool) = (msg_send![&*i, thermalState], msg_send![&*i, isLowPowerModeEnabled]);
        (facts.heat, facts.low_power) = (heat.max(0) as usize, low);
        say(format!("Heat: {}, Low Power Mode: {}", ["normal", "warm", "hot, slowed down", "critical, slowed down a lot"].get(heat as usize).unwrap_or(&"?"), if low { "on" } else { "off" }));
    }

    say("\n-- Settings".into());
    const KEYS: [&str; 33] = ["api", "arch", "mode", "auto", "way", "engine", "plan.level", "pilot", "speed", "pixels", "boost", "sharp", "hdr", "quick", "smooth", "lean", "cores", "compact", "overlap", "collect", "eleven", "sync", "limit", "fps", "button", "hud", "dxr", "metalfx", "cause", "load.mean", "waits", "drawn", "args"];
    say(KEYS.iter().filter_map(|k| { let v = read(k); (!v.is_empty()).then(|| format!("{k}={v}")) }).collect::<Vec<_>>().join("  "));
    if let Some((typical, low, seconds)) = lock(&GAME).as_ref().and_then(crate::pace::Meter::summary) { say(format!("This session so far: typically {typical:.0} FPS, slower moments {low:.0}, over {seconds} seconds")); }
    if let Ok(dir) = std::fs::read_dir(s.folder.join("results")) {
        let mut all: Vec<_> = dir.flatten().filter_map(|e| Some((e.file_name().into_string().ok()?, std::fs::read_to_string(e.path()).ok()?))).filter(|(n, _)| !n.starts_with('.')).collect();
        all.sort();
        for (n, v) in all { say(format!("{n}: {}", v.trim())); }
    }
    say("\n-- Notes".into());
    say(read("overlay.log"));
    let found = findings(&facts);
    let p = facts.pace.unwrap_or_default();
    // One line that the app reads, to show reports side by side.
    let numbers = format!("numbers: fps={:.1} slow={:.1} chip={:.0} chip_ms={:.1} thread={:.0} size={}x{} engine={} boost={} upscaler={} swap={:.1}", p.fps, if p.slow > 0.0 { 1e3 / p.slow } else { 0.0 },
        facts.chip, facts.chip_ms, facts.thread, facts.drawn.0, facts.drawn.1, s.mode, if super::boost_on() { "on" } else { "off" }, if super::SHARP.load(Relaxed) { "on" } else { "off" }, facts.swap);
    let first = found.first().cloned().unwrap_or_default();
    (format!("{head}\n{numbers}\n\n-- In short\n{}\n{}\n", found.join("\n"), out.join("\n")), first)
}
/// The next smaller picture among the sizes that suit this screen.
fn smaller(drawn: (u64, u64), sizes: &str) -> Option<(u64, u64)> {
    sizes.split_whitespace().filter_map(|s| { let (w, h) = s.split_once('=')?.1.split_once('x')?; Some((w.parse().ok()?, h.parse().ok()?)) })
        .filter(|s: &(u64, u64)| s.0 * s.1 < drawn.0 * drawn.1 * 95 / 100).max_by_key(|s| s.0 * s.1)
}
