//! The drawing steps that make a picture. Kept apart from Metal so that the same
//! steps can be run and measured elsewhere.

pub const SOURCE: &str = concat!(include_str!("flow.wgsl"), include_str!("scale.wgsl"));
/// The steps' shaders, in the order of `Step::shader`.
pub const SHADERS: [&str; 14] = ["shrink", "halve", "search", "agree", "choose", "draw", "enlarge", "sense", "rest", "settle", "outline", "refine", "smooth_", "camera"];
const SHRINK: usize = 0;
const HALVE: usize = 1;
const SEARCH: usize = 2;
const AGREE: usize = 3;
const CHOOSE: usize = 4;
const DRAW: usize = 5;
const ENLARGE: usize = 6;
const SENSE: usize = 7;
const REST: usize = 8;
const SETTLE: usize = 9;
const OUTLINE: usize = 10;
const SMOOTH: usize = 12;
const CAMERA: usize = 13;
pub const REFINE: usize = 11;
/// The picture in which motion is looked for is so many times smaller, and no wider than this.
/// Larger ones cost far more and find no more: small things mislead more often.
const SMALLER: u32 = 4;
const WIDEST: u32 = 480;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Image {
    /// The game's pictures, at full size.
    Color { newest: bool },
    /// Their brightness, at a level (0 is the finest).
    Luma { level: usize, newest: bool },
    /// How long each pixel stood still.
    Rest { newest: bool },
    /// Where things in one picture were in the other. `back`: from old to new.
    Motion { level: usize, smooth: bool, back: bool },
    /// The motion between the two pictures before these. Things rarely turn around.
    Past { back: bool },
    /// How the camera moved.
    Camera,
    /// The same with true outlines.
    Fine { smooth: bool, back: bool },
    /// The motion through each place at the moment being drawn.
    Chosen { smooth: bool },
    /// The game's pictures as they get shown: enlarged and sharpened, if that is on.
    Polished { newest: bool },
    /// One that was cleaned for enlarging.
    Clean,
    /// What the upscaler knows about each pixel of the game's picture, and its filters.
    Sense,
    Filters,
    /// The screen.
    Output,
    None,
}

/// The function that places a shader's result: one of them has to know something first.
pub fn placed_by(shader: usize) -> &'static str { if shader == CHOOSE { "scene" } else { "whole" } }

/// What kind of texture a shader draws to.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Kind { Rest, Luma, Motion, Sense, Color }
pub fn kind(shader: usize) -> Kind {
    match shader { REST => Kind::Rest, SENSE => Kind::Sense, SHRINK | HALVE => Kind::Luma, SEARCH | AGREE | CHOOSE | SETTLE | OUTLINE | SMOOTH | CAMERA => Kind::Motion, _ => Kind::Color }
}

#[derive(Clone, Copy, Debug)]
pub struct Step {
    pub shader: usize,
    pub cur: Image,
    pub prev: Image,
    pub motion: Image,
    pub back: Image,
    pub mask: Image,
    pub into: Image,
    pub texel: [f32; 2],
    pub parent: [f32; 2],
    pub size: (u32, u32),
    /// Old and new have changed sides.
    pub swapped: bool,
}

pub struct Plan {
    pub input: (u32, u32),
    pub output: (u32, u32),
    /// Width and height of each brightness level.
    pub levels: Vec<(u32, u32)>,
    /// Once for each of the game's pictures, the first step only if there is one before it.
    pub learn: Vec<Step>,
    /// Once for each two pictures in a row.
    pub compare: Vec<Step>,
}

fn one((w, h): (u32, u32)) -> [f32; 2] { [1.0 / w as f32, 1.0 / h as f32] }
const BLANK: Step = Step { shader: 0, cur: Image::None, prev: Image::None, motion: Image::None, back: Image::None, mask: Image::None, into: Image::None, texel: [0.0; 2], parent: [0.0; 2], size: (1, 1), swapped: false };

impl Plan {
    pub fn new(input: (u32, u32), output: (u32, u32)) -> Plan {
        let (width, height) = input;
        let base = (width / SMALLER).clamp(64, WIDEST);
        let mut levels = vec![(base, (base as u64 * height as u64 / width.max(1) as u64).max(4) as u32)];
        while levels[levels.len() - 1].0 > 40 {
            let (w, h) = levels[levels.len() - 1];
            levels.push((w / 2, (h / 2).max(4)));
        }
        let luma = |level, newest| Image::Luma { level, newest };
        let last = levels.len() - 1;
        let mut learn = vec![Step { shader: REST, cur: Image::Color { newest: true }, prev: Image::Color { newest: false }, motion: Image::Rest { newest: false }, into: Image::Rest { newest: true }, ..BLANK }];
        learn.push(Step { shader: SHRINK, cur: Image::Color { newest: true }, mask: Image::Rest { newest: true }, into: luma(0, true), texel: one(levels[0]), ..BLANK });
        for level in 1..=last {
            learn.push(Step { shader: HALVE, cur: luma(level - 1, true), into: luma(level, true), texel: one(levels[level]), ..BLANK });
        }
        let mut compare = vec![];
        for back in [false, true] {
            for level in (0..=last).rev() {
                let parent = if level == last { [0.0; 2] } else { one(Plan::motion_size(&levels, level + 1)) };
                let coarser = if level == last { Image::None } else { Image::Motion { level: level + 1, smooth: true, back } };
                let found = Image::Motion { level, smooth: false, back };
                compare.push(Step { shader: SEARCH, cur: luma(level, !back), prev: luma(level, back), motion: coarser, back: Image::Past { back }, mask: if level < last && (back || level < 2.min(last)) { Image::Camera } else { Image::None }, swapped: back, into: found, texel: one(levels[level]), parent, ..BLANK });
                compare.push(Step { shader: AGREE, motion: found, into: Image::Motion { level, smooth: true, back }, texel: one(levels[level]), parent: one(Plan::motion_size(&levels, level)), ..BLANK });
                if !back && (level == 0 || level == 2.min(last)) { compare.push(Step { shader: CAMERA, motion: Image::Motion { level, smooth: true, back }, into: Image::Camera, parent: one(Plan::motion_size(&levels, level)), ..BLANK }); }
            }
            let (full, spot) = (one(input), one(((input.0 / 2).max(1), (input.1 / 2).max(1))));
            let of = |newest| Image::Color { newest };
            compare.push(Step { shader: OUTLINE, cur: of(!back), prev: of(back), motion: Image::Motion { level: 0, smooth: true, back }, back: luma(1.min(last), !back), mask: Image::Camera, swapped: back, into: Image::Fine { smooth: false, back }, texel: full, parent: one(Plan::motion_size(&levels, 0)), size: input, ..BLANK });
            compare.push(Step { shader: SMOOTH, motion: Image::Fine { smooth: false, back }, into: Image::Fine { smooth: true, back }, parent: spot, size: input, ..BLANK });
        }
        Plan { input, output, levels, learn, compare }
    }

    /// The finest motion is stored at half that level's size, to save time.
    pub fn motion_size(levels: &[(u32, u32)], level: usize) -> (u32, u32) {
        levels[level.max(1).min(levels.len() - 1)]
    }
    pub fn chosen_size(&self) -> (u32, u32) { ((self.input.0 / 2).max(1), (self.input.1 / 2).max(1)) }

    /// The steps that enlarge and sharpen one of the game's pictures into `into`. `clean`:
    /// take noise out first.
    pub fn polish(&self, clean: bool, into: Image) -> Vec<Step> {
        let mut steps = vec![];
        let large = self.output != self.input;
        let mut from = Image::Color { newest: true };
        // Enlarging sharpens by itself.
        if clean || !large {
            let to = if large { Image::Clean } else { into };
            steps.push(Step { shader: REFINE, cur: from, into: to, size: self.input, ..BLANK });
            from = to;
        }
        if large {
            steps.push(Step { shader: SENSE, cur: from, into: Image::Sense, size: self.input, ..BLANK });
            steps.push(Step { shader: ENLARGE, cur: from, prev: Image::Sense, motion: Image::Filters, into, size: self.input, ..BLANK });
        }
        steps
    }

    /// The steps that make a picture of a moment between two. What moved where is looked at
    /// in the game's own pictures; the result is put together from the enlarged ones,
    /// so that nothing has to be enlarged again.
    pub fn make(&self) -> Vec<Step> {
        let (texel, spot) = (one(self.input), one(self.chosen_size()));
        let mask = Image::Rest { newest: true };
        let base = Step { texel, parent: spot, size: self.input, ..BLANK };
        vec![
            Step { shader: CHOOSE, cur: Image::Color { newest: true }, prev: Image::Color { newest: false }, motion: Image::Fine { smooth: true, back: false }, back: Image::Fine { smooth: true, back: true }, mask, into: Image::Chosen { smooth: false }, ..base },
            Step { shader: SETTLE, motion: Image::Chosen { smooth: false }, into: Image::Chosen { smooth: true }, ..base },
            Step { shader: DRAW, cur: Image::Polished { newest: true }, prev: Image::Polished { newest: false }, motion: Image::Chosen { smooth: true }, mask, into: Image::Output, ..base },
        ]
    }
}

/// The upscaler's filters: one row for each kind of edge, and in it 17x17 places between
/// two pixels with 16 numbers each.
pub const FILTERS: (usize, usize) = (17 * 17 * 4, 12 * 4 * 3);
pub fn filters() -> Vec<f32> {
    // Each of the 16 numbers is a curve over the place, kept as 9 whole numbers.
    let raw = include_bytes!("filters.bin");
    let scale = f32::from_le_bytes([raw[0], raw[1], raw[2], raw[3]]);
    let curves: Vec<f32> = raw[4..].chunks_exact(2).map(|b| i16::from_le_bytes([b[0], b[1]]) as f32 * scale).collect();
    let mut out = Vec::with_capacity(FILTERS.0 * FILTERS.1 * 4);
    for edge in curves.chunks_exact(16 * 9) {
        for place in 0..17 * 17 {
            let (u, v) = ((place % 17) as f32 / 16.0 - 0.5, (place / 17) as f32 / 16.0 - 0.5);
            let terms = [1.0, u, v, u * v, u * u, v * v, u * u * v, u * v * v, u * u * v * v];
            out.extend(edge.chunks_exact(9).map(|c| c.iter().zip(terms).map(|(c, t)| c * t).sum::<f32>()));
        }
    }
    out
}

/// A number in 16 bits, as textures keep them. For the filters' sizes only.
pub fn half(v: f32) -> u16 {
    let (sign, v) = ((v < 0.0) as u16, v.abs());
    if v < 6.2e-5 { return sign << 15 | (v * 16_777_216.0).round() as u16; }
    let bits = v.to_bits() + (1 << 12); // rounds
    sign << 15 | ((bits >> 13) - (112 << 10)).min(0x7bff) as u16
}

/// The shaders' `Params`.
pub fn params(step: &Step, t: f32, sharp: f32) -> [f32; 8] {
    [step.texel[0], step.texel[1], step.parent[0], step.parent[1], t, if step.swapped { 1.0 } else { sharp }, step.size.0 as f32, step.size.1 as f32]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_step_reads_what_an_earlier_one_made() {
        for output in [(1280, 800), (2560, 1600)] { for clean in [false, true] {
            let plan = Plan::new((1280, 800), output);
            let mut there = vec![Image::Color { newest: true }, Image::Color { newest: false }, Image::Rest { newest: false }, Image::None, Image::Filters, Image::Past { back: false }, Image::Past { back: true }, Image::Polished { newest: false }];
            there.extend((0..plan.levels.len()).map(|level| Image::Luma { level, newest: false }));
            let steps: Vec<_> = plan.learn.iter().chain(&plan.compare).copied().chain(plan.polish(clean, Image::Polished { newest: true })).chain(plan.make()).collect();
            for s in &steps {
                for i in [s.cur, s.prev, s.motion, s.back, s.mask] { assert!(there.contains(&i), "{s:?}"); assert!(i == Image::None || i != s.into); }
                there.push(s.into);
            }
            assert_eq!(steps.last().unwrap().into, Image::Output);
            assert_eq!(plan.polish(clean, Image::Output).last().unwrap().into, Image::Output);
        } }
    }

    #[test]
    fn filters_leave_a_plain_picture_alone_and_follow_an_edge() {
        let f = filters();
        assert_eq!(f.len(), FILTERS.0 * FILTERS.1 * 4);
        assert!(f.iter().all(|v| v.abs() < 4.0));
        // Applied to a brightness that rises evenly from left to right, and to one that rises
        // downwards, every filter stays close to that.
        for row in 0..FILTERS.1 { for place in [0, 72, 144, 216, 288] {
            let (u, v) = ((place % 17) as f32 / 16.0, (place / 17) as f32 / 16.0);
            let w = &f[(row * 17 * 17 + place) * 16..][..16];
            let (x, y) = (0..16).fold((u, v), |s, k| (s.0 + w[k] * ((k % 4) as f32 - 1.0 - u), s.1 + w[k] * ((k / 4) as f32 - 1.0 - v)));
            assert!((x - u).abs() < 0.9 && (y - v).abs() < 0.9, "{row} {place}: {u} {v} became {x} {y}");
        } }
    }

    #[test]
    fn numbers_survive_in_half_the_room() {
        for (v, bits) in [(0.0, 0), (1.0, 0x3c00), (-2.0, 0xc000), (0.5, 0x3800), (0.333_333_34, 0x3555), (65504.0, 0x7bff), (0.000_061_035_156, 0x0400)] { assert_eq!(half(v), bits, "{v}"); }
    }
}
