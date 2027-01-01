//! Draws the menu and the frame rate, pixel by pixel, so that it looks the same
//! everywhere and needs nothing from the game.
use crate::menu::{Act, Menu, Row};
use fontdue::Font;

pub struct Canvas { pub w: usize, pub h: usize, pub data: Vec<u8>, scale: f32 }
type Color = [u8; 4];
// The grays and accents that macOS uses in its dark appearance.
const PANEL: Color = [32, 32, 35, 236];
const EDGE: Color = [255, 255, 255, 40];
const CARD: Color = [255, 255, 255, 16];
const LINE: Color = [255, 255, 255, 20];
const INK: Color = [255, 255, 255, 235];
const DIM: Color = [235, 235, 245, 140];
const ACCENT: Color = [10, 132, 255, 255];
const GREEN: Color = [48, 209, 88, 255];
const AMBER: Color = [255, 159, 10, 255];
const GREY: Color = [255, 255, 255, 48];
const WHITE: Color = [255, 255, 255, 255];

pub const WIDTH: f32 = 400.0;
const PAD: f32 = 20.0;
pub const HEAD: f32 = 94.0;
const FOOT: f32 = 40.0;

impl Canvas {
    pub fn new(w: f32, h: f32, scale: f32) -> Canvas {
        let (w, h) = ((w * scale).ceil() as usize, (h * scale).ceil() as usize);
        Canvas { w, h, data: vec![0; w * h * 4], scale }
    }
    fn blend(&mut self, x: usize, y: usize, c: Color, cover: f32) {
        if x >= self.w || y >= self.h { return; }
        let a = c[3] as f32 / 255.0 * cover;
        let p = &mut self.data[(y * self.w + x) * 4..][..4];
        for i in 0..3 { p[i] = (c[i] as f32 * a + p[i] as f32 * (1.0 - a)).round() as u8; }
        p[3] = (255.0 * a + p[3] as f32 * (1.0 - a)).round() as u8;
    }
    /// A rounded rectangle, in points.
    pub fn rect(&mut self, x: f32, y: f32, w: f32, h: f32, r: f32, c: Color) {
        let s = self.scale;
        let (x, y, w, h, r) = (x * s, y * s, w * s, h * s, r * s);
        for py in y.max(0.0) as usize..((y + h).ceil() as usize).min(self.h) {
            for px in x.max(0.0) as usize..((x + w).ceil() as usize).min(self.w) {
                let (cx, cy) = (px as f32 + 0.5 - x - w / 2.0, py as f32 + 0.5 - y - h / 2.0);
                let (dx, dy) = (cx.abs() - w / 2.0 + r, cy.abs() - h / 2.0 + r);
                let d = dx.max(0.0).hypot(dy.max(0.0)) + dx.max(dy).min(0.0) - r;
                let cover = (0.5 - d).clamp(0.0, 1.0);
                if cover > 0.0 { self.blend(px, py, c, cover); }
            }
        }
    }
    /// A thin line around a rounded rectangle.
    pub fn ring(&mut self, x: f32, y: f32, w: f32, h: f32, r: f32, c: Color) {
        let s = self.scale;
        for py in 0..self.h {
            for px in 0..self.w {
                let (cx, cy) = (px as f32 + 0.5 - (x + w / 2.0) * s, py as f32 + 0.5 - (y + h / 2.0) * s);
                let (dx, dy) = (cx.abs() - (w / 2.0 - r) * s, cy.abs() - (h / 2.0 - r) * s);
                let d = dx.max(0.0).hypot(dy.max(0.0)) + dx.max(dy).min(0.0) - r * s;
                let cover = (0.5 - d).clamp(0.0, 1.0) * (d + s + 0.5).clamp(0.0, 1.0);
                if cover > 0.0 { self.blend(px, py, c, cover); }
            }
        }
    }
    pub fn text(&mut self, f: &Font, x: f32, baseline: f32, size: f32, c: Color, t: &str) {
        let (mut at, base) = (x * self.scale, baseline * self.scale);
        for ch in t.chars() {
            let (m, bits) = f.rasterize(ch, size * self.scale);
            let (gx, gy) = (at + m.xmin as f32, base - m.height as f32 - m.ymin as f32);
            for (i, b) in bits.iter().enumerate() {
                let (px, py) = (gx + (i % m.width) as f32, gy + (i / m.width) as f32);
                if *b > 0 && px >= 0.0 && py >= 0.0 { self.blend(px as usize, py as usize, c, *b as f32 / 255.0); }
            }
            at += m.advance_width;
        }
    }
}

pub fn font() -> Font {
    Font::from_bytes(include_bytes!("../font/Roboto-Medium.ttf") as &[u8], Default::default()).expect("the built-in font")
}
fn width(f: &Font, size: f32, t: &str) -> f32 { t.chars().map(|c| f.metrics(c, size).advance_width).sum() }
fn fit(f: &Font, size: f32, t: &str, max: f32) -> String {
    if width(f, size, t) <= max { return t.into(); }
    let mut t: String = t.into();
    while !t.is_empty() && width(f, size, &t) + width(f, size, "…") > max { t.pop(); }
    t.trim_end().to_string() + "…"
}

fn row_height(r: &Row) -> f32 { match r { Row::Heading("") => 12.0, Row::Heading(_) => 32.0, _ => 34.0 } }
pub fn height(m: &Menu) -> f32 { HEAD + m.rows.iter().map(row_height).sum::<f32>() + FOOT }

/// The row at a height in the menu.
pub fn row_at(m: &Menu, x: f32, y: f32) -> Option<usize> {
    if !(0.0..WIDTH).contains(&x) { return None; }
    let mut top = HEAD;
    for (i, r) in m.rows.iter().enumerate() {
        if (top..top + row_height(r)).contains(&y) { return (!matches!(r, Row::Heading(_))).then_some(i); }
        top += row_height(r);
    }
    None
}

/// Frame rates of the last seconds, the newest on the right, as a row of bars.
fn graph(c: &mut Canvas, x: f32, y: f32, w: f32, h: f32, rates: &[f32]) {
    let n = (w / 3.0) as usize;
    let last = &rates[rates.len().saturating_sub(n)..];
    let top = last.iter().cloned().fold(30.0, f32::max);
    for (i, r) in last.iter().enumerate() {
        let high = (r / top * h).clamp(1.5, h);
        c.rect(x + w - (last.len() - i) as f32 * 3.0, y + h - high, 2.0, high, 1.0, [48, 209, 88, 200]);
    }
}

/// `upscaler`: what it is doing, and whether it works; nothing if it is on without an effect.
pub fn menu(f: &Font, m: &Menu, status: &str, upscaler: (&str, Option<bool>), note: &str, rates: &[f32], scale: f32) -> Canvas {
    let h = height(m);
    let mut c = Canvas::new(WIDTH, h, scale);
    c.rect(0.0, 0.0, WIDTH, h, 18.0, PANEL);
    c.ring(0.0, 0.0, WIDTH, h, 18.0, EDGE);
    const GRAPH: f32 = 96.0;
    let room = if rates.len() > 4 { graph(&mut c, WIDTH - PAD - GRAPH, 15.0, GRAPH, 20.0, rates); GRAPH + 12.0 } else { 0.0 };
    let title = fit(f, 18.0, &m.title, WIDTH - 2.0 * PAD - room);
    c.text(f, PAD, 32.0, 18.0, INK, &title);
    c.text(f, PAD, 53.0, 12.5, DIM, &fit(f, 12.5, status, WIDTH - 2.0 * PAD));
    c.rect(PAD, 67.0, 8.0, 8.0, 4.0, match upscaler.1 { Some(true) => GREEN, Some(false) => GREY, None => AMBER });
    c.text(f, PAD + 14.0, 75.0, 12.5, if upscaler.1 == Some(false) { DIM } else { INK }, &fit(f, 12.5, upscaler.0, WIDTH - 2.0 * PAD - 14.0));
    const SIDE: f32 = PAD - 8.0;
    let wide = WIDTH - 2.0 * SIDE;
    let mut y = HEAD;
    for (i, r) in m.rows.iter().enumerate() {
        let (high, on) = (row_height(r), i == m.at);
        let first = i == 0 || matches!(m.rows[i - 1], Row::Heading(_));
        if first && !matches!(r, Row::Heading(_)) {
            // The rows of a section share one card.
            let all: f32 = m.rows[i..].iter().take_while(|r| !matches!(r, Row::Heading(_))).map(row_height).sum();
            c.rect(SIDE, y, wide, all, 10.0, CARD);
        } else if !matches!(r, Row::Heading(_)) && !on && m.at + 1 != i { c.rect(PAD, y, WIDTH - PAD - SIDE, 1.0, 0.0, LINE); }
        let base = y + high / 2.0 + 5.0;
        if on { c.rect(SIDE, y, wide, high, 10.0, ACCENT); }
        let quiet = if on { INK } else { DIM };
        match r {
            Row::Heading(t) => c.text(f, PAD, y + 23.0, 11.5, DIM, t),
            Row::Button { label, act } => {
                let sure = on && m.sure;
                let label = if sure { Menu::question(*act) } else { *label };
                c.text(f, PAD, base, 13.5, INK, label);
                if *act == Act::Restart && m.pending && !sure { let t = "to apply changes"; c.text(f, WIDTH - PAD - width(f, 12.5, t), base, 12.5, quiet, t); }
                if *act == Act::Compare && !sure { let t = m.compared(); c.text(f, WIDTH - PAD - width(f, 12.5, &t), base, 12.5, quiet, &t); }
                if *act == Act::Report { let t = "Mac, settings, engine, speed"; c.text(f, WIDTH - PAD - width(f, 12.5, t), base, 12.5, quiet, t); }
            }
            Row::Setting { label, choices, .. } => {
                c.text(f, PAD, base, 13.5, INK, label);
                let chosen = m.chosen(i);
                let edge = WIDTH - PAD;
                if choices.len() == 2 && choices[1].0 == "on" {
                    let (sw, sh, x, top) = (34.0, 20.0, edge - 34.0, y + high / 2.0 - 10.0);
                    c.rect(x, top, sw, sh, 10.0, if chosen == 1 { GREEN } else { GREY });
                    c.rect(if chosen == 1 { x + sw - 18.0 } else { x + 2.0 }, top + 2.0, 16.0, 16.0, 8.0, WHITE);
                } else {
                    let value = &choices[chosen].1;
                    let w = width(f, 13.5, value);
                    c.text(f, edge - 12.0 - w, base, 13.5, quiet, value);
                    c.text(f, edge - 5.0, base, 13.5, quiet, "›");
                    if on { c.text(f, edge - 24.0 - w, base, 13.5, quiet, "‹"); }
                }
            }
        }
        y += high;
    }
    let hint = if note.is_empty() { "Arrow keys or mouse. Esc closes this menu." } else { note };
    c.text(f, PAD, y + 24.0, 12.0, DIM, &fit(f, 12.0, hint, WIDTH - 2.0 * PAD));
    c
}

/// The pointer's size, and the room around its tip.
pub const POINTER: (f32, f32) = (20.0, 26.0);
pub const POINTER_EDGE: f32 = 3.0;
pub fn pointer(scale: f32) -> Canvas {
    let mut c = Canvas::new(POINTER.0, POINTER.1, scale);
    arrow(&mut c, POINTER_EDGE, POINTER_EDGE);
    c
}

fn arrow(c: &mut Canvas, x: f32, y: f32) {
    // The usual pointer: a triangle with a dark edge.
    let s = c.scale;
    for (grow, color) in [(1.4, [0, 0, 0, 255]), (0.0, [255, 255, 255, 255])] {
        for py in 0..(24.0 * s) as i32 {
            for px in 0..(18.0 * s) as i32 {
                let (dx, dy) = (px as f32 / s - 3.0, py as f32 / s - 3.0);
                let inside = (dx + grow).min(17.0 + grow - dy - dx * 0.42).min((dy + grow * 1.6 - dx * 1.05) * 0.7);
                let cover = (inside * s + 0.5).clamp(0.0, 1.0);
                let (ax, ay) = ((x + dx) * s, (y + dy) * s);
                if cover > 0.0 && ax >= 0.0 && ay >= 0.0 { c.blend(ax as usize, ay as usize, color, cover); }
            }
        }
    }
}

/// The small frame rate display in the corner.
pub fn counter(f: &Font, text: &str, scale: f32) -> Canvas {
    let w = width(f, 14.0, text) + 20.0;
    let mut c = Canvas::new(w, 26.0, scale);
    c.rect(0.0, 0.0, w, 26.0, 13.0, [32, 32, 35, 190]);
    c.text(f, 10.0, 18.0, 14.0, INK, text);
    c
}

const HINT: &str = "Menu: click here or Option-Esc";
/// How wide the round button is, with or without its hint.
pub fn button_width(f: &Font, hint: bool) -> f32 { SIDE_OF_BUTTON + if hint { width(f, 13.0, HINT) + 16.0 } else { 0.0 } }
const SIDE_OF_BUTTON: f32 = crate::button::SIZE as f32;

/// The round button that opens the menu, with a wine glass on it.
pub fn button(f: &Font, over: bool, hint: bool, left: bool, scale: f32) -> Canvas {
    let (w, d) = (button_width(f, hint), SIDE_OF_BUTTON);
    let mut c = Canvas::new(w, d, scale);
    c.rect(0.0, 0.0, w, d, d / 2.0, if over { [58, 58, 62, 245] } else { [32, 32, 35, 215] });
    c.ring(0.0, 0.0, w, d, d / 2.0, if over { [255, 255, 255, 110] } else { [255, 255, 255, 60] });
    let x = if left { 0.0 } else { w - d };
    glass(&mut c, x + d / 2.0, d / 2.0);
    if hint { c.text(f, if left { d + 2.0 } else { 14.0 }, d / 2.0 + 4.5, 13.0, INK, HINT); }
    c
}

fn glass(c: &mut Canvas, x: f32, y: f32) {
    let s = c.scale;
    let half = |down: f32| if down < 0.0 || down > 12.0 { -1.0 } else { 5.2 * (1.0 - (down / 12.0).powi(4)).sqrt() + 0.6 * (1.0 - down / 12.0) };
    for py in 0..(26.0 * s) as i32 {
        for px in 0..(16.0 * s) as i32 {
            let (dx, down) = ((px as f32 + 0.5) / s - 8.0, (py as f32 + 0.5) / s - 1.0);
            let bowl = half(down) - dx.abs();
            let rim = (bowl * s + 0.5).clamp(0.0, 1.0) * (1.0 - ((half(down + 0.6) - 1.4 - dx.abs()) * s + 0.5).clamp(0.0, 1.0));
            let wine = if down > 4.6 { ((half(down + 0.6) - 2.0 - dx.abs()) * s + 0.5).clamp(0.0, 1.0) } else { 0.0 };
            let (ax, ay) = (((x - 8.0) * s) as i32 + px, ((y - 10.0) * s) as i32 + py);
            if ax < 0 || ay < 0 { continue; }
            if wine > 0.0 { c.blend(ax as usize, ay as usize, [255, 69, 88, 255], wine); }
            if rim > 0.0 { c.blend(ax as usize, ay as usize, WHITE, rim); }
        }
    }
    c.rect(x - 0.75, y + 2.5, 1.5, 7.5, 0.0, WHITE);
    c.rect(x - 4.5, y + 9.5, 9.0, 1.6, 0.8, WHITE);
}
