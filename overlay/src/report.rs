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

/// Frame times, sorted out: typical, the slow tenth, the slowest hundredth, and hitches.
pub fn frames(times: &[f64]) -> String {
    if times.len() < 10 { return "Too few frames to tell.".into(); }
    let mut sorted = times.to_vec();
    sorted.sort_by(f64::total_cmp);
    let at = |share: f64| sorted[((sorted.len() - 1) as f64 * share).round() as usize] * 1e3;
    let mean = sorted.iter().sum::<f64>() / sorted.len() as f64;
    let hitches = times.windows(2).filter(|w| w[1] > w[0] * 2.0 && w[1] > mean * 2.0).count();
    format!("{:.1} FPS over {} frames. Frame time: typical {:.1} ms, slow tenth {:.1} ms, slowest hundredth {:.1} ms, hitches {hitches}", 1.0 / mean, times.len(), at(0.5), at(0.9), at(0.99))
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
/// What made the picture stand still, most often first, and the longest cases.
pub fn stalls(all: &[Stall]) -> Vec<String> {
    if all.is_empty() { return vec!["The picture never stood still.".into()]; }
    let mut causes: Vec<(&str, usize, f64)> = vec![];
    for s in all {
        match causes.iter_mut().find(|c| c.0 == s.cause()) { Some(c) => { c.1 += 1; c.2 += s.took; } None => causes.push((s.cause(), 1, s.took)) }
    }
    causes.sort_by(|a, b| b.2.total_cmp(&a.2));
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
