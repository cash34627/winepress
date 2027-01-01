//! Which engine is better for this game, measured in the game itself: the same place,
//! some seconds each, one restart in between. Two engines can only be told apart where
//! both draw the same thing, so what whole sessions reached says little.

/// What one engine did in those seconds. Milliseconds a frame.
#[derive(Clone, Debug, PartialEq, Default)]
pub struct Run {
    pub mode: String,
    /// From one picture to the next; 0 if the game did not run with this engine.
    pub frame: f64,
    /// How long the graphics chip, and the game's busiest thread, worked on each.
    pub chip: f64, pub thread: f64,
    /// The slowest hundredth.
    pub slow: f64,
    /// How far `frame` may be off, as the seconds differed among each other.
    pub doubt: f64,
}

pub fn name(mode: &str) -> &'static str {
    match mode { "d3dmetal" => "Apple D3DMetal", "dxmt" => "Winepress engine", "dxvk" => "DXVK", "d9vk" => "D9VK", _ => "WineD3D" }
}

impl Run {
    /// `times`: seconds from picture to picture. `chip` and `thread`: seconds of work in all.
    pub fn new(mode: &str, times: &[f64], chip: f64, thread: f64) -> Option<Run> {
        if times.len() < 40 { return None; }
        let n = times.len() as f64;
        // Each part's own mean, and how much those differ. One hitch must not decide.
        let parts: Vec<f64> = times.chunks(times.len().div_ceil(8)).map(|c| {
            let mut c = c.to_vec();
            c.sort_by(f64::total_cmp);
            let keep = &c[..(c.len() * 19).div_ceil(20)];
            keep.iter().sum::<f64>() / keep.len() as f64 * 1e3
        }).collect();
        let mean = parts.iter().sum::<f64>() / parts.len() as f64;
        let apart = parts.iter().map(|p| (p - mean).powi(2)).sum::<f64>() / (parts.len() - 1) as f64;
        let mut sorted = times.to_vec();
        sorted.sort_by(f64::total_cmp);
        Some(Run { mode: mode.into(), frame: mean, chip: chip / n * 1e3, thread: thread / n * 1e3, slow: sorted[(times.len() * 99 / 100).min(times.len() - 1)] * 1e3, doubt: (apart / parts.len() as f64).sqrt() })
    }
    pub fn line(&self) -> String { format!("{} {:.3} {:.3} {:.3} {:.3} {:.3}", self.mode, self.frame, self.chip, self.thread, self.slow, self.doubt) }
    fn read(line: &str) -> Option<Run> {
        let mut w = line.split(' ');
        let mode = w.next()?.to_string();
        let n: Vec<f64> = w.map(|n| n.parse().ok().filter(|n: &f64| n.is_finite() && *n >= 0.0)).collect::<Option<_>>()?;
        let [frame, chip, thread, slow, doubt] = n[..] else { return None };
        Some(Run { mode, frame, chip, thread, slow, doubt })
    }
    /// The longer of the two works decides how fast it could be.
    fn work(&self) -> f64 { self.chip.max(self.thread) }
    /// It had time left, so something else set the pace: the screen, or a limit of the game's.
    fn held(&self) -> bool { self.work() > 0.0 && self.work() < self.frame * 0.9 }
}

/// The runs in a file, the last one of each engine.
pub fn read(text: &str) -> Vec<Run> {
    let mut out: Vec<Run> = vec![];
    for r in text.lines().filter_map(Run::read) { out.retain(|o| o.mode != r.mode); out.push(r); }
    out
}

/// The engine that has not had its turn.
pub fn next<'a>(engines: &'a str, runs: &[Run]) -> Option<&'a str> { engines.split(' ').find(|e| !e.is_empty() && !runs.iter().any(|r| r.mode == *e)) }

#[derive(Clone, Debug, PartialEq)]
pub struct Verdict {
    pub winner: String,
    /// By how many percent more pictures; 0 if the two are as good as the same.
    pub by: f64,
    pub short: String,
    pub text: String,
}

pub fn judge(runs: &[Run]) -> Option<Verdict> {
    let (mut ran, failed): (Vec<&Run>, Vec<&Run>) = runs.iter().partition(|r| r.frame > 0.0);
    if let ([one], false) = (&ran[..], failed.is_empty()) {
        return Some(Verdict { winner: one.mode.clone(), by: 0.0, short: name(&one.mode).into(), text: format!("{} did not run this game. {} stays on.", name(&failed[0].mode), name(&one.mode)) });
    }
    if ran.len() < 2 { return None; }
    // Where the pace came from outside, and was the same for both, the time left tells.
    let same_pace = ran.iter().all(|r| r.held() && (r.frame / ran[0].frame - 1.0).abs() < 0.04);
    let took = |r: &Run| if same_pace { r.work() } else { r.frame };
    ran.sort_by(|a, b| took(a).total_cmp(&took(b)));
    let (best, other) = (ran[0], ran[1]);
    let gain = took(other) / took(best) - 1.0;
    let doubt = if same_pace { 0.0 } else { 2.0 * (best.doubt.powi(2) + other.doubt.powi(2)).sqrt() / best.frame };
    let (a, b) = (name(&best.mode), name(&other.mode));
    let fps = |r: &Run| 1e3 / r.frame;
    if gain < doubt.max(0.03) {
        // As fast as each other: the one that runs smoother, and else the one measured first.
        let first = ran.iter().find(|r| r.mode == runs[0].mode).copied().unwrap_or(best);
        let smooth = if best.slow * 1.25 < other.slow { best } else if other.slow * 1.25 < best.slow { other } else { first };
        return Some(Verdict { winner: smooth.mode.clone(), by: 0.0, short: "No difference".into(), text: format!("No real difference: {a} {:.0} FPS, {b} {:.0} FPS. {} stays on.", fps(best), fps(other), name(&smooth.mode)) });
    }
    let by = gain * 100.0;
    let how = if same_pace { format!("needs {:.1} ms a picture, {b} {:.1} ms", took(best), took(other)) } else { format!("{:.0} FPS, {b} {:.0} FPS", fps(best), fps(other)) };
    Some(Verdict { winner: best.mode.clone(), by, short: format!("{a} +{by:.0} %"), text: format!("{a} is {by:.0} % faster here: {how}.") })
}

#[cfg(test)]
mod tests {
    use super::*;
    fn run(mode: &str, frame: f64, chip: f64, thread: f64, slow: f64) -> Run { Run { mode: mode.into(), frame, chip, thread, slow, doubt: 0.1 } }

    #[test]
    fn measures_and_survives_the_file() {
        let mut times: Vec<f64> = (0..400).map(|i| 0.025 + 0.001 * ((i % 5) as f64 - 2.0)).collect();
        times[77] = 0.4; // a hitch
        let r = Run::new("dxmt", &times, 9.0, 5.0).unwrap();
        assert!((r.frame - 24.9).abs() < 0.3, "{r:?}"); assert!((r.chip - 22.5).abs() < 0.01 && r.doubt < 0.1, "{r:?}");
        let back = read(&format!("{}\njunk\ndxmt nan 1 1 1 1\n", r.line()));
        assert_eq!((back.len(), back[0].mode.as_str()), (1, "dxmt")); assert!((back[0].frame - r.frame).abs() < 0.001);
        assert!(Run::new("dxmt", &times[..30], 1.0, 1.0).is_none());
        assert_eq!(next("dxmt d3dmetal", &back), Some("d3dmetal"));
        assert_eq!(next("dxmt", &back), None); assert_eq!(next("", &[]), None);
        assert_eq!(read(&format!("{}\n{}\n", r.line(), run("dxmt", 9.0, 1.0, 1.0, 1.0).line()))[0].frame, 9.0, "the last one counts");
    }

    #[test]
    fn finds_the_better_engine() {
        // The chip is the limit for both.
        let v = judge(&[run("d3dmetal", 27.0, 26.0, 9.0, 31.0), run("dxmt", 24.0, 23.2, 7.0, 28.0)]).unwrap();
        assert_eq!(v.winner, "dxmt"); assert!((v.by - 12.5).abs() < 0.1); assert!(v.text.contains("42 FPS") && v.text.contains("37 FPS"), "{}", v.text);
        // Both keep up with the screen: the one with more time left.
        let v = judge(&[run("dxmt", 16.7, 9.0, 5.0, 18.0), run("d3dmetal", 16.7, 12.0, 8.0, 18.0)]).unwrap();
        assert_eq!(v.winner, "dxmt"); assert!((v.by - 33.3).abs() < 0.1 && v.text.contains("9.0 ms"), "{}", v.text);
        // One waits for the screen, the other cannot keep up.
        assert_eq!(judge(&[run("dxmt", 16.7, 10.0, 5.0, 18.0), run("d3dmetal", 20.0, 19.5, 8.0, 24.0)]).unwrap().winner, "dxmt");
        // Too close: the first one stays, unless the other is clearly smoother.
        let v = judge(&[run("d3dmetal", 24.3, 24.0, 9.0, 27.0), run("dxmt", 24.0, 23.5, 9.0, 27.0)]).unwrap();
        assert_eq!((v.winner.as_str(), v.by), ("d3dmetal", 0.0));
        assert_eq!(judge(&[run("d3dmetal", 24.3, 24.0, 9.0, 40.0), run("dxmt", 24.0, 23.5, 9.0, 27.0)]).unwrap().winner, "dxmt");
        // Seconds that differ a lot prove nothing.
        let shaky = |m, f| Run { doubt: 1.2, ..run(m, f, f, 5.0, 30.0) };
        assert_eq!(judge(&[shaky("d3dmetal", 26.0), shaky("dxmt", 24.0)]).unwrap().by, 0.0);
        // One of them does not run the game.
        let v = judge(&[run("dxmt", 24.0, 23.0, 9.0, 27.0), run("d3dmetal", 0.0, 0.0, 0.0, 0.0)]).unwrap();
        assert!(v.winner == "dxmt" && v.text.contains("did not run"));
        assert!(judge(&[run("dxmt", 24.0, 23.0, 9.0, 27.0)]).is_none() && judge(&[]).is_none());
    }
}
