//! Looks at this Mac and at a game before it is played, and works out how to run
//! it: through which engine, and with how large and rich a picture. What Winepress
//! measures once the game was played refines this later on.
use std::fs;
use std::io::Read;
use std::path::Path;

// ------------------------------------------------------------------ this Mac

#[derive(Clone, Debug, PartialEq, Default)]
pub struct Mac {
    pub chip: String,
    pub cores: u32,
    pub memory: u32, // GB
    pub width: u32,  // what a game gets to see of the screen
    pub height: u32,
    pub hertz: u32,
    pub low_power: bool,
    pub battery: bool,
    pub hot: bool,
}

impl Mac {
    fn generation(&self) -> u32 {
        let mut words = self.chip.split_whitespace();
        let number = words.find_map(|w| w.strip_prefix('M').or(w.strip_prefix('A')).and_then(|n| n.parse::<u32>().ok()).map(|n| (w.starts_with('A'), n)));
        match number { Some((true, n)) => n.saturating_sub(14).max(1), Some((false, n)) => n.max(1), None => 1 } // A18 is akin to M4
    }
    fn per_core(&self) -> f64 {
        match self.generation() { 1 => 1.0, 2 => 1.2, 3 => 1.3, 4 => 1.5, 5 => 1.8, n => 1.8 + 0.2 * (n - 5) as f64 }
    }
    /// How fast the graphics chip is; an M1 with 8 cores is 8.
    pub fn power(&self) -> f64 {
        let usual = if self.chip.contains("Ultra") { 60 } else if self.chip.contains("Max") { 32 } else if self.chip.contains("Pro") { 16 } else { 8 };
        let cores = if self.cores > 0 { self.cores } else { usual };
        let slowed = if self.low_power { 0.55 } else if self.hot { 0.75 } else { 1.0 };
        cores as f64 * self.per_core() * slowed
    }
    fn text(&self) -> String {
        let cores = if self.cores > 0 { format!(", {} graphics cores", self.cores) } else { String::new() };
        let memory = if self.memory > 0 { format!(", {} GB memory", self.memory) } else { String::new() };
        format!("{}{cores}{memory}, {} × {} at {} Hz", if self.chip.is_empty() { "Apple silicon" } else { &self.chip }, self.width, self.height, self.hertz)
    }
}

// ------------------------------------------------------------------ the game

#[derive(Clone, Debug, PartialEq, Default)]
pub struct Game {
    /// unreal, unity, light (2D and similar) or nothing
    pub engine: String,
    pub version: String,
    /// Unity's high definition or universal pipeline: hd, universal
    pub pipeline: String,
    /// Whether an Unreal game brings shaders for DirectX 11 (sm5) and 12 (sm6).
    pub sm5: bool,
    pub sm6: bool,
    pub gigabytes: f64,
}

impl Game {
    fn major(&self) -> u32 { self.version.split('.').next().and_then(|v| v.parse().ok()).unwrap_or(0) }

    fn line(&self) -> String {
        format!("{}\t{}\t{}\t{}\t{}\t{:.1}", self.engine, self.version, self.pipeline, self.sm5 as u8, self.sm6 as u8, self.gigabytes)
    }
    fn from_line(line: &str) -> Option<Game> {
        let f: Vec<&str> = line.split('\t').collect();
        let [engine, version, pipeline, sm5, sm6, size] = f.as_slice() else { return None };
        Some(Game { engine: engine.to_string(), version: version.to_string(), pipeline: pipeline.to_string(), sm5: *sm5 == "1", sm6: *sm6 == "1", gigabytes: size.parse().ok()? })
    }

    /// How much work a picture is, where 1 is a usual DirectX 11 game.
    fn weight(&self, api: &str) -> f64 {
        let large = if self.gigabytes > 60.0 { 0.6 } else if self.gigabytes > 25.0 { 0.3 } else { 0.0 };
        let base = match (self.engine.as_str(), api) {
            ("light", _) => return 0.1,
            ("unreal", _) if self.major() >= 5 || (self.sm6 && !self.sm5) => 2.6,
            ("unreal", "dx12") => 1.6,
            ("unreal", _) => 1.2,
            ("unity", _) => match self.pipeline.as_str() { "hd" => 2.0, "universal" => 0.8, _ => 0.6 },
            (_, "dx12") => 2.0,
            (_, "dx11" | "vulkan") => 1.0,
            (_, "dx10") => 0.7,
            _ => return 0.3,
        };
        base + large
    }

    fn text(&self, api: &str) -> String {
        let engine = match (self.engine.as_str(), self.version.as_str()) {
            ("unreal", "") => "Unreal Engine".into(), ("unreal", v) => format!("Unreal Engine {v}"),
            ("unity", "") => "Unity".into(), ("unity", v) => format!("Unity {v}"),
            ("light", _) => "A light engine".into(), _ => String::new(),
        };
        let api = match api { "dx12" => "DirectX 12", "dx11" => "DirectX 11", "dx10" => "DirectX 10", "dx9" => "DirectX 9", "dx8" => "DirectX 8", "dx7" => "DirectX 7", "vulkan" => "Vulkan", "opengl" => "OpenGL", _ => "" };
        let size = if self.gigabytes >= 0.1 { format!("{:.*} GB", if self.gigabytes < 10.0 { 1 } else { 0 }, self.gigabytes) } else { String::new() };
        let all: Vec<String> = [engine, api.into(), size].into_iter().filter(|s| !s.is_empty()).collect();
        if all.is_empty() { "Nothing known yet".into() } else { all.join(", ") }
    }
}

/// Goes through a file and calls `see` with overlapping pieces of it.
fn pieces(file: &Path, most: u64, tail: bool, mut see: impl FnMut(&[u8])) {
    use std::io::{Seek, SeekFrom};
    const EDGE: usize = 256;
    let Ok(mut f) = fs::File::open(file) else { return };
    let size = f.metadata().map(|m| m.len()).unwrap_or(0);
    if tail && size > most { let _ = f.seek(SeekFrom::Start(size - most)); }
    let (mut buffer, mut kept, mut left) = (vec![0u8; (1 << 20) + EDGE], 0, most);
    while left > 0 {
        let Ok(n) = f.read(&mut buffer[kept..]) else { return };
        if n == 0 { return; }
        let all = kept + n;
        see(&buffer[..all]);
        kept = all.min(EDGE);
        buffer.copy_within(all - kept..all, 0);
        left = left.saturating_sub(n as u64);
    }
}

fn find<'a>(hay: &'a [u8], needle: &'a [u8]) -> impl Iterator<Item = usize> + 'a {
    let mut from = 0;
    std::iter::from_fn(move || {
        while let Some(at) = hay[from..].iter().position(|b| *b == needle[0]) {
            let at = from + at;
            from = at + 1;
            if hay[at..].starts_with(needle) { return Some(at); }
        }
        None
    })
}

/// "4.27" or "5.3" after Unreal's build name, "++UE4+Release-4.27", which its
/// programs hold in plain or in wide letters.
fn unreal_version(program: &Path) -> String {
    let mut best = String::new();
    pieces(program, 600 << 20, false, |part| {
        if !best.is_empty() { return; }
        for wide in [false, true] {
            let step = if wide { 2 } else { 1 };
            let name: Vec<u8> = b"+Release-".iter().flat_map(|b| if wide { vec![*b, 0] } else { vec![*b] }).collect();
            for at in find(part, &name) {
                let text: String = part[at + name.len()..].iter().step_by(step).take(5).map(|b| *b as char).take_while(|c| c.is_ascii_digit() || *c == '.').collect();
                let mut n = text.split('.').map(|p| p.parse::<u32>());
                if let (Some(Ok(a @ 4..=6)), Some(Ok(b @ 0..=30))) = (n.next(), n.next()) { best = format!("{a}.{b}"); return; }
            }
        }
    });
    best
}

/// "2021.3" out of "2021.3.16f1".
fn unity_version(dir: &Path, data: &Path) -> String {
    let mut best = String::new();
    for (file, most) in [(data.join("globalgamemanagers"), 4096), (data.join("mainData"), 4096), (data.join("data.unity3d"), 4096), (dir.join("UnityPlayer.dll"), 60 << 20)] {
        pieces(&file, most, false, |part| {
            if !best.is_empty() { return; }
            for (at, _) in part.windows(2).enumerate().filter(|(_, w)| w[1] == b'.' && w[0].is_ascii_digit()) {
                let start = part[..at + 1].iter().rposition(|b| !b.is_ascii_digit()).map_or(0, |p| p + 1);
                let text: String = part[start..].iter().take(16).map(|b| *b as char).take_while(|c| c.is_ascii_alphanumeric() || *c == '.').collect();
                let n: Vec<&str> = text.split('.').collect();
                let third = |t: &str| t.trim_start_matches(|c: char| c.is_ascii_digit()).trim_start_matches(['f', 'p', 'b', 'a']).chars().all(|c| c.is_ascii_digit()) && t.contains(['f', 'p', 'b', 'a']);
                if let [a, b, c] = n.as_slice() {
                    if a.parse::<u32>().is_ok_and(|a| matches!(a, 4 | 5 | 2017..=2030 | 6000..=6999)) && b.parse::<u32>().is_ok() && third(c) { best = format!("{a}.{b}"); return; }
                }
            }
        });
        if !best.is_empty() { break; }
    }
    best.strip_prefix("6000.").map_or(best.clone(), |rest| format!("6.{rest}"))
}

fn walk(dir: &Path, deep: usize, left: &mut usize, see: &mut impl FnMut(&Path, u64)) {
    let Ok(all) = fs::read_dir(dir) else { return };
    for e in all.flatten() {
        if *left == 0 { return; }
        *left -= 1;
        let Ok(kind) = e.file_type() else { continue };
        if kind.is_dir() { if deep > 0 { walk(&e.path(), deep - 1, left, see); } }
        else if kind.is_file() { see(&e.path(), e.metadata().map(|m| m.len()).unwrap_or(0)); }
    }
}

/// What can be told about a game from its files alone.
pub fn look_at(program: &Path, root: &Path, engine: &str) -> Game {
    let mut game = Game { engine: engine.into(), ..Game::default() };
    let dir = program.parent().unwrap_or(root);
    let (mut bytes, mut containers, mut light, mut shipping) = (0u64, Vec::new(), false, None);
    walk(root, 9, &mut 60_000, &mut |file, size| {
        bytes += size;
        let name = file.file_name().map(|n| n.to_string_lossy().to_lowercase()).unwrap_or_default();
        let ext = name.rsplit('.').next().unwrap_or("");
        if ext == "utoc" || ext == "pak" { containers.push((file.to_path_buf(), size)); }
        if name.ends_with("-shipping.exe") { shipping = Some(file.to_path_buf()); }
        light |= matches!(name.as_str(), "data.win" | "game.rgss3a" | "game.rgss2a" | "rpg_core.js" | "rmmz_core.js" | "renpy.py" | "script.rpa") || ext == "pck";
    });
    game.gigabytes = (bytes as f64 / 1e9 * 10.0).round() / 10.0;
    match engine {
        "unreal" => {
            game.version = unreal_version(shipping.as_deref().unwrap_or(program));
            // The list of files is at the end of a .pak, and all there is in a .utoc.
            containers.sort_by_key(|c| std::cmp::Reverse(c.1));
            for (file, _) in containers.iter().take(12) {
                let pak = file.extension().is_some_and(|e| e.eq_ignore_ascii_case("pak"));
                pieces(file, if pak { 24 << 20 } else { 64 << 20 }, pak, |part| {
                    if !game.sm5 { game.sm5 = find(part, b"PCD3D_SM5").next().is_some(); }
                    if !game.sm6 { game.sm6 = find(part, b"PCD3D_SM6").next().is_some(); }
                });
                if game.sm5 && game.sm6 { break; }
            }
        }
        "unity" => {
            let stem = program.file_stem().map(|s| s.to_string_lossy().into_owned()).unwrap_or_default();
            let data = dir.join(format!("{stem}_Data"));
            game.version = unity_version(dir, &data);
            let list = fs::read_to_string(data.join("ScriptingAssemblies.json")).unwrap_or_default();
            let has = |n: &str| list.contains(n) || data.join("Managed").join(format!("{n}.dll")).exists();
            if has("Unity.RenderPipelines.HighDefinition.Runtime") { game.pipeline = "hd".into(); }
            else if has("Unity.RenderPipelines.Universal.Runtime") { game.pipeline = "universal".into(); }
        }
        _ => if light { game.engine = "light".into(); },
    }
    game
}

// ------------------------------------------------------------------ the plan

/// What Winepress knows apart from the files: the usual engine for this game, if
/// another one is possible too, and how its own engine did in the speed test.
#[derive(Clone, Debug, Default)]
pub struct Known<'a> { pub api: &'a str, pub mode: &'a str, pub two_ways: bool, pub own_works: bool, pub own12: bool, pub fps: &'a str }

#[derive(Clone, Debug, PartialEq)]
pub struct Plan {
    /// dx11 (the Winepress engine), straight (the same, as DirectX 12), dx12 (Apple's),
    /// or nothing where there is no choice; `sure` if the other one is out.
    pub way: &'static str,
    pub sure: bool,
    /// From 1, the full picture, to 3, the smallest.
    pub level: u32,
    pub why: Vec<(&'static str, String)>,
}

pub fn plan(mac: &Mac, game: &Game, known: &Known) -> Plan {
    let mut why = vec![("Your Mac", mac.text()), ("This game", game.text(known.api))];
    let old_unreal = game.engine == "unreal" && game.major() == 4;
    let (way, sure, engine) = if !known.two_ways {
        let engine = match known.mode {
            "dxmt" if !known.fps.is_empty() => format!("The Winepress engine. It reached {} FPS in the test on this Mac.", known.fps),
            "dxmt" => "The Winepress engine, made for DirectX 10, 11 and 12.".into(),
            "d3dmetal" => "Apple D3DMetal, the one that knows DirectX 12.".into(),
            "dxvk" if !known.fps.is_empty() => format!("DXVK. It was the fastest in the test on this Mac, with {} FPS.", known.fps),
            "dxvk" => "DXVK, as chosen.".into(),
            "d9vk" => "D9VK, the fastest for DirectX 8 and 9.".into(),
            _ => "WineD3D, which suits old games.".into(),
        };
        ("", true, engine)
    } else if known.own12 && (game.sm6 && !game.sm5 || !matches!(game.engine.as_str(), "unreal" | "unity")) {
        ("straight", false, "The Winepress engine, straight from DirectX 12 to Metal. If the first session is slow, Apple’s engine gets its turn, and the faster one stays.".into())
    } else if game.sm6 && !game.sm5 {
        ("dx12", true, "Apple D3DMetal, because this game only brings shaders for DirectX 12.".into())
    } else if known.own_works && (old_unreal || game.engine == "unity" || (game.sm5 && !game.sm6)) {
        ("dx11", false, "The Winepress engine through DirectX 11, which costs the processor less. If the first session is slow, DirectX 12 gets its turn, and the faster one stays.".into())
    } else {
        ("dx12", false, "Apple D3DMetal through DirectX 12. If the first session is slow, the Winepress engine gets its turn, and the faster one stays.".into())
    };
    why.push(("Engine", engine));

    let pixels = (mac.width as f64 * mac.height as f64 / 1e6).max(0.5);
    let room = mac.power() / pixels / game.weight(known.api);
    let mut level = if room >= 4.0 { 1 } else if room >= 2.4 { 2 } else { 3 };
    // Heavy games ask much of the processor too, and the first chips have the slowest.
    if game.weight(known.api) >= 2.0 && mac.generation() == 1 && level == 2 { level = 3; }
    let picture = match level {
        1 => "Full size. This Mac has power to spare for it.",
        2 => "Slightly smaller, for a steady frame rate. The upscaler brings back much of what that costs.",
        _ => "Smaller, because this game asks a lot of this Mac. The upscaler brings back much of what that costs.",
    };
    why.push(("Picture", picture.into()));
    if mac.low_power { why.push(("Low Power Mode", "On, so this Mac runs at about half its speed. The picture is lighter until it is off.".into())); }
    else if mac.hot { why.push(("Temperature", "This Mac is hot and slows itself down. The picture is lighter until it cooled off.".into())); }
    else if mac.battery { why.push(("Battery", "Plugged in, games run longer at full speed.".into())); }
    Plan { way, sure, level, why }
}

/// `plan PROGRAM ROOT ENGINE API MODE TWO_WAYS OWN_WORKS FPS MEMORY-FILE`; OWN_WORKS is 12 if it knows DirectX 12 too
pub fn main(args: &[&str]) -> i32 {
    let [program, root, engine, api, mode, two_ways, own_works, fps, cache] = args else { return 2 };
    let program = Path::new(program);
    // Reading a large game takes a moment, so what was found is kept.
    let stamp = fs::metadata(program).ok().and_then(|m| Some(format!("2 {} {} {}", m.len(), m.modified().ok()?.duration_since(std::time::UNIX_EPOCH).ok()?.as_secs(), program.display()))).unwrap_or_default();
    let kept = fs::read_to_string(cache).unwrap_or_default();
    let game = match kept.split_once('\n') {
        Some((s, line)) if s == stamp && !stamp.is_empty() => Game::from_line(line.trim_end_matches('\n')),
        _ => None,
    };
    let game = game.unwrap_or_else(|| {
        let g = look_at(program, Path::new(root), engine);
        let _ = fs::write(cache, format!("{stamp}\n{}\n", g.line()));
        g
    });
    let p = plan(&crate::screen::mac(), &game, &Known { api, mode, two_ways: *two_ways == "1", own_works: *own_works != "0", own12: *own_works == "12", fps });
    println!("WAY {}{}", if p.way.is_empty() { "-" } else { p.way }, if p.sure { " sure" } else { "" });
    println!("LEVEL {}", p.level);
    for (title, text) in &p.why { println!("WHY {title}\t{text}"); }
    0
}

#[cfg(test)]
mod tests {
    use super::*;

    fn mac(chip: &str, cores: u32, memory: u32, width: u32, height: u32) -> Mac {
        Mac { chip: chip.into(), cores, memory, width, height, hertz: 60, ..Mac::default() }
    }
    fn unreal(version: &str, sm5: bool, sm6: bool) -> Game { Game { engine: "unreal".into(), version: version.into(), sm5, sm6, gigabytes: 9.0, ..Game::default() } }
    const DX12: Known = Known { api: "dx12", mode: "d3dmetal", two_ways: true, own_works: true, own12: false, fps: "" };

    #[test]
    fn picks_the_engine_for_the_game() {
        let m1 = mac("Apple M1", 8, 16, 1440, 900);
        let way = |g: &Game, k: &Known| { let p = plan(&m1, g, k); (p.way, p.sure) };
        assert_eq!(way(&unreal("4.27", true, false), &DX12), ("dx11", false));
        assert_eq!(way(&unreal("4.27", false, false), &DX12), ("dx11", false), "encrypted lists of files say nothing");
        assert_eq!(way(&unreal("5.3", true, true), &DX12), ("dx12", false));
        assert_eq!(way(&unreal("5.3", false, true), &DX12), ("dx12", true));
        assert_eq!(way(&unreal("", false, false), &DX12), ("dx12", false));
        assert_eq!(way(&unreal("4.27", true, false), &Known { own_works: false, ..DX12 }), ("dx12", false));
        let own = Known { own12: true, ..DX12 };
        assert_eq!(way(&Game::default(), &own), ("straight", false));
        assert_eq!(way(&Game::default(), &DX12), ("dx12", false));
        assert_eq!(way(&unreal("5.3", false, true), &own), ("straight", false));
        assert_eq!(way(&unreal("4.27", true, false), &own), ("dx11", false), "its DirectX 11 half costs less");
        assert_eq!(way(&unreal("4.27", true, false), &Known { two_ways: false, ..DX12 }), ("", true));
    }

    #[test]
    fn stronger_macs_and_lighter_games_get_a_nicer_picture() {
        let level = |m: &Mac, g: &Game, api: &'static str| plan(m, g, &Known { api, ..DX12 }).level;
        let (m1, m1max, m4max) = (mac("Apple M1", 8, 16, 1440, 900), mac("Apple M1 Max", 32, 32, 1728, 1117), mac("Apple M4 Max", 40, 64, 1728, 1117));
        let (ue4, ue5) = (unreal("4.27", true, false), unreal("5.3", true, true));
        assert_eq!([level(&m1, &ue4, "dx12"), level(&m1max, &ue4, "dx12"), level(&m4max, &ue5, "dx12")], [2, 1, 1]);
        assert_eq!(level(&m1, &ue5, "dx12"), 3);
        assert_eq!(level(&mac("Apple M1", 8, 16, 3840, 2160), &ue5, "dx12"), 3);
        for (e, api) in [("light", "dx11"), ("", "dx9"), ("unity", "dx11")] { assert_eq!(level(&m1, &Game { engine: e.into(), ..Game::default() }, api), 1, "{e} {api}"); }
        // Never a nicer picture on a weaker Mac, a larger screen or for a heavier game.
        for g in [&ue4, &ue5] { for api in ["dx11", "dx12"] {
            let all: Vec<u32> = [7, 8, 10, 16, 24, 32, 60].iter().map(|c| level(&mac("Apple M2", *c, 16, 1728, 1117), g, api)).collect();
            assert!(all.windows(2).all(|w| w[0] >= w[1]), "{all:?}");
            let all: Vec<u32> = [1280, 1440, 1728, 2560, 3840].iter().map(|w| level(&mac("Apple M3", 10, 16, *w, w * 9 / 16), g, api)).collect();
            assert!(all.windows(2).all(|w| w[0] <= w[1]), "{all:?}");
        } }
        let tired = Mac { low_power: true, ..m1.clone() };
        assert!(level(&tired, &ue4, "dx12") > level(&m1, &ue4, "dx12"));
        assert!(plan(&tired, &ue4, &DX12).why.iter().any(|w| w.0 == "Low Power Mode"));
    }

    #[test]
    fn knows_the_chips() {
        assert_eq!(mac("Apple M1", 0, 0, 1, 1).power(), 8.0);
        assert!(mac("Apple M5 Pro", 0, 0, 1, 1).power() > mac("Apple M1 Pro", 0, 0, 1, 1).power());
        assert_eq!((mac("Apple A18 Pro", 5, 8, 1, 1).generation(), mac("", 0, 0, 1, 1).generation(), mac("Apple M12", 0, 0, 1, 1).generation()), (4, 1, 12));
    }

    #[test]
    fn reads_games() {
        let d = std::env::temp_dir().join(format!("winepress-plan-{}", std::process::id()));
        let _ = fs::remove_dir_all(&d);
        let make = |p: &str, b: &[u8]| { let f = d.join(p); fs::create_dir_all(f.parent().unwrap()).unwrap(); fs::write(&f, b).unwrap(); f };
        let wide: Vec<u8> = "++Quest+Release-4.27-CL-0".encode_utf16().flat_map(u16::to_le_bytes).collect();
        // Across the border of two pieces, too.
        for pad in [100, (1 << 20) + 256 - 20, (1 << 20) + 230] {
            let exe = make("u/Game/Binaries/Win64/Game-Win64-Shipping.exe", &[vec![b'+'; pad], wide.clone(), vec![0; 5000]].concat());
            assert_eq!(unreal_version(&exe), "4.27", "{pad}");
        }
        assert_eq!(unreal_version(&make("x.exe", b"++UE5+Release-5.4 +Release-x +Release-99.1")), "5.4");
        assert_eq!(unreal_version(&make("y.exe", b"+Release-1.2.3 +Release-")), "");
        make("u/Game/Content/Paks/a.pak", &[vec![0; 9000], b"/ShaderArchive-Game-PCD3D_SM5.ushaderbytecode".to_vec()].concat());
        let g = look_at(&d.join("u/Game.exe"), &d.join("u"), "unreal");
        assert_eq!((g.version.as_str(), g.sm5, g.sm6), ("4.27", true, false));
        assert_eq!(Game::from_line(&g.line()), Some(g));
        let exe = make("n/Toy.exe", b"MZ");
        make("n/Toy_Data/globalgamemanagers", b"\0\0\x162021.3.16f1\0junk 1.2");
        make("n/Toy_Data/ScriptingAssemblies.json", b"{\"names\":[\"Unity.RenderPipelines.HighDefinition.Runtime.dll\"]}");
        let g = look_at(&exe, &d.join("n"), "unity");
        assert_eq!((g.version.as_str(), g.pipeline.as_str()), ("2021.3", "hd"));
        make("n/Toy_Data/globalgamemanagers", b"6000.0.32f1\0"); assert_eq!(look_at(&exe, &d.join("n"), "unity").version, "6.0");
        make("m/data.win", b"x"); let exe = make("m/m.exe", b"MZ");
        assert_eq!(look_at(&exe, &d.join("m"), "").engine, "light");
        assert_eq!(look_at(&d.join("gone.exe"), &d.join("gone"), "unreal"), Game { engine: "unreal".into(), ..Game::default() });
        assert_eq!(Game::from_line("odd"), None);
        fs::remove_dir_all(d).unwrap();
    }
}
