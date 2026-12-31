//! The small round button at the edge of the picture that opens the menu. It can be
//! dragged along the edges, and it only takes clicks while the game shows a
//! pointer, so that it never gets between the player and the game.

pub const SIZE: f64 = 40.0;
const MARGIN: f64 = 10.0;
/// Moving further than this with the button held down drags it instead.
const SLACK: f64 = 5.0;

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Side { Left, Right }
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Show { Always, WithPointer, Never }
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Done { Nothing, Clicked, Moved }

pub fn show(setting: &str) -> Show {
    match setting.trim() { "off" => Show::Never, "auto" => Show::WithPointer, _ => Show::Always }
}

#[derive(Clone, Copy, PartialEq, Debug)]
struct Grab { from: (f64, f64), at: (f64, f64), moved: bool }

#[derive(Clone, Debug, PartialEq)]
pub struct Button { pub side: Side, /// How far down, from 0 to 1.
    pub down: f64, pub over: bool, grab: Option<Grab> }

impl Default for Button {
    // Halfway down the right edge, where hardly any game puts anything.
    fn default() -> Button { Button { side: Side::Right, down: 0.5, over: false, grab: None } }
}

impl Button {
    pub fn read(text: &str) -> Button {
        let mut words = text.split_whitespace();
        let mut b = Button::default();
        match words.next() { Some("left") => b.side = Side::Left, Some("right") => {} _ => return b }
        if let Some(d) = words.next().and_then(|w| w.parse::<f64>().ok()).filter(|d| (0.0..=1.0).contains(d)) { b.down = d; }
        b
    }
    pub fn text(&self) -> String { format!("{} {:.3}", if self.side == Side::Left { "left" } else { "right" }, self.down) }

    /// Its top left corner in a picture of this size, when it is `wide`.
    pub fn place(&self, wide: f64, w: f64, h: f64) -> (f64, f64) {
        if let Some(g) = self.grab.filter(|g| g.moved) { return (g.at.0 - wide / 2.0, g.at.1 - SIZE / 2.0); }
        let x = if self.side == Side::Left { MARGIN } else { w - MARGIN - wide };
        (x, MARGIN + self.down * (h - SIZE - 2.0 * MARGIN).max(0.0))
    }
    fn hit(&self, p: (f64, f64), wide: f64, w: f64, h: f64) -> bool {
        let (x, y) = self.place(wide, w, h);
        (x - 2.0..x + wide + 2.0).contains(&p.0) && (y - 2.0..y + SIZE + 2.0).contains(&p.1)
    }
    pub fn held(&self) -> bool { self.grab.is_some() }
    pub fn dragged(&self) -> bool { self.grab.is_some_and(|g| g.moved) }

    /// True if the press was meant for the button.
    pub fn press(&mut self, p: (f64, f64), wide: f64, w: f64, h: f64) -> bool {
        if !self.hit(p, wide, w, h) { return false; }
        self.grab = Some(Grab { from: p, at: p, moved: false });
        true
    }
    /// The pointer moved. True if that was dragging, which the game must not see.
    pub fn moved(&mut self, p: (f64, f64), wide: f64, w: f64, h: f64) -> bool {
        if let Some(g) = self.grab.as_mut() {
            g.at = (p.0.clamp(0.0, w), p.1.clamp(0.0, h));
            g.moved |= (p.0 - g.from.0).hypot(p.1 - g.from.1) > SLACK;
            return true;
        }
        self.over = self.hit(p, wide, w, h);
        false
    }
    pub fn release(&mut self, w: f64, h: f64) -> Done {
        let Some(g) = self.grab.take() else { return Done::Nothing };
        if !g.moved { return Done::Clicked; }
        self.side = if g.at.0 < w / 2.0 { Side::Left } else { Side::Right };
        self.down = ((g.at.1 - SIZE / 2.0 - MARGIN) / (h - SIZE - 2.0 * MARGIN).max(1.0)).clamp(0.0, 1.0);
        Done::Moved
    }
    pub fn forget(&mut self) { self.grab = None; self.over = false; }
}

#[cfg(test)]
mod tests {
    use super::*;
    const W: f64 = 1440.0; const H: f64 = 900.0;

    #[test]
    fn a_click_is_a_click_and_a_miss_is_the_games() {
        let mut b = Button::default();
        assert!(!b.press((700.0, 450.0), SIZE, W, H));
        assert_eq!(b.release(W, H), Done::Nothing);
        assert!(b.press((1410.0, 450.0), SIZE, W, H) && b.held());
        assert!(b.moved((1412.0, 452.0), SIZE, W, H));
        assert_eq!(b.release(W, H), Done::Clicked);
        assert_eq!(b, Button::default());
    }
    #[test]
    fn dragging_snaps_to_the_nearer_edge_and_is_remembered() {
        let mut b = Button::default();
        b.press((1410.0, 450.0), SIZE, W, H);
        assert!(b.moved((300.0, 5000.0), SIZE, W, H) && b.dragged());
        assert_eq!(b.release(W, H), Done::Moved);
        assert_eq!((b.side, b.down), (Side::Left, 1.0));
        assert_eq!(b.place(SIZE, W, H), (10.0, 850.0));
        assert_eq!(Button::read(&b.text()), Button { over: false, ..b.clone() });
        assert_eq!(b.place(SIZE, 1024.0, 640.0), (10.0, 590.0), "also in another resolution");
    }
    #[test]
    fn copes_with_odd_files_and_tiny_windows() {
        for odd in ["", "up 3", "right", "right x", "right 7", "right -1", "right NaN"] { assert_eq!(Button::read(odd), Button::default(), "{odd}"); }
        let (x, y) = Button::default().place(SIZE, 50.0, 20.0);
        assert!(x.is_finite() && y.is_finite());
        assert_eq!((show(""), show("on"), show("auto\n"), show("off")), (Show::Always, Show::Always, Show::WithPointer, Show::Never));
    }
    #[test]
    fn notices_the_pointer_without_taking_it() {
        let mut b = Button::default();
        assert!(!b.moved((1410.0, 450.0), SIZE, W, H)); assert!(b.over);
        assert!(!b.moved((10.0, 450.0), SIZE, W, H)); assert!(!b.over);
    }
}
