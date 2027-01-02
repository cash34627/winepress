//! The drawing steps that make a picture. Kept apart from Metal so that the same
//! steps can be run and measured elsewhere.

pub const SOURCE: &str = concat!(include_str!("flow.wgsl"), include_str!("scale.wgsl"), include_str!("look.wgsl"), include_str!("soft.wgsl"));
/// The steps' shaders, in the order of `Step::shader`.
pub const SHADERS: [&str; 22] = ["shrink", "halve", "search", "agree", "choose", "draw", "enlarge", "look1", "rest", "settle", "outline", "refine", "smooth_", "camera", "lift", "look2", "look3", "gauge", "soft1", "soft2", "soft3", "merge"];
const SHRINK: usize = 0;
const HALVE: usize = 1;
const SEARCH: usize = 2;
const AGREE: usize = 3;
const CHOOSE: usize = 4;
const DRAW: usize = 5;
pub const ENLARGE: usize = 6;
const LOOK1: usize = 7;
const REST: usize = 8;
const SETTLE: usize = 9;
const OUTLINE: usize = 10;
const SMOOTH: usize = 12;
const CAMERA: usize = 13;
pub const LIFT: usize = 14;
const LOOK2: usize = 15;
const LOOK3: usize = 16;
pub const GAUGE: usize = 17;
pub const REFINE: usize = 11;
/// The step that does the same for a picture that is very soft: there is a second network for those.
pub fn for_soft(shader: usize) -> usize { match shader { LOOK1 => SOFT1, LOOK2 => SOFT2, LOOK3 => SOFT3, other => other } }
const SOFT1: usize = 18;
const SOFT2: usize = 19;
const SOFT3: usize = 20;
/// Puts the engine's large picture on the screen, instead of all the steps of `polish`.
pub const MERGE: usize = 21;
/// The picture in which motion is looked for is so many times smaller, and no wider than this.
/// Larger ones cost far more and find no more: small things mislead more often.
const SMALLER: u32 = 4;
const WIDEST: u32 = 480;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Image {
    /// The game's pictures, at full size.
    Color { newest: bool },
    /// The same with the curve that the other steps expect, if the game's have another one.
    Lit { newest: bool },
    /// Their brightness, at a level (0 is the finest).
    Luma { level: usize, newest: bool },
    /// How long each pixel stood still, four pixels in one.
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
    /// What the upscaler's network thinks of the game's picture, step by step, and its result.
    Thought { step: usize, part: usize },
    Detail,
    /// How soft the game's picture is.
    Gauge,
    /// The screen.
    Output,
    None,
}

/// The function that places a shader's result: one of them has to know something first.
pub fn placed_by(shader: usize) -> &'static str { if shader == CHOOSE { "scene" } else { "whole" } }

/// What kind of texture a shader draws to.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Kind { Rest, Luma, Motion, Thought, Gauge, Color }
pub fn kind(shader: usize) -> Kind {
    match shader { REST => Kind::Rest, GAUGE => Kind::Gauge, LOOK1 | LOOK2 | SOFT1 | SOFT2 => Kind::Thought, LOOK3 | SOFT3 => Kind::Motion, SHRINK | HALVE => Kind::Luma, SEARCH | AGREE | CHOOSE | SETTLE | OUTLINE | SMOOTH | CAMERA => Kind::Motion, _ => Kind::Color }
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
    /// A second result, of `Kind::Thought`.
    pub also: Image,
    pub texel: [f32; 2],
    pub parent: [f32; 2],
    pub size: (u32, u32),
    /// Old and new have changed sides.
    pub swapped: bool,
}

pub struct Plan {
    pub input: (u32, u32),
    pub output: (u32, u32),
    /// The game's pictures need a step before all others: see `lift` in the shaders.
    pub lift: bool,
    /// Width and height of each brightness level.
    pub levels: Vec<(u32, u32)>,
    /// Once for each of the game's pictures, the first step only if there is one before it.
    pub learn: Vec<Step>,
    /// Once for each two pictures in a row.
    pub compare: Vec<Step>,
}

fn one((w, h): (u32, u32)) -> [f32; 2] { [1.0 / w as f32, 1.0 / h as f32] }
const BLANK: Step = Step { shader: 0, cur: Image::None, prev: Image::None, motion: Image::None, back: Image::None, mask: Image::None, into: Image::None, also: Image::None, texel: [0.0; 2], parent: [0.0; 2], size: (1, 1), swapped: false };

impl Plan {
    pub fn new(input: (u32, u32), output: (u32, u32), lift: bool) -> Plan {
        let of = |newest| if lift { Image::Lit { newest } } else { Image::Color { newest } };
        let (width, height) = input;
        let base = (width / SMALLER).clamp(64, WIDEST);
        let mut levels = vec![(base, (base as u64 * height as u64 / width.max(1) as u64).max(4) as u32)];
        while levels[levels.len() - 1].0 > 40 {
            let (w, h) = levels[levels.len() - 1];
            levels.push((w / 2, (h / 2).max(4)));
        }
        let luma = |level, newest| Image::Luma { level, newest };
        let last = levels.len() - 1;
        let mut learn = Plan::lifts(input, lift);
        learn.push(Step { shader: REST, cur: of(true), prev: of(false), motion: Image::Rest { newest: false }, into: Image::Rest { newest: true }, texel: one(input), ..BLANK });
        learn.push(Step { shader: SHRINK, cur: of(true), mask: Image::Rest { newest: true }, into: luma(0, true), texel: one(levels[0]), ..BLANK });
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
            let (full, spot) = (one(input), one(((input.0 / 4).max(1), (input.1 / 4).max(1))));
            compare.push(Step { shader: OUTLINE, cur: of(!back), prev: of(back), motion: Image::Motion { level: 0, smooth: true, back }, back: luma(1.min(last), !back), mask: Image::Camera, swapped: back, into: Image::Fine { smooth: false, back }, texel: full, parent: one(Plan::motion_size(&levels, 0)), size: input, ..BLANK });
            compare.push(Step { shader: SMOOTH, motion: Image::Fine { smooth: false, back }, into: Image::Fine { smooth: true, back }, parent: spot, size: input, ..BLANK });
        }
        Plan { input, output, lift, levels, learn, compare }
    }

    /// The finest motion is stored at half that level's size, to save time.
    pub fn motion_size(levels: &[(u32, u32)], level: usize) -> (u32, u32) {
        levels[level.max(1).min(levels.len() - 1)]
    }
    /// Motion with true outlines and what is chosen from it: one spot for 4x4 pixels. Spots of 2x2 cost four
    /// times as much and came 0.03 dB closer to the true pictures.
    pub fn chosen_size(&self) -> (u32, u32) { ((self.input.0 / 4).max(1), (self.input.1 / 4).max(1)) }

    /// How long things stood still is kept for four pixels in one.
    pub fn rest_size(&self) -> (u32, u32) { ((self.input.0 / 2).max(1), (self.input.1 / 2).max(1)) }

    fn lifts(size: (u32, u32), lift: bool) -> Vec<Step> {
        if lift { vec![Step { shader: LIFT, cur: Image::Color { newest: true }, into: Image::Lit { newest: true }, size, ..BLANK }] } else { vec![] }
    }
    /// What has to be done to a picture before `polish`, if nothing was learned from it.
    pub fn ready(&self) -> Vec<Step> { Plan::lifts(self.input, self.lift) }
    fn picture(&self, newest: bool) -> Image { if self.lift { Image::Lit { newest } } else { Image::Color { newest } } }

    /// The steps that enlarge and sharpen one of the game's pictures into `into`. `clean`:
    /// take noise out first.
    pub fn polish(&self, clean: bool, into: Image) -> Vec<Step> {
        let mut steps = vec![];
        let large = self.output != self.input;
        let mut from = self.picture(true);
        // Enlarging sharpens by itself.
        if clean || !large {
            let to = if large { Image::Clean } else { into };
            steps.push(Step { shader: REFINE, cur: from, into: to, size: self.input, ..BLANK });
            from = to;
        }
        if large {
            let thought = |step, part| Image::Thought { step, part };
            let base = Step { size: self.input, ..BLANK };
            steps.push(Step { shader: GAUGE, cur: self.picture(true), into: Image::Gauge, ..base });
            steps.push(Step { shader: LOOK1, cur: from, into: thought(0, 0), also: thought(0, 1), ..base });
            steps.push(Step { shader: LOOK2, cur: thought(0, 0), prev: thought(0, 1), into: thought(1, 0), also: thought(1, 1), ..base });
            steps.push(Step { shader: LOOK3, cur: thought(1, 0), prev: thought(1, 1), into: Image::Detail, ..base });
            steps.push(Step { shader: ENLARGE, cur: from, prev: Image::Detail, into, ..base });
        }
        steps
    }

    /// What `enlarge` wants to know: 2 if the result is exactly twice as large, 1 otherwise,
    /// and less than 0 if the network for soft pictures did the looking.
    pub fn enlarging(&self, soft: bool) -> f32 {
        (if self.output == (self.input.0 * 2, self.input.1 * 2) { 2.0 } else { 1.0 }) * if soft { -1.0 } else { 1.0 }
    }

    /// The steps that make a picture of a moment between two. What moved where is looked at
    /// in the game's own pictures; the result is put together from the enlarged ones,
    /// so that nothing has to be enlarged again.
    pub fn make(&self) -> Vec<Step> {
        let (texel, spot) = (one(self.input), one(self.chosen_size()));
        let mask = Image::Rest { newest: true };
        let base = Step { texel, parent: spot, size: self.input, ..BLANK };
        vec![
            Step { shader: CHOOSE, cur: self.picture(true), prev: self.picture(false), motion: Image::Fine { smooth: true, back: false }, back: Image::Fine { smooth: true, back: true }, mask, into: Image::Chosen { smooth: false }, ..base },
            Step { shader: SETTLE, motion: Image::Chosen { smooth: false }, mask, into: Image::Chosen { smooth: true }, ..base },
            Step { shader: DRAW, cur: Image::Polished { newest: true }, prev: Image::Polished { newest: false }, motion: Image::Chosen { smooth: true }, mask, into: Image::Output, ..base },
        ]
    }
}

/// Width and height of what `gauge` draws.
pub const CELLS: usize = 16;
/// What suits a picture.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Fit {
    /// How much of what the network adds.
    pub strength: f32,
    /// It is very soft, so the network for those does better.
    pub soft: bool,
}
/// From what `gauge` found, four numbers a cell. Chosen so that hard edges stay what they are
/// and soft pictures get crisp. It follows slowly, or the picture would pulse. None if there is
/// too little to see, as on a black screen.
pub fn fit(cells: &[f32], was: Option<Fit>) -> Option<Fit> {
    let (most, all) = cells.chunks_exact(4).fold((0.0, 0.0), |s, c| (s.0 + c[0], s.1 + c[1]));
    if !(all > 20.0 && f32::is_finite(most) && f32::is_finite(all)) { return None; }
    let hard = most / all;
    // The other network takes over where both do equally well, and not back and forth.
    let soft = hard < if was.is_some_and(|w| w.soft) { 0.765 } else { 0.745 };
    let fits = if soft { (0.55 + (0.756 - hard) * 5.0).clamp(0.5, 1.1) } else { (1.0 - (hard - 0.815) * 4.6).clamp(0.45, 1.4) };
    let strength = match was { Some(w) if w.soft == soft => w.strength + (fits - w.strength) * 0.15, _ => fits };
    Some(Fit { strength, soft })
}

/// The shaders' `Params`.
pub fn params(step: &Step, t: f32, sharp: f32) -> [f32; 8] {
    [step.texel[0], step.texel[1], step.parent[0], step.parent[1], t, if step.swapped { 1.0 } else { sharp }, step.size.0 as f32, step.size.1 as f32]
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn soft_pictures_get_more_and_it_never_jumps() {
        for s in 0..SHADERS.len() { assert_eq!(kind(for_soft(s)), kind(s), "{}", SHADERS[s]); }
        assert!([LOOK1, LOOK2, LOOK3].iter().all(|s| SHADERS[for_soft(*s)] == SHADERS[*s].replace("look", "soft")));
        let cells = |most: f32| [most, 1.0, 0.0, 1.0].repeat(CELLS * CELLS);
        let crisp = |strength| Some(Fit { strength, soft: false });
        assert_eq!(fit(&cells(1.0), None), crisp(0.45));
        assert!((fit(&cells(0.815), None).unwrap().strength - 1.0).abs() < 1e-3);
        assert!((fit(&cells(0.815), crisp(0.45)).unwrap().strength - 0.5325).abs() < 1e-3);
        assert_eq!(fit(&cells(0.6), crisp(1.4)), Some(Fit { strength: 1.1, soft: true }));
        // a little softer or harder does not change the network each time
        assert!(!fit(&cells(0.755), crisp(1.2)).unwrap().soft);
        assert!(fit(&cells(0.755), Some(Fit { strength: 1.0, soft: true })).unwrap().soft);
        assert_eq!(fit(&[0.0; 4 * CELLS * CELLS], crisp(0.7)), None);
        assert_eq!(fit(&[f32::NAN; 4 * CELLS * CELLS], None), None);
    }

    #[test]
    fn every_step_reads_what_an_earlier_one_made() {
        for output in [(1280, 800), (2560, 1600)] { for clean in [false, true] {
            for lift in [false, true] {
            let plan = Plan::new((1280, 800), output, lift);
            let mut there = vec![Image::Color { newest: true }, Image::Color { newest: false }, Image::Lit { newest: false }, Image::Rest { newest: false }, Image::None, Image::Past { back: false }, Image::Past { back: true }, Image::Polished { newest: false }];
            there.extend((0..plan.levels.len()).map(|level| Image::Luma { level, newest: false }));
            let steps: Vec<_> = plan.learn.iter().chain(&plan.compare).copied().chain(plan.polish(clean, Image::Polished { newest: true })).chain(plan.make()).collect();
            for s in &steps {
                for i in [s.cur, s.prev, s.motion, s.back, s.mask] { assert!(there.contains(&i), "{s:?}"); assert!(i == Image::None || i != s.into); }
                there.extend([s.into, s.also]);
            }
            assert_eq!(steps.last().unwrap().into, Image::Output);
            assert_eq!(plan.polish(clean, Image::Output).last().unwrap().into, Image::Output);
        } } }
    }
}
