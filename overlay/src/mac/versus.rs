//! "Compare engines" in the menu: some seconds of the same place with each engine, one
//! restart in between, and the better one stays. See crate::versus for who wins.
use super::sys::now;
use super::{lock, note, report, setup};
use crate::versus::{judge, name, next, read, Run};
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::Mutex;

/// While this is on, nothing holds the game's pictures back, and none are made between them.
pub static RUNNING: AtomicBool = AtomicBool::new(false);
pub fn running() -> bool { RUNNING.load(Relaxed) }

enum Phase {
    Idle,
    /// Started with the other engine: the player goes back to the same place.
    Waiting,
    /// The menu is gone; the game gets a moment to calm down until then.
    Settling(f64),
    Measuring,
    /// The game restarts then.
    Leaving(f64),
}
static PHASE: Mutex<Phase> = Mutex::new(Phase::Idle);
/// What to tell the player, and until when.
static SAY: Mutex<Option<(String, f64)>> = Mutex::new(None);
fn say(text: String, seconds: f64) { *lock(&SAY) = Some((text, now() + seconds)); }

pub fn start() { if setup().trial { *lock(&PHASE) = Phase::Waiting; } }
pub fn waiting() -> bool { matches!(*lock(&PHASE), Phase::Waiting) }
pub fn busy() -> bool { !matches!(*lock(&PHASE), Phase::Idle | Phase::Waiting) }

pub fn begin() {
    if busy() || report::busy() { return; }
    if !waiting() { let _ = std::fs::remove_file(setup().folder.join("versus")); }
    let _ = std::fs::remove_file(setup().folder.join("versus.result"));
    RUNNING.store(true, Relaxed);
    *lock(&PHASE) = Phase::Settling(now() + 2.0);
}
pub fn stop() {
    *lock(&PHASE) = Phase::Idle;
    RUNNING.store(false, Relaxed);
    let _ = std::fs::remove_file(setup().folder.join("versus"));
    say("The comparison was stopped".into(), 4.0);
}

pub fn message() -> Option<String> {
    let own = name(&setup().mode);
    match *lock(&PHASE) {
        Phase::Waiting => return Some(format!("{own} now. Go back to the same place, then Option-Esc › Measure here")),
        Phase::Settling(_) => return Some(format!("Measuring {own}. Stand still")),
        Phase::Measuring => return Some(format!("Measuring {own}: {:.0} s. Stand still", report::left())),
        _ => {}
    }
    let mut say = lock(&SAY);
    if say.as_ref().is_some_and(|s| now() > s.1) { *say = None; }
    say.as_ref().map(|s| s.0.clone())
}

/// What the recorder saw: seconds from picture to picture, and seconds of work in all.
pub fn measured(times: &[f64], chip: f64, thread: f64) {
    RUNNING.store(false, Relaxed);
    let (folder, mode) = (&setup().folder, setup().mode.as_str());
    *lock(&PHASE) = if setup().trial { Phase::Waiting } else { Phase::Idle };
    let Some(run) = Run::new(mode, times, chip, thread) else { return say("Too few pictures to tell. Try another place".into(), 8.0) };
    let file = folder.join("versus");
    let text = std::fs::read_to_string(&file).unwrap_or_default() + &run.line() + "\n";
    if std::fs::write(&file, &text).is_err() { return say("The comparison could not be saved".into(), 8.0); }
    note(&format!("compared: {}", run.line()));
    let runs = read(&text);
    let fps = 1e3 / run.frame;
    if let Some(other) = next(&setup().versus, &runs) {
        if std::fs::write(folder.join("versus.next"), other).is_err() { return; }
        say(format!("{}: {fps:.0} FPS. Restarting with {}…", name(mode), name(other)), 30.0);
        *lock(&PHASE) = Phase::Leaving(now() + 3.0);
    } else if let Some(v) = judge(&runs) {
        *lock(&PHASE) = Phase::Idle;
        let _ = std::fs::write(folder.join("versus.result"), format!("{} {:.0} {}\n", v.winner, v.by, v.text));
        let after = if v.winner == mode { "It stays on." } else { "It is used from the next start." };
        say(if v.by > 0.0 { format!("{} {after}", v.text) } else { v.text }, 20.0);
    }
}

/// Twice a second.
pub fn tick() {
    let mut phase = lock(&PHASE);
    match *phase {
        Phase::Settling(at) if now() >= at => {
            *phase = Phase::Measuring;
            drop(phase);
            if !report::compare() { RUNNING.store(false, Relaxed); *lock(&PHASE) = if setup().trial { Phase::Waiting } else { Phase::Idle }; }
        }
        Phase::Leaving(at) if now() >= at => { *phase = Phase::Idle; let _ = std::fs::write(setup().folder.join("request"), "restart"); }
        _ => {}
    }
}
