//! The menu inside the game: what it holds and how it reacts. Settings are the
//! same small files that the Winepress app uses, one per setting.
use std::path::{Path, PathBuf};

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Act { None, Close, Changed, Report, Compare, Stop, Restart, Quit }

#[derive(Clone, PartialEq, Debug)]
pub enum Row {
    Heading(&'static str),
    Setting { key: &'static str, label: &'static str, choices: Vec<(String, String)>, live: bool },
    Button { label: &'static str, act: Act },
}

/// Settings that take effect while the game runs.
#[derive(Clone, Copy, PartialEq, Debug, Default)]
pub struct Live { pub boost: bool, pub sharp: bool, pub raise: bool, pub limit: f64, pub fps: bool, pub quick: u8, pub free: bool }

const COMPARE: &str = "Compare engines here";

pub struct Menu {
    folder: PathBuf,
    pub title: String,
    pub rows: Vec<Row>,
    pub at: usize,
    /// A button that ends the game was pressed once.
    pub sure: bool,
    /// Settings changed since the start that need a restart.
    pub pending: bool,
    started: Vec<(&'static str, String)>,
}

fn read(folder: &Path, key: &str) -> String {
    std::fs::read_to_string(folder.join(key)).map(|s| s.trim().to_string()).unwrap_or_default()
}

pub fn live(folder: &Path) -> Live {
    Live {
        // "early" was a second way, up to 1.4
        boost: matches!(read(folder, "boost").as_str(), "on" | "early"),
        sharp: read(folder, "sharp") == "on",
        raise: !matches!(read(folder, "hdr").as_str(), "off" | "game"),
        limit: read(folder, "limit").parse().unwrap_or(0.0),
        fps: read(folder, "fps") == "on",
        quick: match read(folder, "quick").as_str() { "off" => 0, "max" => 2, _ => 1 },
        free: read(folder, "sync") == "off",
    }
}

/// The sizes that the screen can take, as "normal=1440x900 1680x1050=1680x1050". One that
/// is set but not among them comes from another screen, and stays.
fn sizes(list: &str, set: &str) -> Vec<(String, String)> {
    let mut out: Vec<(String, String)> = list.split_whitespace().filter_map(|s| s.split_once('=')).map(|(name, size)| (name.into(), size.replace('x', "×"))).collect();
    if out.is_empty() { out = choices(&[("fastest", "Smallest"), ("faster", "Smaller"), ("normal", "As the screen"), ("native", "Every pixel")]); }
    if !set.is_empty() && !out.iter().any(|s| s.0 == set) { out.push((set.into(), set.replace('x', "×"))); }
    out
}
/// What a setting is that was never touched.
fn usual(choices: &[(String, String)]) -> usize { choices.iter().position(|c| c.0 == "normal").unwrap_or(0) }

fn choices(list: &[(&str, &str)]) -> Vec<(String, String)> {
    list.iter().map(|(v, l)| (v.to_string(), l.to_string())).collect()
}

impl Menu {
    /// `modes` lists the translators this Mac can use, `sizes` those of the screen, and
    /// `versus` the engines that can be compared with this game.
    pub fn new(folder: PathBuf, modes: &str, screen: &str, versus: &str) -> Menu {
        let on_off = || choices(&[("off", "Off"), ("on", "On")]);
        let mut rows = vec![
            Row::Button { label: "Resume", act: Act::Close },
            Row::Heading("Right now"),
            Row::Setting { key: "limit", label: "Frame rate limit", choices: choices(&[("0", "Off"), ("30", "30"), ("40", "40"), ("60", "60"), ("90", "90"), ("120", "120")]), live: true },
            Row::Setting { key: "sync", label: "Wait for the screen", choices: choices(&[("on", "On"), ("off", "Off, may tear")]), live: true },
            Row::Setting { key: "fps", label: "Show frame rate", choices: on_off(), live: true },
            Row::Setting { key: "button", label: "Menu button", choices: choices(&[("on", "Always"), ("auto", "With the pointer"), ("off", "Hidden")]), live: true },
            Row::Heading("After a restart"),
            Row::Setting { key: "speed", label: "Picture size", choices: sizes(screen, &read(&folder, "speed")), live: false },
            Row::Setting { key: "quick", label: "Quick response", choices: choices(&[("on", "Automatic"), ("max", "Most"), ("off", "Off")]), live: false },
            Row::Setting { key: "smooth", label: "Smooth loading", choices: choices(&[("on", "On"), ("off", "Off")]), live: false },
            Row::Setting { key: "lean", label: "Lean drawing (trial)", choices: on_off(), live: false },
        ];
        let mut list = vec![("auto".to_string(), "Automatic".to_string())];
        for (mode, name) in [("d3dmetal", "Apple D3DMetal"), ("dxmt", "Winepress engine"), ("dxvk", "DXVK"), ("d9vk", "D9VK"), ("wined3d", "WineD3D")] {
            if modes.split(' ').any(|m| m == mode) { list.push((mode.into(), name.into())); }
        }
        rows.push(Row::Setting { key: "mode", label: "Graphics", choices: list, live: false });
        if versus.split_whitespace().count() > 1 { rows.push(Row::Button { label: COMPARE, act: Act::Compare }); }
        rows.push(Row::Heading("Smoother and sharper"));
        rows.push(Row::Setting { key: "boost", label: "Frame Boost", choices: on_off(), live: true });
        rows.push(Row::Setting { key: "sharp", label: "Winepress upscaler", choices: on_off(), live: true });
        rows.push(Row::Setting { key: "hdr", label: "HDR", choices: choices(&[("on", "Automatic"), ("game", "Only the game's own"), ("off", "Off")]), live: true });
        rows.push(Row::Heading(""));
        rows.push(Row::Button { label: "Take a report", act: Act::Report });
        rows.push(Row::Button { label: "Restart game", act: Act::Restart });
        rows.push(Row::Button { label: "Quit game", act: Act::Quit });
        let started = rows.iter().filter_map(|r| match r {
            Row::Setting { key, live: false, .. } => Some((*key, read(&folder, key))),
            _ => None,
        }).collect();
        let name = read(&folder, "name");
        Menu { title: if name.is_empty() { "Winepress".into() } else { name }, folder, rows, at: 0, sure: false, pending: false, started }
    }

    /// Which of a setting's choices is chosen; the first one is the default.
    pub fn chosen(&self, row: usize) -> usize {
        let Row::Setting { key, choices, .. } = &self.rows[row] else { return 0 };
        let value = read(&self.folder, key);
        choices.iter().position(|(v, _)| *v == value).unwrap_or_else(|| usual(choices))
    }

    /// The game runs with the second engine of a comparison, which takes the first place.
    pub fn comparing(&mut self, on: bool) {
        let was = matches!(self.rows[0], Row::Button { act: Act::Compare, .. });
        if on == was { return; }
        if on {
            self.rows.retain(|r| !matches!(r, Row::Button { act: Act::Compare, .. }));
            self.rows.splice(0..0, [Row::Button { label: "Measure here", act: Act::Compare }, Row::Button { label: "Stop comparing", act: Act::Stop }]);
        } else {
            self.rows.drain(..2);
            let at = self.rows.iter().position(|r| matches!(r, Row::Setting { key: "mode", .. })).map_or(self.rows.len(), |i| i + 1);
            self.rows.insert(at, Row::Button { label: COMPARE, act: Act::Compare });
        }
    }
    /// What the last comparison found, or what one takes.
    pub fn compared(&self) -> String {
        let text = read(&self.folder, "versus.result");
        let mut w = text.splitn(3, ' ');
        match (w.next(), w.next()) {
            (Some(mode), Some(by)) if by != "0" => format!("{} +{by} %", crate::versus::name(mode)),
            (Some(_), Some(_)) => "no difference".into(),
            _ => "one restart, 10 s each".into(),
        }
    }
    /// What a button asks before it ends the game.
    pub fn question(act: Act) -> &'static str { if act == Act::Compare { "It restarts once. Save first, then press again" } else { "Unsaved progress is lost. Press again" } }

    pub fn opened(&mut self) { self.at = 0; self.sure = false; }

    pub fn point(&mut self, row: usize) {
        if row != self.at && !matches!(self.rows[row], Row::Heading(_)) { self.at = row; self.sure = false; }
    }

    pub fn step(&mut self, by: isize) {
        let n = self.rows.len() as isize;
        let mut to = self.at as isize;
        loop {
            to = (to + by).rem_euclid(n);
            if !matches!(self.rows[to as usize], Row::Heading(_)) { break; }
        }
        self.point(to as usize);
    }

    /// Return, a click, or the left and right arrows (`by`).
    pub fn press(&mut self, by: isize, arrow: bool) -> Act {
        match self.rows[self.at].clone() {
            Row::Setting { key, choices, .. } => {
                let to = (self.chosen(self.at) as isize + by).rem_euclid(choices.len() as isize) as usize;
                if std::fs::write(self.folder.join(key), &choices[to].0).is_err() { return Act::None; }
                let same = |k: &str, a: &str, b: &str| a == b || (a.is_empty() && self.first(k) == b);
                self.pending = self.started.iter().any(|(k, v)| !same(k, v, &read(&self.folder, k)));
                Act::Changed
            }
            Row::Button { act, .. } if !arrow => {
                // Ending the game loses what was not saved, so that takes two presses.
                let second = matches!(self.rows[0], Row::Button { act: Act::Compare, .. });
                if matches!(act, Act::Report | Act::Stop) || (act == Act::Compare && second) { return act; }
                if act != Act::Close && !self.sure { self.sure = true; return Act::None; }
                if matches!(act, Act::Quit | Act::Restart) {
                    let _ = std::fs::write(self.folder.join("request"), if act == Act::Quit { "quit" } else { "restart" });
                }
                act
            }
            _ => Act::None,
        }
    }

    fn first(&self, wanted: &str) -> &str {
        self.rows.iter().find_map(|r| match r {
            Row::Setting { key, choices, .. } if *key == wanted => Some(choices[usual(choices)].0.as_str()),
            _ => None,
        }).unwrap_or("")
    }
}

/// What holds the frame rate down, in words. `load` is what Winepress measures
/// while the game runs: how busy the graphics chip is, in percent, how much of one
/// processor core the game uses, and the gigabytes moved out of a full memory.
pub fn advice(load: &str, game: f64, hz: f64, limit: f64, w: Option<crate::pace::Waited>) -> &'static str {
    let mut n = load.split_whitespace().map(|w| w.parse::<f64>().ok());
    let (Some(Some(gpu)), cpu, swap) = (n.next(), n.next().flatten().unwrap_or(0.0), n.next().flatten().unwrap_or(0.0)) else { return "" };
    if game < 5.0 { return ""; }
    if limit > 0.0 && game > limit * 0.93 { return "Held by the frame rate limit."; }
    if game > hz * 0.95 { return "The game keeps up with the screen."; }
    if swap > 4.0 { return "Memory is full. Closing other apps helps most."; }
    if gpu >= 88.0 { return "The graphics chip is the limit. A smaller picture helps."; }
    if let Some(w) = w.filter(|w| w.in_step >= 70.0 && cpu < 90.0) {
        if w.wait * 5.0 >= w.frame { return "The game waits for the screen. Turn off waiting for the screen below."; }
        return "The game holds itself to this speed. Look for a limit in its own settings.";
    }
    if cpu >= 85.0 && gpu < 75.0 { return "The processor is the limit. Frame Boost helps."; }
    ""
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn says_what_the_limit_is() {
        assert!(advice("97 180 0.5", 31.0, 60.0, 0.0, None).contains("graphics chip"));
        assert!(advice("52 240 0.5", 31.0, 60.0, 0.0, None).contains("processor"));
        assert!(advice("97 180 6.5", 31.0, 60.0, 0.0, None).contains("Memory"));
        assert!(advice("60 240 0.5", 29.5, 60.0, 30.0, None).contains("limit"));
        assert!(advice("60 240 0.5", 59.5, 60.0, 0.0, None).contains("keeps up"));
        let w = |wait| Some(crate::pace::Waited { frame: 1.0 / 30.0, wait, in_step: 95.0 });
        assert!(advice("45 60 0.5", 30.0, 60.0, 0.0, w(0.015)).contains("waits for the screen"));
        assert!(advice("45 60 0.5", 30.0, 60.0, 0.0, w(0.001)).contains("holds itself"));
        assert!(advice("97 60 0.5", 30.0, 60.0, 0.0, w(0.015)).contains("graphics chip"));
        for odd in ["", "x", "80"] { assert_eq!(advice(odd, 31.0, 60.0, 0.0, None), ""); }
    }
    fn folder(name: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!("winepress-menu-{}-{name}", std::process::id()));
        std::fs::create_dir_all(&d).unwrap();
        d
    }
    fn go(m: &mut Menu, wanted: &str) {
        m.at = m.rows.iter().position(|r| matches!(r, Row::Setting { key, .. } if *key == wanted)).unwrap();
    }

    #[test]
    fn changes_settings_and_asks_before_quitting() {
        let d = folder("a");
        std::fs::write(d.join("name"), "Some Game").unwrap();
        let mut m = Menu::new(d.clone(), "d3dmetal dxmt wined3d", "fastest=1024x640 faster=1280x800 normal=1440x900 1680x1050=1680x1050 native=2880x1800", "dxmt d3dmetal");
        assert_eq!(m.title, "Some Game");
        let plain = Live { quick: 1, raise: true, ..Live::default() };
        assert_eq!(live(&d), plain);
        go(&mut m, "boost"); assert_eq!(m.press(1, false), Act::Changed);
        go(&mut m, "limit"); m.press(-1, true);
        assert_eq!(live(&d), Live { boost: true, limit: 120.0, ..plain });
        assert!(!m.pending);
        go(&mut m, "mode"); m.press(1, true);
        assert_eq!(std::fs::read_to_string(d.join("mode")).unwrap(), "d3dmetal");
        assert!(m.pending);
        m.press(-1, true);
        assert!(!m.pending, "back to where it started");
        go(&mut m, "speed"); assert_eq!(m.chosen(m.at), 2, "the screen as it is");
        m.press(1, false);
        assert_eq!(std::fs::read_to_string(d.join("speed")).unwrap(), "1680x1050"); assert!(m.pending);
        m.press(-1, true); assert!(!m.pending);
        // Comparing: asks first, and then takes the first place.
        m.at = m.rows.iter().position(|r| matches!(r, Row::Button { act: Act::Compare, .. })).unwrap();
        assert_eq!((m.press(1, false), m.sure), (Act::None, true)); assert_eq!(m.press(1, false), Act::Compare);
        assert!(!d.join("request").exists(), "that comes after measuring");
        let rows = m.rows.clone();
        m.comparing(true); m.comparing(true); m.opened();
        assert_eq!((m.press(1, false), m.rows.len()), (Act::Compare, rows.len() + 1));
        m.step(1); assert_eq!(m.press(1, false), Act::Stop);
        m.comparing(false); m.comparing(false); assert_eq!(m.rows, rows);
        assert!(m.compared().contains("10 s")); std::fs::write(d.join("versus.result"), "dxmt 18 Winepress engine is faster\n").unwrap();
        assert_eq!(m.compared(), "Winepress engine +18 %");
        m.at = m.rows.iter().position(|r| matches!(r, Row::Button { act: Act::Report, .. })).unwrap();
        assert_eq!(m.press(1, true), Act::None);
        assert_eq!(m.press(1, false), Act::Report, "at once: nothing is lost");
        assert!(!d.join("request").exists());
        m.opened(); m.step(-1);
        assert_eq!(m.press(1, true), Act::None);
        assert_eq!(m.press(1, false), Act::None);
        assert!(m.sure && !d.join("request").exists());
        m.step(-1); assert!(!m.sure); m.step(1);
        m.press(1, false);
        assert_eq!(m.press(1, false), Act::Quit);
        assert_eq!(std::fs::read_to_string(d.join("request")).unwrap(), "quit");
        std::fs::remove_dir_all(d).unwrap();
    }

    #[test]
    fn steps_over_headings() {
        let d = folder("b");
        std::fs::write(d.join("speed"), "1728x1117").unwrap();
        let mut m = Menu::new(d.clone(), "dxmt", "normal=1440x900", "dxmt");
        assert!(!m.rows.iter().any(|r| matches!(r, Row::Button { act: Act::Compare, .. })), "nothing to compare with");
        go(&mut m, "speed"); assert_eq!(m.chosen(m.at), 1, "a size of another screen stays");
        for by in [1, -1] { for _ in 0..40 { m.step(by); assert!(!matches!(m.rows[m.at], Row::Heading(_))); } }
        std::fs::remove_dir_all(d).unwrap();
    }
}
