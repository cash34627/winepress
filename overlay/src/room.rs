//! When making HDR is worth its cost. A Mac's screen only shows more than plain white
//! while something asks for it and its brightness is not turned all the way up.

pub struct Room { on: bool, since: f64 }

impl Default for Room { fn default() -> Self { Room { on: true, since: f64::NAN } } }

impl Room {
    /// `light` is how many times plain white the screen can show now, `best` what it ever can.
    pub fn step(&mut self, now: f64, light: f64, best: f64) -> bool {
        if best <= 1.05 { *self = Room::default(); return false; }
        // macOS takes a moment to make room, and lets it go and come back in steps.
        let (other, after) = if self.on { (light < 1.06, 4.0) } else { (light > 1.12, 0.5) };
        if !other || self.since.is_nan() { self.since = now; }
        if other && now - self.since >= after { self.on = !self.on; self.since = now; }
        self.on
    }
}

/// What the menu says about it. `kind` is 0 for plain colors, 1 for the game's own HDR, 2 for ours.
pub fn text(kind: u32, wanted: bool, light: f64, best: f64) -> String {
    let now = format!("up to {light:.1} times white");
    match kind {
        _ if (kind > 0 || wanted) && best <= 1.05 => "This screen has no HDR".into(),
        0 if !wanted => String::new(),
        _ if light < 1.06 => "HDR waits: turn the screen's brightness down a little".into(),
        1 => format!("The game's own HDR, {now}"),
        2 => format!("HDR made by Winepress, {now}"),
        _ => "HDR starts in a moment".into(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn rests_without_room_and_comes_back() {
        let mut r = Room::default();
        assert!(!r.step(0.0, 1.0, 1.0), "a screen without HDR");
        let mut at = 0.0; let mut go = |r: &mut Room, seconds: f64, light: f64| { let mut on = false; for _ in 0..(seconds * 10.0) as u32 { at += 0.1; on = r.step(at, light, 2.0); } on };
        assert!(go(&mut r, 3.0, 1.0), "macOS gets time to make room");
        assert!(!go(&mut r, 2.0, 1.0));
        assert!(!go(&mut r, 9.0, 1.08), "a flicker is not enough");
        assert!(go(&mut r, 1.0, 1.4));
        assert!(go(&mut r, 3.0, 1.0)); assert!(go(&mut r, 0.5, 1.3)); assert!(go(&mut r, 3.0, 1.0), "the time starts anew");
        assert!(!go(&mut r, 2.0, 1.0));
    }
    #[test]
    fn says_what_to_do() {
        assert!(text(2, true, 1.0, 2.0).contains("brightness")); assert!(text(0, true, 1.0, 2.0).contains("brightness"));
        assert_eq!(text(2, true, 1.62, 2.0), "HDR made by Winepress, up to 1.6 times white");
        assert!(text(1, false, 1.5, 2.0).starts_with("The game's own")); assert_eq!(text(0, false, 1.0, 2.0), "");
        assert!(text(0, true, 1.0, 1.0).contains("no HDR"));
    }
}
