//! The drawing steps that make a picture. Kept apart from Metal so that the same
//! steps can be run and measured elsewhere.

pub const SOURCE: &str = concat!(include_str!("flow.wgsl"), include_str!("scale.wgsl"));
/// The steps' shaders, in the order of `Step::shader`.
pub const SHADERS: [&str; 12] = ["shrink", "halve", "search", "agree", "choose", "draw", "enlarge", "sharpen", "rest", "settle", "judge", "refine"];
const SHRINK: usize = 0;
const HALVE: usize = 1;
const SEARCH: usize = 2;
const AGREE: usize = 3;
const CHOOSE: usize = 4;
const DRAW: usize = 5;
pub const ENLARGE: usize = 6;
const REST: usize = 8;
const SETTLE: usize = 9;
const JUDGE: usize = 10;
pub const REFINE: usize = 11;
/// How wide the picture is in which motion is looked for.
const BASE_WIDTH: u32 = 640;
const LIGHT_WIDTH: u32 = 352;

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
    /// The motion through each place at the moment being drawn.
    Chosen { smooth: bool },
    /// The picture being made, and one that was cleaned and sharpened for enlarging.
    Made,
    Clean,
    /// The screen.
    Output,
    None,
}

/// What kind of texture a shader draws to.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Kind { Rest, Luma, Motion, Color }
pub fn kind(shader: usize) -> Kind {
    match shader { REST => Kind::Rest, SHRINK | HALVE => Kind::Luma, SEARCH | AGREE | CHOOSE | SETTLE | JUDGE => Kind::Motion, _ => Kind::Color }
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
}

pub struct Plan {
    pub input: (u32, u32),
    pub output: (u32, u32),
    /// Coarser, for a chip that has little time to spare.
    pub light: bool,
    /// Width and height of each brightness level.
    pub levels: Vec<(u32, u32)>,
    /// Once for each of the game's pictures, the first step only if there is one before it.
    pub learn: Vec<Step>,
    /// Once for each two pictures in a row.
    pub compare: Vec<Step>,
}

fn one((w, h): (u32, u32)) -> [f32; 2] { [1.0 / w as f32, 1.0 / h as f32] }
const BLANK: Step = Step { shader: 0, cur: Image::None, prev: Image::None, motion: Image::None, back: Image::None, mask: Image::None, into: Image::None, texel: [0.0; 2], parent: [0.0; 2], size: (1, 1) };

impl Plan {
    pub fn new(input: (u32, u32), output: (u32, u32)) -> Plan { Plan::with(input, output, false) }
    pub fn with(input: (u32, u32), output: (u32, u32), light: bool) -> Plan {
        let (width, height) = input;
        let base = (width / 2).clamp(64, if light { LIGHT_WIDTH } else { BASE_WIDTH });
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
                compare.push(Step { shader: SEARCH, cur: luma(level, !back), prev: luma(level, back), motion: coarser, back: Image::Past { back }, into: found, texel: one(levels[level]), parent, ..BLANK });
                compare.push(Step { shader: AGREE, motion: found, into: Image::Motion { level, smooth: true, back }, texel: one(levels[level]), parent: one(Plan::motion_size(&levels, level)), ..BLANK });
            }
        }
        Plan { input, output, light, levels, learn, compare }
    }

    /// The finest motion is stored at half that level's size, to save time.
    pub fn motion_size(levels: &[(u32, u32)], level: usize) -> (u32, u32) {
        levels[level.max(1).min(levels.len() - 1)]
    }
    pub fn chosen_size(&self) -> (u32, u32) { Plan::motion_size(&self.levels, 0) }

    /// The steps that show a real picture, or make one if `made`.
    pub fn show(&self, made: bool, sharp: bool) -> Vec<Step> {
        let mut steps = vec![];
        let large = self.output != self.input;
        let after = |last: bool| if last { Image::Output } else { Image::Made };
        let mut from = Image::Color { newest: true };
        if made {
            let field = |back| Image::Motion { level: 0, smooth: true, back };
            let (cur, prev) = (Image::Color { newest: true }, Image::Color { newest: false });
            let texel = one(self.input);
            steps.push(Step { shader: CHOOSE, cur, prev, motion: field(false), back: field(true), mask: Image::Rest { newest: true }, into: Image::Chosen { smooth: false }, texel, parent: one(Plan::motion_size(&self.levels, 0)), ..BLANK });
            for (shader, smooth) in [(SETTLE, true), (SETTLE, false), (JUDGE, true)] {
                steps.push(Step { shader, motion: Image::Chosen { smooth: !smooth }, into: Image::Chosen { smooth }, parent: one(self.chosen_size()), ..BLANK });
            }
            let into = after(!large && !sharp);
            steps.push(Step { shader: DRAW, cur, prev, motion: Image::Chosen { smooth: true }, mask: Image::Rest { newest: true }, into, texel, parent: one(self.chosen_size()), size: if self.light { (0, 0) } else { self.input }, ..BLANK });
            from = into;
        }
        if sharp {
            // Small first: a pixel costs the same in both places, and here there are fewer.
            let into = if large { Image::Clean } else { Image::Output };
            steps.push(Step { shader: REFINE, cur: from, into, size: self.input, ..BLANK });
            from = into;
        }
        if large { steps.push(Step { shader: ENLARGE, cur: from, into: Image::Output, size: self.input, ..BLANK }); }
        steps
    }
}

/// The shaders' `Params`.
pub fn params(step: &Step, t: f32, sharp: f32) -> [f32; 8] {
    [step.texel[0], step.texel[1], step.parent[0], step.parent[1], t, sharp, step.size.0 as f32, step.size.1 as f32]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_step_reads_what_an_earlier_one_made() {
        for output in [(1280, 800), (2560, 1600)] {
            let plan = Plan::new((1280, 800), output);
            for (made, sharp) in [(true, true), (true, false), (false, true)] {
                let mut there = vec![Image::Color { newest: true }, Image::Color { newest: false }, Image::Rest { newest: false }, Image::None, Image::Past { back: false }, Image::Past { back: true }];
                there.extend((0..plan.levels.len()).map(|level| Image::Luma { level, newest: false }));
                let steps: Vec<_> = plan.learn.iter().chain(&plan.compare).copied().chain(plan.show(made, sharp)).collect();
                for s in &steps {
                    for i in [s.cur, s.prev, s.motion, s.back, s.mask] { assert!(there.contains(&i), "{s:?}"); assert!(i == Image::None || i != s.into); }
                    there.push(s.into);
                }
                assert_eq!(steps.last().unwrap().into, Image::Output);
            }
        }
    }
}
