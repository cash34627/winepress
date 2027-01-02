//! The Winepress engine's own large picture, with detail that it collected from several of the game's frames.
//! Engine and overlay are in the same program: the engine leaves a file "large-NUMBER" in the game's folder that
//! says where in memory it tells about its pictures.
use super::{boost, setup};
use crate::large::{address, MAGIC};
use objc2::runtime::AnyObject;
use std::sync::atomic::{AtomicU32, AtomicUsize, Ordering::Relaxed};

extern "C" {
    static mach_task_self_: u32;
    fn mach_vm_read_overwrite(task: u32, at: u64, size: u64, into: u64, got: *mut u64) -> i32;
}
/// What the engine keeps there. `off` is ours: 1 while nobody wants large pictures.
#[repr(C)] #[derive(Clone, Copy, Default)]
struct Note { magic: u64, texture: u64, off: u64 }
const TEXT: usize = 1000;

static AT: AtomicUsize = AtomicUsize::new(0);
static USED: AtomicU32 = AtomicU32::new(0);

/// Asks macOS, so that an address that means nothing here does no harm.
fn read(at: usize) -> Option<Note> {
    let (mut n, mut got) = (Note::default(), 0u64);
    let size = std::mem::size_of::<Note>() as u64;
    let failed = unsafe { mach_vm_read_overwrite(mach_task_self_, at as u64, size, &mut n as *mut Note as u64, &mut got) };
    (failed == 0 && got == size && n.magic == MAGIC).then_some(n)
}

/// Twice a second: looks for the engine's note, and says whether large pictures are wanted.
pub fn tick() {
    let mut at = AT.load(Relaxed);
    if at == 0 {
        let Ok(files) = std::fs::read_dir(&setup().folder) else { return };
        at = files.flatten().filter(|f| f.file_name().to_string_lossy().starts_with("large-"))
            .filter_map(|f| address(&std::fs::read_to_string(f.path()).ok()?)).find(|a| read(*a).is_some()).unwrap_or(0);
        if at == 0 { return; }
        AT.store(at, Relaxed);
    }
    let off = !boost::enlarges() as u64;
    if read(at).is_some_and(|n| n.off != off) { unsafe { std::ptr::write_volatile(&raw mut (*(at as *mut Note)).off, off) }; }
}

/// The large one of the picture that is being handed over right now, on this thread. None for most games.
pub unsafe fn picture() -> Option<*mut AnyObject> {
    let at = AT.load(Relaxed);
    if at == 0 { return None; }
    let t = read(at)?.texture as *mut AnyObject;
    let used = USED.load(Relaxed);
    if t.is_null() { USED.store(used.saturating_sub(1), Relaxed); return None; }
    USED.store(60, Relaxed);
    Some(t)
}
/// What the engine found in the game's frames, in its own words.
pub fn text() -> Option<String> {
    let at = Some(AT.load(Relaxed)).filter(|a| *a != 0 && read(*a).is_some())? + std::mem::size_of::<Note>();
    let (mut t, mut got) = ([0u8; TEXT], 0u64);
    let failed = unsafe { mach_vm_read_overwrite(mach_task_self_, at as u64, TEXT as u64, t.as_mut_ptr() as u64, &mut got) };
    let end = t.iter().position(|b| *b == 0)?;
    (failed == 0 && end > 0).then(|| String::from_utf8_lossy(&t[..end]).into_owned())
}
/// Whether the pictures of the last second had one.
pub fn used() -> bool { USED.load(Relaxed) > 0 && boost::enlarges() }
