//! Timing: how fast the game runs, when to hold it back, and which picture to
//! show at each refresh of the screen. All times are in seconds.

/// Frame rate over the last moments, plus a record of the whole session.
#[derive(Default)]
pub struct Meter {
    recent: std::collections::VecDeque<f64>,
    second: Option<(f64, u32)>,
    seconds: Vec<f32>,
}

impl Meter {
    /// The frame rate of each second so far.
    pub fn rates(&self) -> &[f32] { &self.seconds }
    pub fn tick(&mut self, now: f64) {
        while self.recent.front().is_some_and(|t| now - t > 1.0) {
            self.recent.pop_front();
        }
        self.recent.push_back(now);
        match &mut self.second {
            Some((start, count)) if now - *start < 1.0 => *count += 1,
            Some((start, count)) => {
                // Loading screens and pauses leave gaps; those are not the game's speed.
                if now - *start < 1.5 {
                    self.seconds.push((*count as f64 / (now - *start)) as f32);
                }
                self.second = Some((now, 1));
            }
            None => self.second = Some((now, 1)),
        }
    }

    pub fn fps(&self, now: f64) -> f64 {
        let alive = self.recent.iter().filter(|t| now - **t <= 1.0);
        let (mut n, mut first) = (0u32, now);
        for t in alive {
            if n == 0 { first = *t; }
            n += 1;
        }
        match self.recent.back() {
            Some(last) if n > 1 && last > &first => (n - 1) as f64 / (last - first),
            _ => n as f64,
        }
    }

    /// Starts the record over, for instance because a setting changed.
    pub fn restart(&mut self) {
        self.seconds.clear();
        self.second = None;
    }

    /// The typical frame rate, that of the slower moments, and the seconds
    /// measured. The first ones are left out: games compile and load then.
    pub fn summary(&self) -> Option<(f32, f32, usize)> {
        const WARM_UP: usize = 30;
        if self.seconds.len() < WARM_UP + 30 {
            return None;
        }
        let mut s = self.seconds[WARM_UP..].to_vec();
        s.sort_by(f32::total_cmp);
        Some((s[s.len() / 2], s[s.len() / 20], s.len()))
    }
}

/// What the game's pictures wait for. Every picture leaves how long it took in all
/// and how long the game stood still to get something to draw on.
#[derive(Default)]
pub struct Waits { last: f64, recent: std::collections::VecDeque<(f64, f64)> }

/// The frame time and the wait in it, in seconds, and how many frames of a hundred
/// lasted a whole number of screen refreshes.
#[derive(Clone, Copy, Default, Debug, PartialEq)]
pub struct Waited { pub frame: f64, pub wait: f64, pub in_step: f64 }

impl Waits {
    /// The game asked at `asked` and got its drawable at `got`.
    pub fn tick(&mut self, asked: f64, got: f64) {
        let took = got - self.last;
        if self.last > 0.0 && took < 0.25 {
            self.recent.push_back((took, (got - asked).max(0.0)));
            if self.recent.len() > 240 { self.recent.pop_front(); }
        }
        self.last = got;
    }
    pub fn summary(&self, refresh: f64) -> Option<Waited> {
        let n = self.recent.len();
        if n < 20 { return None; }
        let sum = self.recent.iter().fold((0.0, 0.0), |s, r| (s.0 + r.0, s.1 + r.1));
        let near = |t: f64| { let k = (t / refresh).round(); k >= 1.0 && (t - k * refresh).abs() < refresh * 0.08 };
        let step = self.recent.iter().filter(|r| near(r.0)).count();
        Some(Waited { frame: sum.0 / n as f64, wait: sum.1 / n as f64, in_step: step as f64 * 100.0 / n as f64 })
    }
}

/// Holds the game to a number of frames per second.
#[derive(Default)]
pub struct Limiter {
    pub next: f64,
}

impl Limiter {
    /// When the next frame may start.
    pub fn wait_until(&mut self, now: f64, fps: f64) -> f64 {
        if fps <= 0.0 {
            return now;
        }
        let step = 1.0 / fps;
        // A late frame must not be followed by a burst that makes up for it.
        self.next = if self.next + step < now || self.next > now + 2.0 * step { now } else { self.next };
        let at = self.next.max(now);
        self.next = at + step;
        at
    }
}

/// Lets the game begin its next frame only once the graphics chip is nearly through with
/// the earlier ones. Frames that wait in line for it make the game feel late: at 40 FPS
/// each of them is 25 ms between the hand and the screen.
///
/// Whether fewer cost frames depends on the game and on the chip, which can work on
/// parts of several frames at once. So this tries it: for a few seconds it switches
/// between three and one, compares how fast the chip got through frames, and keeps the
/// shorter line only if that made next to no difference. If one is too few, it tries two.
/// It looks again now and then. (Not how fast the game got through them: it runs ahead
/// while the line fills.) The engine has the same thing in `dxmt_latency.hpp`.
#[derive(Default)]
pub struct Hold {
    /// Only one, whatever it costs.
    pub always: bool,
    begun: u64, done: u64, done_at: f64, gap: f64,
    /// How often waiting led nowhere.
    stuck: u32,
    last: f64,
    /// How many frames may be in the works; 0 before anything was tried.
    level: u64,
    trial: Option<Trial>,
    /// Seconds until the next one, and how long to leave it after that.
    next: Option<f64>, pause: f64,
    seen: u32, dry: u32,
}
struct Trial { level: u64, phase: usize, seen: u32, times: [Vec<f64>; 2] }

impl Hold {
    const MOST: u64 = 3;
    const WINDOW: u32 = 24;
    /// The game handed a picture over. Returns its number.
    pub fn begin(&mut self) -> u64 { self.begun += 1; self.begun }
    /// The graphics chip is done with that one.
    pub fn finish(&mut self, number: u64, at: f64) {
        if number <= self.done { return; }
        let gap = (at - self.done_at) / (number - self.done) as f64;
        if self.done_at > 0.0 && gap > 0.0 && gap < 0.25 { self.gap = if self.gap == 0.0 { gap } else { self.gap * 0.8 + gap * 0.2 }; }
        let frames = number - self.done;
        let known = self.done_at > 0.0;
        (self.done, self.done_at) = (number, at);
        if !known { return; }
        if gap > 0.25 { self.interrupt(); return; }
        for _ in 0..frames { self.compare(gap); }
    }
    /// Starts over with what it found out, not with what the chip is working on.
    pub fn forget(&mut self) {
        *self = Hold { begun: self.begun, done: self.done, done_at: self.done_at, gap: self.gap, ..Hold::default() };
    }
    fn interrupt(&mut self) { // loading says nothing
        self.trial = None;
        self.next = Some(self.next.unwrap_or(2.0).max(1.0));
        (self.seen, self.dry) = (0, 0);
    }
    fn compare(&mut self, time: f64) {
        const PHASES: usize = 8;
        let Some(t) = &mut self.trial else { return };
        t.seen += 1;
        if t.seen > 5 { t.times[t.phase % 2].push(time); } // the line has to get longer or shorter first
        if t.seen < Self::WINDOW { return; }
        t.seen = 0;
        t.phase += 1;
        if t.phase < PHASES { return; }
        let [with, without] = &mut t.times;
        let fine = usual(without) <= usual(with) * 1.025;
        let level = t.level;
        self.trial = None;
        if !fine && level + 1 < Self::MOST { self.try_with(level + 1); return; }
        self.level = if fine { level } else { Self::MOST };
        self.later();
    }
    fn limit(&self) -> u64 {
        if self.always { return 1; }
        match &self.trial { Some(t) if t.phase % 2 == 1 => t.level, Some(_) => Self::MOST, None if self.level == 0 => Self::MOST, None => self.level }
    }
    /// Whether the game, which just handed a picture over, should wait for the chip.
    pub fn full(&self) -> bool { self.begun - self.done > self.limit() }
    /// How long that may take at most, in seconds. 0 if there is nothing to go by.
    pub fn patience(&self, now: f64) -> f64 {
        if self.gap == 0.0 || self.stuck >= 5 || now - self.done_at > 0.25 { 0.0 } else { (self.gap * 1.6 + 0.004).min(0.08) }
    }
    /// It took longer than that. If that keeps happening, waiting does no good here.
    pub fn gave_up(&mut self) { self.stuck += 1; }
    fn try_with(&mut self, level: u64) { self.trial = Some(Trial { level, phase: 0, seen: 0, times: Default::default() }); }
    fn later(&mut self) {
        self.pause = (self.pause * 2.0).clamp(30.0, 240.0);
        self.next = Some(self.pause);
        (self.seen, self.dry) = (0, 0);
    }
    /// The game got to go on at `now`, after it stood still for `waited`.
    pub fn went_on(&mut self, now: f64, waited: f64) {
        let frame = now - self.last;
        let first = self.last == 0.0;
        self.last = now;
        if first || frame > 0.25 { self.interrupt(); return; }
        if self.trial.is_some() { return; }
        if self.level == 1 {
            // The game got slower than the chip, which now runs out of work.
            if waited < (frame * 0.08).min(0.0015) { self.dry += 1; }
            self.seen += 1;
            if self.seen == Self::WINDOW {
                if self.dry > Self::WINDOW / 8 { self.level = 2; self.later(); }
                (self.seen, self.dry) = (0, 0);
            }
        }
        let next = self.next.unwrap_or(2.0) - frame;
        self.next = Some(next);
        if next <= 0.0 { self.try_with(1); }
    }
    /// What it settled on, for the notes. 0 while it does not know.
    pub fn settled(&self) -> u64 { if self.always { 1 } else if self.trial.is_some() { 0 } else { self.level } }
}

/// Whether something extra may stay on: only if frames come as fast with it as without.
/// For a few seconds it goes on and off by turns, and the frame times are compared.
/// It looks again now and then, because another place in the game may have less to spare.
#[derive(Default)]
pub struct Worth { on: bool, known: bool, last: f64, next: Option<f64>, pause: f64, trial: Option<Trial> }

impl Worth {
    const WINDOW: u32 = 24;
    const PHASES: usize = 10;
    /// A frame begins at `now`. Returns whether to do the extra work for it.
    pub fn frame(&mut self, now: f64) -> bool {
        let gap = now - self.last;
        let first = self.last == 0.0;
        self.last = now;
        if first { return self.on; }
        if gap > 0.25 { // loading says nothing
            self.trial = None;
            self.next = Some(self.next.unwrap_or(6.0).max(3.0));
            return self.on;
        }
        let Some(t) = &mut self.trial else {
            let next = self.next.unwrap_or(6.0) - gap;
            self.next = Some(next);
            if next <= 0.0 { self.trial = Some(Trial { level: 0, phase: 0, seen: 0, times: Default::default() }); }
            return self.on;
        };
        t.seen += 1;
        if t.seen > 5 { t.times[t.phase % 2].push(gap); } // earlier frames still belong to the other way
        if t.seen == Self::WINDOW { t.seen = 0; t.phase += 1; }
        if t.phase < Self::PHASES { return t.phase % 2 == 1; }
        let [without, with] = &mut t.times;
        (self.on, self.known) = (usual(with) <= usual(without) * 1.01, true);
        self.trial = None;
        self.pause = (self.pause * 2.0).clamp(60.0, 240.0);
        self.next = Some(self.pause);
        self.on
    }
    /// `None` until it was tried.
    pub fn settled(&self) -> Option<bool> { self.known.then_some(self.on) }
}
/// The mean without the longest and shortest tenth, which are hitches.
fn usual(v: &mut [f64]) -> f64 {
    v.sort_by(f64::total_cmp);
    let cut = v.len() / 10;
    v[cut..v.len() - cut].iter().sum::<f64>() / (v.len() - 2 * cut) as f64
}

/// The copies of the game's last pictures. One may only be written while nothing
/// reads it.
pub const SLOTS: usize = 8;

#[derive(Clone, Copy, PartialEq, Debug)]
pub struct Frame {
    pub slot: usize,
    pub number: u64,
    pub time: f64,
}

#[derive(Default)]
pub struct Ring {
    writing: [bool; SLOTS],
    reading: [bool; SLOTS],
    newest: Option<Frame>,
    previous: Option<Frame>,
    count: u64,
}

impl Ring {
    /// A free place for the picture being drawn, with its number.
    pub fn begin(&mut self) -> Option<(usize, u64)> {
        let kept = |f: &Option<Frame>, i| f.is_some_and(|f| f.slot == i);
        let slot = (0..SLOTS).find(|&i| !self.writing[i] && !self.reading[i] && !kept(&self.newest, i) && !kept(&self.previous, i))?;
        self.writing[slot] = true;
        self.count += 1;
        Some((slot, self.count))
    }

    /// The graphics chip finished drawing it.
    pub fn finish(&mut self, slot: usize, number: u64, time: f64, good: bool) {
        self.writing[slot] = false;
        if good && self.newest.is_none_or(|n| n.number < number) {
            self.previous = self.newest;
            self.newest = Some(Frame { slot, number, time });
        }
    }

    pub fn latest(&self) -> (Option<Frame>, Option<Frame>) { (self.newest, self.previous) }

    pub fn read(&mut self, slots: &[usize]) {
        self.reading = [false; SLOTS];
        for &s in slots { self.reading[s] = true; }
    }

    /// Forgets the pictures, but not that some are still being written.
    pub fn clear(&mut self) {
        self.newest = None;
        self.previous = None;
    }
}

/// The moments at which the screen refreshes.
#[derive(Clone, Copy)]
pub struct Grid {
    pub phase: f64,
    pub period: f64,
}

impl Grid {
    pub fn next(&self, after: f64) -> f64 {
        self.phase + ((after - self.phase) / self.period).floor() * self.period + self.period
    }
}

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Show {
    /// The game keeps up with the screen: stay out of the way.
    Nothing,
    /// What is on the screen is still the best there is.
    Same,
    Real(Frame),
    /// A picture of the moment `t`: 0 is `previous`, 1 is `newest`, more is later.
    Made { newest: Frame, previous: Frame, t: f64 },
}

/// How Frame Boost fills the gaps.
#[derive(Clone, Copy, PartialEq, Debug, Default)]
pub enum Fill {
    #[default]
    Off,
    /// With pictures between two real ones. Clean, but it has to know the later
    /// one, so everything is shown up to one of the game's frames later.
    Between,
    /// With a guess of what comes next. Real pictures are never held back.
    Ahead,
}

/// Decides what each refresh shows.
#[derive(Default)]
pub struct Pacer {
    period: f64,
    active: bool,
    last: Option<(u64, f64)>,
    seen: u64,
    /// How old a picture gets before the next one arrives, as seen at refreshes.
    oldest: f64,
    age: f64,
    /// How many pictures came so far, and which one is on the screen, with fractions.
    index: f64,
    content: f64,
}

impl Pacer {
    /// `lead` is how long before the refresh this gets decided. `always`: show the
    /// real pictures as well when there is no gap to fill, to enlarge them.
    pub fn decide(&mut self, newest: Option<Frame>, previous: Option<Frame>, refresh_at: f64, refresh: f64, lead: f64, fill: Fill, always: bool) -> Show {
        let Some(newest) = newest else { return Show::Nothing };
        let gap = previous.map(|p| (newest.time - p.time) / (newest.number - p.number).max(1) as f64).unwrap_or(0.0);
        if newest.number != self.seen && gap > 0.0 {
            self.seen = newest.number;
            self.index += 1.0;
            if gap > 0.25 {
                // The game loaded something. That says nothing about its speed.
                self.oldest = 0.0;
            } else {
                self.period = if self.period == 0.0 || gap > 4.0 * self.period { gap } else { self.period * 0.85 + gap * 0.15 };
                // Slowly forgotten, so that the wait gets no longer than needed.
                self.oldest = self.age.max(self.oldest - self.period * 0.01).min(self.period);
            }
        }
        // With some distance between on and off, it does not flicker between them.
        let ratio = self.period / refresh;
        self.active = fill != Fill::Off && ratio > if self.active { 1.06 } else { 1.15 };
        let age = refresh_at - lead - newest.time;
        self.age = age;
        if !(self.active || always) || age > 0.5 {
            self.last = None;
            return Show::Nothing;
        }
        let steady = previous.is_some_and(|p| newest.time - p.time < 2.5 * self.period);
        let mut t = 1.0;
        if self.active && steady {
            t = match fill {
                Fill::Between => self.between(age, ratio),
                _ => 1.0 + (age / self.period).clamp(0.0, 1.0),
            };
        }
        // Next to a real picture, that one is as good and sharper.
        if (t - 1.0).abs() < 0.12 { t = 1.0; } else if t < 0.06 { t = 0.0; }
        if self.last == Some((newest.number, t)) || (t == 0.0 && self.last == Some((newest.number - 1, 1.0))) {
            return Show::Same;
        }
        self.last = Some((newest.number, t));
        match previous {
            Some(previous) if t == 0.0 => Show::Real(previous),
            Some(previous) if t != 1.0 => Show::Made { newest, previous, t },
            _ => Show::Real(newest),
        }
    }
    /// The moment to show so that motion runs evenly, and that reaches the newest
    /// picture just when the next one is due.
    fn between(&mut self, age: f64, ratio: f64) -> f64 {
        let mut target = self.index + (age - self.oldest) / self.period;
        // At 30 of 60, every other picture can be a real one.
        let whole = ratio.round();
        if (ratio - whole).abs() < 0.05 * whole { target = (target * whole).round() / whole; }
        // The game is never quite regular; the motion on the screen should be.
        let due = self.content + 1.0 / ratio;
        self.content = if (target - due).abs() > 1.0 { target } else { due + (target - due) * 0.12 };
        self.content = self.content.clamp(self.index - 1.0, self.index);
        self.content - (self.index - 1.0)
    }
    /// Whether `newest` will still be the newest one at `then`, as far as one can tell.
    pub fn settled(&self, newest: Option<Frame>, then: f64) -> bool {
        self.active && self.period > 0.0 && newest.is_some_and(|f| f.time + self.period * 0.93 > then)
    }
    /// Whether gaps are being filled.
    pub fn fills(&self) -> bool { self.active }
}

/// Judges whether Frame Boost is worth what it costs. Making pictures takes time on
/// the graphics chip, so the game itself always gets a little slower. That is a good
/// trade as long as clearly more reaches the screen. If it is not, a lighter way of
/// making them gets its turn, then the game runs alone for a while.
#[derive(Default)]
pub struct Guard {
    stage: Stage, alone: f64, game: f64, seen: f64, n: u32, skip: u32, short: u32,
    /// What failed, until it is certain that the scene did not just get heavier.
    failed: Option<(Run, f64, f64)>,
    pauses: u32, steady: u32, lost: u32,
    /// The game keeps up with the screen, or nearly.
    pub idle: bool,
    /// The game itself runs below `FLOOR`: what is made of so few pictures looks wrong,
    /// and waiting for them can be felt.
    pub slow: bool,
    sunk: u32,
    /// That happened, so there is no point in many more tries.
    fell: bool,
    /// The game gets held to this many frames, which leaves the chip some room.
    cap: f64,
    pub off: bool,
}
#[derive(Clone, Copy, PartialEq, Debug, Default)]
pub enum Run { #[default] Rest, Full, Light }
#[derive(Clone, Copy, PartialEq, Debug, Default)]
enum Stage { #[default] Alone, On(Run), Pause(u32) }

/// All in half seconds: what to skip after a change, and what to measure.
const SETTLE: u32 = 2;
const SAMPLES: u32 = 4;
const TRIAL: u32 = 8;
const PAUSE: u32 = 90;
const PROBE: u32 = 80;
/// The least that has to be left of the game's own frames, and the least gain.
const KEPT: f64 = 0.72;
const GAIN: f64 = 1.12;

/// Frame Boost needs so many real pictures a second. The game may miss it by a hair,
/// since one that holds itself to 30 comes out at 29.9.
pub const FLOOR: f64 = 30.0;
const HAIR: f64 = 0.985;
const SUNK: u32 = 3;

/// Where to hold a game that reaches `alone` frames by itself on a screen of `hz`. A
/// chip without a moment to spare delivers every extra picture too late.
fn room(alone: f64, hz: f64) -> f64 {
    if alone >= hz * 0.95 || alone < 10.0 { return 0.0; }
    // A whole share of the refreshes runs perfectly evenly, if one is close.
    for parts in [2.0, 3.0, 4.0] {
        let even = hz / parts;
        if alone >= even * 0.99 && alone <= even * 1.2 && even >= FLOOR { return even; }
    }
    (alone * 0.92).max(FLOOR)
}

/// So many half seconds with far too few pictures are enough.
const LOST: u32 = 3;

impl Guard {
    fn go(&mut self, stage: Stage) { self.stage = stage; (self.game, self.seen, self.n, self.skip, self.short, self.steady, self.lost, self.sunk) = (0.0, 0.0, 0, 0, 0, 0, 0, 0); }
    /// What the game may draw at most, or 0.
    pub fn cap(&self) -> f64 { if matches!(self.stage, Stage::On(_)) && self.steady % PROBE < PROBE - 4 { self.cap } else { 0.0 } }

    /// Called twice a second with the frames that the game draws and those that get
    /// on the screen. Returns how Frame Boost may run.
    pub fn update(&mut self, game: f64, seen: f64, showing: bool, hz: f64) -> Run {
        if self.off { return Run::Rest; }
        let now = match self.stage { Stage::On(r) => r, _ => Run::Rest };
        if let Stage::Pause(left) = self.stage {
            if left == 0 { self.failed = None; self.go(Stage::Alone); } else { self.stage = Stage::Pause(left - 1); }
            return Run::Rest;
        }
        // Loading screens and pauses say nothing, nor does a game that needs no help.
        if game < 5.0 || (now != Run::Rest && !showing) { (self.game, self.seen, self.n) = (0.0, 0.0, 0); return now; }
        if self.skip < SETTLE { self.skip += 1; return now; }
        if now == Run::Rest {
            self.game += game; self.n += 1;
            if self.n < SAMPLES { return now; }
            self.alone = self.game / self.n as f64;
            self.cap = room(self.alone, hz);
            if self.alone < FLOOR * HAIR {
                self.slow = true; self.idle = false; self.failed = None;
                (self.game, self.n) = (0.0, 0);
                return now;
            }
            self.slow = false;
            // The screen could not show enough more to be worth it: keep looking.
            if self.alone * GAIN > hz { self.failed = None; self.idle = true; (self.game, self.n) = (0.0, 0); return now; }
            self.idle = false;
            let next = match self.failed.take() {
                None => Run::Full,
                // The scene had become heavier, it was not Frame Boost.
                Some((run, game, seen)) if self.worth(game, seen) => run,
                Some((Run::Full, ..)) => Run::Light,
                Some(_) => {
                    self.pauses += if self.fell { 2 } else { 1 };
                    if self.pauses >= 3 { self.off = true; } else { self.go(Stage::Pause(PAUSE)); }
                    return Run::Rest;
                }
            };
            self.go(Stage::On(next));
            return next;
        }
        // Too few real ones, for more than a second: that is where it starts to look wrong.
        self.sunk = if game < FLOOR * 0.95 { self.sunk + 1 } else { 0 };
        if self.sunk >= SUNK {
            // Whether that was the scene or Frame Boost shows once the game runs alone.
            (self.failed, self.fell) = (Some((now, game, seen)), true);
            self.go(Stage::Alone);
            return Run::Rest;
        }
        // Fewer pictures than the game made: that is plain to see.
        self.short = if seen < game * 0.95 { self.short + 1 } else { 0 };
        // Far fewer than it had alone: more room would not make up for that.
        self.lost = if seen < self.alone * 0.6 { self.lost + 1 } else { 0 };
        let hopeless = self.lost >= LOST;
        self.steady += 1;
        // Now and then without the limit, in case the game could do more by now.
        if self.cap > 0.0 && self.steady % PROBE == PROBE - 1 && game > self.cap * 1.12 {
            self.alone = game * 1.05; self.cap = room(self.alone, hz);
        }
        // What happens in those moments says nothing about the rest.
        if self.cap > 0.0 && self.steady % PROBE >= PROBE - 4 { self.skip = SETTLE - 1; self.short = 0; return now; }
        self.game += game; self.seen += seen; self.n += 1;
        if self.n < TRIAL && self.short < 4 && !hopeless { return now; }
        let (game, seen) = (self.game / self.n as f64, self.seen / self.n as f64);
        (self.game, self.seen, self.n) = (0.0, 0.0, 0);
        // Many still come too late: a little more room, as long as the game can spare it.
        if !hopeless && self.cap > 0.0 && game > self.cap * 0.88 && seen < hz * 0.9 && self.cap * 0.93 >= (self.alone * 0.78).max(FLOOR) {
            self.cap *= 0.93;
            (self.skip, self.short) = (0, 0);
            return now;
        }
        if self.short < 4 && !hopeless && self.worth(game, seen) { return now; }
        self.failed = Some((now, game, seen));
        self.go(Stage::Alone);
        Run::Rest
    }
    fn worth(&self, game: f64, seen: f64) -> bool {
        let least = if self.cap > 0.0 { (self.alone * KEPT).min(self.cap * 0.9) } else { self.alone * KEPT };
        game >= least.max(FLOOR * 0.95) && seen >= self.alone * GAIN
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn extra_work_stays_only_if_it_is_free() {
        // `extra`: how much longer a frame takes with it. The noise is the same each time.
        let run = |extra: f64, seconds: f64| {
            let (mut w, mut now, mut seed, mut with) = (Worth::default(), 1.0, 7u32, 0.0);
            while now < seconds {
                let on = w.frame(now);
                seed = seed.wrapping_mul(1664525).wrapping_add(1013904223);
                let step = 0.025 * (1.0 + 0.06 * ((seed >> 16) as f64 / 65536.0 - 0.5)) * if on { 1.0 + extra } else { 1.0 };
                if on { with += step; }
                now += step;
            }
            (w.settled(), with / seconds)
        };
        assert_eq!(run(0.0, 4.0).0, None);
        let (free, share) = run(0.0, 200.0); assert_eq!(free, Some(true)); assert!(share > 0.8);
        let (dear, share) = run(0.03, 200.0); assert_eq!(dear, Some(false)); assert!(share < 0.08, "{share}");
        let mut w = Worth::default();
        for i in 0..100 { assert!(!w.frame(1.0 + i as f64)); } // only loading
        assert_eq!(w.settled(), None);
    }

    #[test]
    fn meter_measures_and_skips_loading() {
        let (mut m, mut t) = (Meter::default(), 0.0);
        for _ in 0..30 * 60 { m.tick(t); t += 1.0 / 30.0; }
        assert!((m.fps(t) - 30.0).abs() < 1.0);
        assert!(m.fps(t + 5.0) < 0.5);
        t += 20.0; // a loading screen
        for _ in 0..90 * 60 { m.tick(t); t += 1.0 / 60.0; }
        let (typical, low, n) = m.summary().unwrap();
        assert!((typical - 60.0).abs() < 2.0 && low > 28.0 && n > 80, "{typical} {low} {n}");
        m.restart();
        assert!(m.summary().is_none());
    }

    #[test]
    fn waits_tell_the_screen_from_the_game() {
        let hz = 1.0 / 60.0;
        let (mut w, mut t) = (Waits::default(), 1.0);
        for _ in 0..100 { t += 2.0 * hz; w.tick(t - 0.01, t); } // held to every other refresh
        let s = w.summary(hz).unwrap();
        assert!(s.in_step > 99.0 && (s.wait - 0.01).abs() < 1e-9 && (s.frame - 2.0 * hz).abs() < 1e-9);
        let (mut w, mut t) = (Waits::default(), 1.0);
        for i in 0..200 { t += 0.018 + (i * 7 % 11) as f64 * 0.001; w.tick(t, t); } // as fast as it can
        let s = w.summary(hz).unwrap();
        assert!(s.in_step < 40.0 && s.wait == 0.0, "{s:?}");
        w.tick(t + 9.0, t + 9.0); // a loading screen is no frame
        assert!(w.summary(hz).unwrap().frame < 0.03);
    }

    #[test]
    fn limiter_is_even_and_never_bursts() {
        let (mut l, mut now, mut starts) = (Limiter::default(), 0.0, vec![]);
        for i in 0..200 {
            now = l.wait_until(now, 60.0);
            starts.push(now);
            now += if i == 100 { 0.2 } else { 0.004 };
        }
        for w in starts.windows(2) { assert!(w[1] - w[0] > 1.0 / 60.0 - 1e-6); }
        assert!((starts[99] - 99.0 / 60.0).abs() < 1e-6);
        assert_eq!(l.wait_until(5.0, 0.0), 5.0);
    }

    #[test]
    fn ring_never_overwrites_what_is_in_use() {
        let mut r = Ring::default();
        let a = r.begin().unwrap(); let b = r.begin().unwrap();
        r.finish(b.0, b.1, 1.0, true);
        r.finish(a.0, a.1, 1.1, true); // finished late: older than what is shown
        assert_eq!(r.latest().0.unwrap().number, b.1);
        let c = r.begin().unwrap(); r.finish(c.0, c.1, 1.2, true);
        let spare = (0..SLOTS).find(|s| ![b.0, c.0].contains(s)).unwrap();
        r.read(&[spare]);
        let mut taken = vec![];
        while let Some((s, _)) = r.begin() { taken.push(s); }
        assert_eq!(taken.len(), SLOTS - 3);
        for s in [spare, b.0, c.0] { assert!(!taken.contains(&s)); }
    }

    /// Plays a game at `fps` on a screen; returns the refreshes per second that
    /// showed something new, the unevenness of motion, and the delay of real pictures.
    fn play(fps: f64, hz: f64, fill: Fill, jitter: f64) -> (f64, f64, f64) {
        // Averaged over ways in which the game and the screen can be out of step.
        let all: Vec<_> = (0..10).map(|i| once(fps, hz, fill, jitter, (i as f64 + 0.5) / 10.0 / fps)).collect();
        let mean = |f: fn(&(f64, f64, f64)) -> f64| all.iter().map(f).sum::<f64>() / all.len() as f64;
        (mean(|r| r.0), mean(|r| r.1), mean(|r| r.2))
    }
    fn once(fps: f64, hz: f64, fill: Fill, jitter: f64, offset: f64) -> (f64, f64, f64) {
        let (lead, refresh) = (0.004, 1.0 / hz);
        let times: Vec<f64> = (0..(fps * 20.0) as usize).map(|i| (i as f64 + jitter * ((i * 7919 % 13) as f64 / 13.0 - 0.5)) / fps + offset).collect();
        let (mut pacer, mut shown, mut delays) = (Pacer::default(), vec![], vec![]);
        let (mut due, mut content, mut fresh) = (0usize, 0.0, 0);
        for v in 1..(20.0 * hz) as usize {
            let at = v as f64 * refresh;
            let ready = if fill == Fill::Off { at } else { at - lead };
            let n = times.partition_point(|t| *t <= ready);
            if n < 2 { continue; }
            let frame = |n: usize| Frame { slot: 0, number: n as u64, time: times[n - 1] };
            let real = |n: usize| (n - 1) as f64 / fps;
            let show = pacer.decide(Some(frame(n)), Some(frame(n - 1)), at, refresh, lead, fill, false);
            let next = match show {
                Show::Made { t, .. } => real(n) + (t - 1.0) / fps,
                Show::Same => content,
                Show::Real(f) => real(f.number as usize),
                Show::Nothing => real(n),
            };
            while due < times.len() && real(due + 1) <= next + 1e-9 { delays.push(at - times[due]); due += 1; }
            if next != content { fresh += 1; }
            shown.push(next - content);
            content = next;
        }
        if fill != Fill::Off { assert!(shown.iter().skip(60).all(|s| *s > -1e-6), "{fps} {hz}: went back"); }
        let tail = &shown[shown.len() / 2..];
        let uneven = (tail.iter().map(|s| (s - refresh).powi(2)).sum::<f64>() / tail.len() as f64).sqrt() / refresh;
        let late = &delays[delays.len() / 2..];
        (fresh as f64 / 20.0, uneven, late.iter().sum::<f64>() / late.len() as f64)
    }

    #[test]
    fn boost_fills_the_screen_evenly() {
        for (fps, hz) in [(24.0, 60.0), (30.0, 60.0), (37.0, 60.0), (45.0, 60.0), (50.0, 60.0), (30.0, 120.0), (55.0, 120.0), (80.0, 120.0)] {
            let (plain, rough, before) = play(fps, hz, Fill::Off, 0.2);
            for (fill, most) in [(Fill::Between, 1.1 / fps + 0.004), (Fill::Ahead, 0.005)] {
                let (boosted, smooth, after) = play(fps, hz, fill, 0.2);
                println!("{fps:3} fps on {hz:3} Hz, {fill:?}: {plain:5.1} -> {boosted:5.1} new pictures a second, unevenness {rough:.2} -> {smooth:.2}, delay {:.1} -> {:.1} ms", before * 1e3, after * 1e3);
                assert!(boosted > hz * 0.88, "{fps} {hz} {fill:?}: {boosted}");
                assert!(smooth < rough * 0.6, "{fps} {hz} {fill:?}: {rough} {smooth}");
                assert!(after - before < most, "{fps} {hz} {fill:?}: {before} {after}");
            }
        }
    }

    #[test]
    fn every_other_picture_is_real_and_loading_does_not_confuse_it() {
        let mut p = Pacer::default();
        let time = |n: u64| n as f64 / 30.0 + if n > 90 { 3.0 } else { 0.0 } + (n * 7 % 5) as f64 * 0.0008;
        let f = |n: u64| Some(Frame { slot: 0, number: n, time: time(n) });
        let (mut real, mut made) = (0, 0);
        for v in 4..900 {
            let at = v as f64 / 60.0 + 0.003;
            let n = (1..500).take_while(|n| time(*n) <= at - 0.004).last().unwrap_or(0);
            if n < 2 { continue; }
            let s = p.decide(f(n), f(n - 1), at, 1.0 / 60.0, 0.004, Fill::Between, false);
            if at < 6.8 { continue; } // half a second after the loading ended
            match s { Show::Real(_) => real += 1, Show::Made { .. } => made += 1, _ => {} }
        }
        assert!(real > 220 && made > 220, "{real} {made}");
    }

    #[test]
    fn enlarging_alone_shows_every_picture_once() {
        let mut p = Pacer::default();
        let f = |n: u64| Some(Frame { slot: 0, number: n, time: n as f64 / 40.0 });
        let mut got = vec![];
        for v in 2..240 {
            let at = v as f64 / 60.0;
            let n = ((at - 0.004) * 40.0).floor() as u64;
            if n < 2 { continue; }
            match p.decide(f(n), f(n - 1), at, 1.0 / 60.0, 0.004, Fill::Off, true) { Show::Real(f) => got.push(f.number), Show::Same => {}, x => panic!("{x:?}") }
        }
        assert!(got.windows(2).all(|w| w[1] == w[0] + 1) && got.len() > 140);
    }

    /// A game that reaches `alone(second)` by itself on a 60 Hz screen. `cost` is what
    /// one made picture takes, for the full and for the light way, in milliseconds.
    fn session(alone: impl Fn(f64) -> f64, cost: [f64; 2], seconds: usize) -> (Guard, Vec<(Run, f64, f64)>) {
        let (mut g, mut run, mut log) = (Guard::default(), Run::Rest, vec![]);
        for i in 0..seconds * 2 {
            let mut game = alone(i as f64 / 2.0);
            let (mut seen, mut showing) = (game, false);
            if run != Run::Rest {
                let each = cost[(run == Run::Light) as usize] / 1e3;
                let free = game;
                // The chip draws both: game frames, and made pictures for the rest.
                game = ((1.0 - 60.0 * each) / (1.0 / free - each)).clamp(1.0, free);
                if g.cap() > 0.0 { game = game.min(g.cap()); }
                showing = game < 60.0 / 1.15;
                // Without room to spare, half of the extra pictures come too late.
                let spare = 1.0 - game / free - (60.0 - game) * each;
                seen = if spare > 0.01 { 60.0 } else { game + (60.0 - game) * 0.5 };
            }
            log.push((run, game, seen));
            run = g.update(game, seen, showing, 60.0);
        }
        (g, log)
    }

    #[test]
    fn frame_boost_shows_more_or_leaves() {
        // It starts within four seconds, and most refreshes show something new.
        for fps in [33.0, 36.0, 41.0, 48.0] {
            let (g, log) = session(|_| fps, [2.0, 0.8], 120);
            assert!(!g.off && log[8].0 == Run::Full, "{fps}: {:?}", &log[..12]);
            let on: Vec<_> = log[10..].iter().filter(|l| l.0 != Run::Rest).collect();
            assert!(on.len() > 200, "{fps}: on for {}", on.len());
            let (game, seen) = on.iter().fold((0.0, 0.0), |s, l| (s.0 + l.1 / on.len() as f64, s.1 + l.2 / on.len() as f64));
            println!("{fps} FPS alone: {game:.0} drawn, {seen:.0} shown, limit {:.0}", g.cap());
            assert!(seen > 56.0 && game > fps * 0.8, "{fps}: {game} {seen}");
        }
        // The full way is too much for this chip, the light one is not.
        let (g, log) = session(|_| 40.0, [12.0, 1.0], 120);
        assert!(!g.off && log.last().unwrap().0 == Run::Light, "{:?}", log.last());
        // Both are too much: it leaves soon, tries again later, and gives up in the end.
        let (g, log) = session(|_| 40.0, [15.0, 14.0], 300);
        let on = log.iter().filter(|l| l.0 != Run::Rest).count();
        assert!(g.off && on < 100, "{} {on}", g.off);
        // On a chip that is far too slow, as measured on a virtual Mac, each try is over soon.
        let (mut g, mut run, mut tries) = (Guard::default(), Run::Rest, vec![0]);
        for _ in 0..600 {
            let was = run;
            run = if run == Run::Rest { g.update(36.0, 36.0, false, 60.0) } else { g.update(30.0, 16.0, true, 60.0) };
            if run != Run::Rest { *tries.last_mut().unwrap() += 1; } else if was != Run::Rest { tries.push(0); }
        }
        assert!(g.off && tries.iter().all(|t| *t <= SETTLE + LOST), "{tries:?}");
        // A heavier scene does not get blamed on it.
        let (g, log) = session(|t| if t < 40.0 { 50.0 } else { 31.0 }, [2.0, 0.8], 120);
        assert!(!g.off && log.last().unwrap().0 == Run::Full);
        // A lighter one is not held back by the limit of the heavy one.
        let (g, log) = session(|t| if t < 40.0 { 33.0 } else { 50.0 }, [2.0, 0.8], 120);
        assert!(!g.off && log.last().unwrap().1 > 42.0, "{:?} {}", log.last(), g.cap());
        // A game that nearly keeps up with the screen is left alone, until it does not.
        let (g, log) = session(|t| if t < 40.0 { 57.0 } else { 40.0 }, [2.0, 0.8], 120);
        assert!(!g.off && log[..80].iter().all(|l| l.0 == Run::Rest) && log.last().unwrap().0 == Run::Full);
        // Nothing is decided on a loading screen.
        let mut g = Guard::default();
        for _ in 0..100 { assert!(g.update(0.0, 0.0, false, 60.0) == Run::Rest); }
        assert!(!g.off);
    }

    #[test]
    fn frame_boost_keeps_out_below_30() {
        // Never even tried.
        for fps in [14.0, 24.0, 29.0] {
            let (g, log) = session(|_| fps, [2.0, 0.8], 120);
            assert!(g.slow && !g.off && log.iter().all(|l| l.0 == Run::Rest), "{fps}");
        }
        // A game that holds itself to 30, on a chip that could do more, gets it.
        assert!(session(|_| 29.8, [0.01, 0.01], 60).1.last().unwrap().0 == Run::Full);
        // It leaves within three seconds of the game sinking below, and comes back.
        let (g, log) = session(|t| if (40.0..80.0).contains(&t) { 24.0 } else { 42.0 }, [2.0, 0.8], 120);
        assert!(log[70].0 == Run::Full && log[87..160].iter().all(|l| l.0 == Run::Rest) && log.last().unwrap().0 == Run::Full && !g.slow);
        assert!(log.iter().filter(|l| l.0 != Run::Rest && l.1 < 29.0).count() <= 8);
        // Where only Frame Boost itself pushes the game below, it does not try forever.
        let (_, log) = session(|_| 31.0, [6.0, 5.0], 120);
        assert!(log.iter().filter(|l| l.0 != Run::Rest).count() <= 22);
    }

    /// The game's thread, what hands its work on, and the chip, in milliseconds. Returns
    /// the frame rate, and the time from the start of a frame to the end of its picture.
    /// The chip is faster by `together` if it gets a frame long before it is through with the last.
    fn line(cpu: f64, pass_on: f64, gpu: f64, uneven: f64, together: f64, hold: bool) -> (f64, f64) {
        let (mut h, mut now, mut chip, mut passed) = (Hold::default(), 0.0f64, 0.0f64, 0.0f64);
        let mut wobble = { let mut s = 7u64; move |v: f64| { s = s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407); v * (1.0 + uneven * (((s >> 40) % 2001) as f64 / 1000.0 - 1.0)) / 1e3 } };
        let (mut done, mut told, mut lag, mut from) = (vec![0.0f64], 1usize, 0.0, (0, 0.0));
        const N: usize = 12000;
        for n in 1..=N {
            let start = now;
            now += wobble(cpu);
            let tell = |h: &mut Hold, told: &mut usize, done: &[f64], now: f64| while *told < done.len() && done[*told] <= now { h.finish(*told as u64, done[*told]); *told += 1; };
            // Three pictures to draw on: the third last one has to be done in any case.
            if n > 2 { now = now.max(done[n - 2]); }
            let asked = now;
            assert_eq!(h.begin(), n as u64);
            passed = passed.max(now) + wobble(pass_on);
            let more = if done[n - 1] - passed > gpu * 0.0007 { 1.0 - together } else { 1.0 };
            chip = chip.max(passed) + wobble(gpu) * more;
            done.push(chip);
            tell(&mut h, &mut told, &done, now);
            // The news that a picture is done takes a moment as well.
            while hold && h.full() && h.patience(now) > 0.0 { now = now.max(done[told] + 0.0015); tell(&mut h, &mut told, &done, now); }
            h.went_on(now, now - asked);
            if n == N / 4 { from = (n, now); }
            if n > N / 4 { lag += chip - start; }
        }
        ((N - from.0) as f64 / (now - from.1), lag / (N - N / 4) as f64 * 1e3)
    }

    #[test]
    fn holding_shortens_the_line_and_keeps_the_frame_rate() {
        for (cpu, pass_on, gpu) in [(10.0, 1.0, 25.0), (18.0, 1.0, 25.0), (22.0, 1.0, 25.0), (25.0, 1.0, 25.0), (5.0, 0.5, 8.0), (6.0, 1.0, 33.0), (30.0, 1.0, 12.0)] {
            for (uneven, together) in [(0.03, 0.0), (0.15, 0.0), (0.03, 0.08), (0.15, 0.08)] {
                let (a, b) = (line(cpu, pass_on, gpu, uneven, together, false), line(cpu, pass_on, gpu, uneven, together, true));
                println!("game {cpu:4} chip {gpu:4} uneven {uneven:.2} together {together:.2}: {:5.1} FPS {:5.1} ms -> {:5.1} FPS {:5.1} ms", a.0, a.1, b.0, b.1);
                assert!(b.0 > a.0 * 0.96 && b.1 < a.1 * 1.02 + 0.2, "{cpu} {gpu} {uneven} {together}");
                if cpu < gpu * 0.7 && together == 0.0 && uneven < 0.1 { assert!(b.1 < a.1 * 0.78, "{cpu} {gpu} {uneven}: {} {}", a.1, b.1); }
            }
        }
        // Nothing to go by, or a loading screen: it never waits.
        let mut h = Hold::default();
        assert_eq!(h.patience(1.0), 0.0);
        for n in 1..=5 { assert_eq!(h.begin(), n); h.finish(n, n as f64 * 0.025); }
        h.always = true;
        h.begin(); assert!(!h.full());
        h.begin(); assert!(h.full() && h.patience(0.13) > 0.025 && h.patience(0.13) < 0.06);
        assert_eq!(h.patience(3.0), 0.0);
        for _ in 0..5 { h.gave_up(); }
        assert_eq!(h.patience(0.13), 0.0);
    }

    #[test]
    fn leaves_the_chip_some_room() {
        assert_eq!([60.0, 58.0, 48.0, 34.0, 30.0, 26.0].map(|f| room(f, 60.0).round()), [0.0, 0.0, 44.0, 30.0, 30.0, 30.0]);
        assert_eq!([110.0, 68.0, 45.0, 32.0].map(|f| room(f, 120.0).round()), [101.0, 60.0, 40.0, 30.0]);
    }

    #[test]
    fn boost_steps_aside_when_not_needed() {
        let f = |n: u64, t| Some(Frame { slot: 0, number: n, time: t });
        let mut p = Pacer::default();
        for i in 1..100u64 {
            let t = i as f64 / 60.0;
            assert_eq!(p.decide(f(i + 1, t), f(i, t - 1.0 / 60.0), t + 0.01, 1.0 / 60.0, 0.004, Fill::Between, false), Show::Nothing);
        }
        assert_eq!(p.decide(None, None, 1.0, 1.0 / 60.0, 0.004, Fill::Between, false), Show::Nothing);
        // a game that stopped drawing gets its own picture back
        let mut p = Pacer::default();
        assert!(matches!(p.decide(f(2, 1.0), f(1, 0.96), 1.02, 1.0 / 60.0, 0.004, Fill::Ahead, false), Show::Made { .. }));
        assert_eq!(p.decide(f(2, 1.0), f(1, 0.96), 1.8, 1.0 / 60.0, 0.004, Fill::Ahead, false), Show::Nothing);
    }
}
