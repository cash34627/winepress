//! Turns what was measured during a report into lines that a person can read.

/// One step of the graphics chip's work: drawing into some textures, computing, copying.
#[derive(Clone, Debug, Default)]
pub struct Pass {
    /// What it was, for instance "1440×900 RGBA16F, D32F  load L-  store S-".
    pub what: String,
    pub frame: u64,
    /// Seconds for the shapes and for the pixels, or for all of it and nothing.
    pub took: Option<(f64, f64)>,
}

/// Frame times, sorted out, in milliseconds.
#[derive(Clone, Copy, Debug, Default)]
pub struct Pace { pub fps: f64, pub typical: f64, pub slow: f64, pub worst: f64, pub hitches: usize }
pub fn pace(times: &[f64]) -> Option<Pace> {
    if times.len() < 10 { return None; }
    let mut sorted = times.to_vec();
    sorted.sort_by(f64::total_cmp);
    let at = |share: f64| sorted[((sorted.len() - 1) as f64 * share).round() as usize] * 1e3;
    let mean = sorted.iter().sum::<f64>() / sorted.len() as f64;
    let hitches = times.windows(2).filter(|w| w[1] > w[0] * 2.0 && w[1] > mean * 2.0).count();
    Some(Pace { fps: 1.0 / mean, typical: at(0.5), slow: at(0.9), worst: at(0.99), hitches })
}
/// Typical, the slow tenth, the slowest hundredth, and hitches.
pub fn frames(times: &[f64]) -> String {
    let Some(p) = pace(times) else { return "Too few frames to tell.".into() };
    format!("{:.1} FPS over {} frames. Frame time: typical {:.1} ms, slow tenth {:.1} ms, slowest hundredth {:.1} ms, hitches {}", p.fps, times.len(), p.typical, p.slow, p.worst, p.hitches)
}

/// How long the graphics chip worked. Steps that overlap count once.
pub fn busy(buffers: &mut [(f64, f64)]) -> f64 {
    buffers.sort_by(|a, b| a.0.total_cmp(&b.0));
    let (mut busy, mut until) = (0.0, 0.0f64);
    for (from, to) in buffers { busy += (*to - from.max(until)).max(0.0); until = until.max(*to); }
    busy
}

/// A moment in which the picture stood still.
#[derive(Clone, Copy, Debug, Default)]
pub struct Stall {
    /// Seconds since the game's first picture, and how long it lasted.
    pub at: f64, pub took: f64,
    /// New pipelines, and the seconds that compiling them took, all of them together.
    pub shaders: u64, pub compiling: f64,
    /// Megabytes that macOS had to bring back into memory, and that the game read.
    pub fetched: f64, pub read: f64,
}
impl Stall {
    pub fn cause(&self) -> &'static str {
        if self.compiling >= self.took * 0.4 { "new shaders" }
        else if self.fetched >= 150.0 * self.took.max(0.5) { "memory ran short" }
        else if self.read >= 8.0 { "loading" }
        else { "the game itself" }
    }
}
/// What made the picture stand still, how often, and the seconds that took in all.
pub fn causes(all: &[Stall]) -> Vec<(&'static str, usize, f64)> {
    let mut causes: Vec<(&str, usize, f64)> = vec![];
    for s in all {
        match causes.iter_mut().find(|c| c.0 == s.cause()) { Some(c) => { c.1 += 1; c.2 += s.took; } None => causes.push((s.cause(), 1, s.took)) }
    }
    causes.sort_by(|a, b| b.2.total_cmp(&a.2));
    causes
}
/// The same as text, the worst first, and the longest cases.
pub fn stalls(all: &[Stall]) -> Vec<String> {
    if all.is_empty() { return vec!["The picture never stood still.".into()]; }
    let causes = causes(all);
    let mut out = vec![format!("The picture stood still {} times: {}", all.len(), causes.iter().map(|c| format!("{} × {} ({:.1} s)", c.1, c.0, c.2)).collect::<Vec<_>>().join(", "))];
    let mut longest = all.to_vec();
    longest.sort_by(|a, b| b.took.total_cmp(&a.took));
    longest.truncate(12);
    longest.sort_by(|a, b| a.at.total_cmp(&b.at));
    for s in longest {
        out.push(format!("  after {:4.0} s: {:4.0} ms, {}  ({} shaders in {:.0} ms, {:.0} MB fetched back, {:.0} MB read)", s.at, s.took * 1e3, s.cause(), s.shaders, s.compiling * 1e3, s.fetched, s.read));
    }
    out
}

/// The passes of one typical frame, equal ones together, in the order they came.
pub fn passes(all: &[Pass]) -> Vec<String> {
    // The first and the last frame may be there only in part.
    let (Some(first), Some(last)) = (all.iter().map(|p| p.frame).min(), all.iter().map(|p| p.frame).max()) else { return vec![] };
    let whole: Vec<&Pass> = all.iter().filter(|p| last - first < 2 || (p.frame > first && p.frame < last)).collect();
    let frames = if last - first < 2 { last - first + 1 } else { last - first - 1 } as f64;
    // Only some passes get timed. What is not known takes as long as others of its kind.
    let mut sorts: Vec<(&str, usize, f64, f64, usize)> = vec![];
    for p in &whole {
        let (a, b) = p.took.unwrap_or_default();
        match sorts.iter_mut().find(|s| s.0 == p.what) {
            Some(s) => { s.1 += 1; s.2 += a; s.3 += b; s.4 += p.took.is_some() as usize; }
            None => sorts.push((&p.what, 1, a, b, p.took.is_some() as usize)),
        }
    }
    for s in &mut sorts { if s.4 > 0 { let share = s.1 as f64 / s.4 as f64; s.2 *= share; s.3 *= share; } }
    let timed = whole.iter().filter(|p| p.took.is_some()).count();
    let sum: f64 = sorts.iter().map(|s| s.2 + s.3).sum();
    let mut out = vec![format!("{:.0} passes in a frame, {timed} of {} timed, together {:.2} ms (some run side by side)", whole.len() as f64 / frames, whole.len(), sum / frames * 1e3)];
    out.push("  times   shapes   pixels  what".into());
    const MOST: usize = 60;
    for s in sorts.iter().take(MOST) { out.push(format!("{:7.1} {:8.3} {:8.3}  {}", s.1 as f64 / frames, s.2 / frames * 1e3, s.3 / frames * 1e3, s.0)); }
    if sorts.len() > MOST { out.push(format!("and {} other kinds", sorts.len() - MOST)); }
    out
}

/// One kind of step in a typical frame: what it is, and its milliseconds for shapes and for pixels.
pub type Cost = (String, f64, f64);
pub fn costs(all: &[Pass]) -> Vec<Cost> {
    // passes() has done the arithmetic already
    passes(all).iter().skip(2).filter(|l| !l.starts_with("and ")).filter_map(|l| {
        let mut w = l.split_whitespace().skip(1);
        let (a, b) = (w.next()?.parse().ok()?, w.next()?.parse().ok()?);
        Some((l.get(27..)?.trim().to_string(), a, b))
    }).collect()
}

/// What a report found out, for saying in plain words how the game ran.
#[derive(Clone, Debug, Default)]
pub struct Facts {
    pub pace: Option<Pace>,
    /// How busy the chip was in percent, and its milliseconds for a frame.
    pub chip: f64, pub chip_ms: f64,
    pub costs: Vec<Cost>,
    /// The busiest thread, in percent of a core.
    pub thread: f64,
    /// Milliseconds that the game waits for the screen in each frame, and how regularly in percent.
    pub wait: f64, pub in_step: f64,
    pub hz: f64, pub limit: f64,
    pub causes: Vec<(&'static str, usize, f64)>,
    /// Gigabytes that had to move out of memory.
    pub swap: f64,
    pub heat: usize, pub low_power: bool,
    /// Frame Boost: made and late pictures, if it is on.
    pub boost: Option<(u64, u64)>,
    /// The upscaler: whether it works, and what it says.
    pub upscaler: Option<(bool, String)>,
    /// The game's picture, and the next smaller choice.
    pub drawn: (u64, u64), pub smaller: Option<(u64, u64)>,
    pub own_engine: bool,
}
/// Each line starts with its mark: "!" for what costs speed, "+" for what is fine, "i" for the rest.
pub fn findings(f: &Facts) -> Vec<String> {
    let Some(p) = f.pace else { return vec!["! The game drew too few pictures in those ten seconds to say anything. Take the report while you play, not in a loading screen.".into()] };
    let mut out = vec![];
    let fps = format!("{:.0} FPS", p.fps);
    let free = (f.hz - p.fps).abs() < f.hz * 0.04;
    let limited = f.limit > 0.0 && (f.limit - p.fps).abs() < f.limit * 0.05;
    if limited { out.push(format!("+ {fps}. The frame rate limit of {:.0} holds it there, so your Mac has power left.", f.limit)); }
    else if free { out.push(format!("+ {fps}, as many as your screen can show.")); }
    else if f.chip >= 88.0 { out.push(format!("! {fps}. The graphics chip is the limit: it works without a break and needs {:.0} ms for each picture.", f.chip_ms)); }
    else if f.thread >= 85.0 { out.push(format!("! {fps}. One thread of the game is the limit. The graphics chip is idle {:.0} % of the time, so a smaller picture would not help.", 100.0 - f.chip)); }
    else if f.in_step >= 70.0 && f.wait * 5.0 >= p.typical { out.push(format!("! {fps}. The game waits for the screen. Turn V-Sync off in its own settings: Winepress keeps the picture whole by itself.")); }
    else { out.push(format!("i {fps}. Neither the graphics chip ({:.0} %) nor the busiest thread ({:.0} %) was at its limit.", f.chip, f.thread)); }

    let (shapes, pixels) = f.costs.iter().fold((0.0, 0.0), |s, c| (s.0 + c.1, s.1 + c.2));
    let sum = shapes + pixels;
    if f.chip >= 88.0 && !limited && sum > 1.0 {
        if let Some(top) = f.costs.iter().max_by(|a, b| (a.1 + a.2).total_cmp(&(b.1 + b.2))) {
            let most = (top.1 + top.2) / sum;
            if most >= 0.15 {
                let what = if top.0.starts_with("computing") { "Computing (light, effects) is".to_string() } else if top.0.starts_with("copying") { "Copying is".into() } else {
                    let size = top.0.split_whitespace().next().unwrap_or("?");
                    format!("Drawing the {} at {size} is", if top.0.contains("D32") || top.0.contains("D16") || top.0.contains("D24") { if top.0.matches(',').count() >= 2 { "main scene" } else { "scene's depth or shadows" } } else { "effects" })
                };
                let side = if top.0.starts_with("comp") || top.0.starts_with("copy") { String::new() } else if top.1 > top.2 * 1.5 { ", mostly for its shapes. Fewer details in the distance and shorter shadows in the game's settings help there".into() } else if top.2 > top.1 * 1.5 { ", mostly for its pixels".into() } else { String::new() };
                out.push(format!("i {what} the dearest step, with {:.0} % of the chip's time{side}.", most * 100.0));
            }
        }
        // Only the pixels get fewer. What else shrinks with the picture would be a guess.
        if let (Some(s), true) = (f.smaller, f.drawn.0 > 0) {
            let ratio = (s.0 * s.1) as f64 / (f.drawn.0 * f.drawn.1) as f64;
            let gain = 1.0 / (1.0 - pixels / sum * (1.0 - ratio)) - 1.0;
            if (0.03..2.0).contains(&gain) { out.push(format!("i One picture size smaller, {}×{}, should give at least {:.0} FPS.", s.0, s.1, p.fps * (1.0 + gain))); }
        }
    }
    for (why, times, took) in &f.causes {
        if *took < 0.5 { continue; }
        out.push(match *why {
            "new shaders" => format!("i The picture stood still {times} × for new shaders, {took:.1} s in all. macOS keeps them, so the same places run without that next time."),
            "memory ran short" => format!("! Memory ran short {times} ×, and the picture stood still for {took:.1} s in all. Close other apps, or choose lower textures in the game."),
            "loading" => format!("i The game loaded {times} × while it stood still, {took:.1} s in all."),
            _ => format!("i The game itself paused {times} ×, {took:.1} s in all."),
        });
    }
    if p.hitches > 3 && p.slow > p.typical * 1.7 { out.push(format!("! The pace is uneven: one picture in ten takes {:.0} ms or longer instead of {:.0}.", p.slow, p.typical)); }
    if f.swap >= 2.0 { out.push(format!("! macOS moved {:.1} GB out of memory to the disk. Every app you close before playing makes the game smoother.", f.swap)); }
    if f.heat >= 2 { out.push("! Your Mac is hot and slows itself down. Give it air from below, or set a frame rate limit.".into()); }
    if f.low_power { out.push("! Low Power Mode is on, so everything runs much slower.".into()); }
    if let Some((made, late)) = f.boost {
        if made + late > 50 && late * 2 > made { out.push(format!("i Frame Boost: {late} of {} made pictures came too late to be shown, because the graphics chip was full.", made + late)); }
        else if made > 0 { out.push("+ Frame Boost works.".into()); }
    }
    if let Some((works, text)) = &f.upscaler { out.push(format!("{} {text}.", if *works { '+' } else { '!' })); }
    if p.hitches == 0 && p.slow < p.typical * 1.3 { out.push("+ The pace is even.".into()); }
    out
}

/// The names that Metal's picture formats go by.
pub fn format(f: usize) -> String {
    match f {
        0 => "-", 10 => "R8", 13 => "R8UI", 20 => "R16", 25 => "R16F", 30 => "RG8", 53 => "R32UI", 55 => "R32F", 60 => "RG16", 65 => "RG16F",
        70 => "RGBA8", 71 => "RGBA8s", 80 => "BGRA8", 81 => "BGRA8s", 90 => "RGB10A2", 92 => "RG11B10F", 93 => "RGB9E5", 94 => "BGR10A2", 105 => "RG32F",
        110 => "RGBA16", 115 => "RGBA16F", 125 => "RGBA32F", 250 => "D16", 252 => "D32F", 253 => "S8", 255 => "D24S8", 260 => "D32FS8",
        _ => return format!("#{f}"),
    }.into()
}

/// How busy each thread was: its name, and the share of one processor core.
pub fn threads(before: &[(u64, String, f64)], after: &[(u64, String, f64)], seconds: f64) -> Vec<String> {
    let mut busy: Vec<(f64, &str)> = after.iter().map(|(id, name, used)| {
        let was = before.iter().find(|b| b.0 == *id).map_or(0.0, |b| b.2);
        ((used - was) / seconds * 100.0, name.as_str())
    }).collect();
    busy.sort_by(|a, b| b.0.total_cmp(&a.0));
    let all: f64 = busy.iter().map(|b| b.0).sum();
    let mut out = vec![format!("{all:.0} % of one core in all, {} threads", after.len())];
    out.extend(busy.iter().take(10).filter(|b| b.0 >= 1.0).map(|(share, name)| format!("{share:5.0} %  {}", if name.is_empty() { "(no name)" } else { name })));
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn says_why_the_picture_stood_still() {
        assert_eq!(stalls(&[]), ["The picture never stood still."]);
        let s = |took, compiling, fetched, read| Stall { at: 1.0, took, shaders: 3, compiling, fetched, read };
        assert_eq!([s(1.0, 2.0, 900.0, 0.0), s(1.0, 0.1, 400.0, 50.0), s(0.3, 0.0, 20.0, 50.0), s(0.2, 0.0, 0.0, 0.0)].map(|s| s.cause()), ["new shaders", "memory ran short", "loading", "the game itself"]);
        let text = stalls(&vec![s(1.0, 2.0, 0.0, 0.0); 30]);
        assert_eq!(text.len(), 13);
        assert!(text[0].contains("30 times: 30 × new shaders (30.0 s)"), "{}", text[0]);
    }
    #[test]
    fn says_in_plain_words_what_it_found() {
        // Stray on an M1, as a player's report had it
        let all: Vec<Pass> = (0..10u64).flat_map(|frame| [("1440×900 RG11B10F, RGB10A2, BGRA8, D32FS8  load CCCL  store SSSS", 8.8e-3, 3.3e-3), ("computing", 10e-3, 0.0), ("1440×900 RGBA16F  load -  store S", 0.0, 17e-3)].map(|(w, a, b)| Pass { what: w.into(), frame, took: Some((a, b)) })).collect();
        let c = costs(&all);
        assert!(c.len() == 3 && c[0].0.starts_with("1440×900 RG11B10F") && c[1] == ("computing".into(), 10.0, 0.0), "{c:?}");
        let mut f = Facts { pace: Some(Pace { fps: 25.7, typical: 29.0, slow: 79.8, worst: 107.0, hitches: 10 }), chip: 101.0, chip_ms: 39.2, costs: c, thread: 79.0, wait: 0.75, in_step: 23.0, hz: 60.0,
            causes: vec![("loading", 5, 5.1), ("new shaders", 6, 3.9), ("the game itself", 1, 0.2)], swap: 4.8, boost: Some((1086, 1554)), upscaler: Some((true, "Upscaler on".into())), drawn: (1440, 900), smaller: Some((1280, 800)), ..Default::default() };
        let t = findings(&f).join("\n");
        for want in ["! 26 FPS. The graphics chip is the limit", "39 ms", "at least 29 FPS", "6 × for new shaders", "loaded 5 ×", "The pace is uneven", "moved 4.8 GB", "1554 of 2640", "+ Upscaler on."] { assert!(t.contains(want), "{want}\n{t}"); }
        assert!(!t.contains("game itself paused"), "{t}");
        (f.chip, f.thread, f.swap) = (40.0, 97.0, 0.0);
        assert!(findings(&f)[0].contains("idle 60 %"), "{}", findings(&f)[0]);
        (f.pace, f.boost, f.causes) = (Some(Pace { fps: 59.8, typical: 16.7, slow: 17.0, worst: 18.0, hitches: 0 }), None, vec![]);
        assert!(findings(&f).iter().all(|l| l.starts_with("+ ")), "{:?}", findings(&f));
        f.pace = None;
        assert!(findings(&f).len() == 1 && findings(&f)[0].starts_with("! "));
        // every line has its mark, whatever is missing
        assert!(findings(&Facts { pace: Some(Pace::default()), ..Default::default() }).iter().all(|l| l.starts_with(['!', '+', 'i'])));
    }
    #[test]
    fn sums_up_whole_frames_only() {
        let mut all = vec![];
        for frame in 1..=5u64 {
            for n in 0..3 {
                if (frame == 1 && n < 2) || (frame == 5 && n > 0) { continue; }
                all.push(Pass { what: if n == 0 { "shadow" } else { "light" }.into(), frame, took: Some((0.001, 0.002)) });
            }
        }
        // Every other one not timed: the same answer, from half as much knowledge.
        let mut half = all.clone();
        for p in half.iter_mut().filter(|p| p.frame % 2 == 0) { p.took = None; }
        assert!(passes(&half)[0].starts_with("3 passes in a frame, 3 of 9 timed, together 9.00 ms"), "{}", passes(&half)[0]);
        let text = passes(&all);
        assert!(text[0].starts_with("3 passes in a frame, 9 of 9 timed, together 9.00 ms"), "{}", text[0]);
        assert!(text[2].contains("1.0    1.000    2.000  shadow"), "{}", text[2]);
        assert!(text[3].contains("2.0    2.000    4.000  light"), "{}", text[3]);
        assert!(passes(&[]).is_empty());
        assert!(passes(&all[..1])[0].starts_with("1 passes"));
    }
    #[test]
    fn describes_frames_and_threads() {
        let mut t = vec![0.025; 200]; t[50] = 0.09;
        let s = frames(&t);
        assert!(s.contains("typical 25.0 ms") && s.contains("hitches 1"), "{s}");
        assert!(frames(&[]).contains("Too few"));
        let b = vec![(1, "game".to_string(), 10.0), (2, "engine".to_string(), 1.0)];
        let a = vec![(1, "game".to_string(), 18.0), (2, "engine".to_string(), 2.0), (3, String::new(), 0.5)];
        let l = threads(&b, &a, 10.0);
        assert_eq!(l[0], "95 % of one core in all, 3 threads");
        assert!(l[1].contains("80 %  game") && l[3].contains("(no name)"), "{l:?}");
        assert_eq!(format(115), "RGBA16F"); assert_eq!(format(999), "#999");
    }
}
