//! Works out what a dropped file or folder is, judging by content, not by name.
//!
//! The `winepress` script calls this as `Winepress inspect COMMAND ...` and reads
//! tab-separated lines back. Only `trash` changes anything.

use std::{
    collections::HashSet,
    env, fs,
    fs::File,
    io::{BufWriter, Read, Seek, SeekFrom, Write},
    path::{Path, PathBuf},
    time::{Duration, SystemTime},
};

use serde_json::Value;

const MB: usize = 1 << 20;

pub fn main(args: &[String]) -> i32 {
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    match args.as_slice() {
        ["file", path] => {
            let (kind, path, extra) = identify(Path::new(path));
            row(&[&kind, &path.to_string_lossy(), &extra]);
        }
        ["folder", dir, hint] => print_folder(Path::new(dir), hint),
        ["programs", dir] => {
            for p in survey(Path::new(dir), "").programs {
                row(&["program", &p.path.to_string_lossy(), &p.name, "", ""]);
            }
        }
        ["shortcuts", drive, minutes] => print_shortcuts(Path::new(drive), minutes.parse().unwrap_or(0)),
        ["screen", rest @ ..] => return crate::screen::main(rest),
        ["plan", rest @ ..] => return crate::plan::main(rest),
        ["quit", name] => return i32::from(!crate::screen::quit(name)),
        ["power"] => println!("{}", if crate::screen::low_power() { "low" } else { "normal" }),
        ["unreal", local, project, level] => {
            if let Err(e) = crate::unreal::tune(Path::new(local), project, level) {
                eprintln!("Error: could not tune this game: {e}");
                return 1;
            }
        }
        ["icon", program, to] => return i32::from(crate::icon::icon(Path::new(program)).is_none_or(|i| fs::write(to, i).is_err())),
        ["crash", report] => println!("{}", fs::read_to_string(report).ok().and_then(|r| crate::icon::crash(&r)).unwrap_or_default()),
        ["args", line] => split_args(line).iter().for_each(|a| println!("{a}")),
        ["original", app] => match original(app) { Some(path) => println!("{path}"), None => return 1 },
        ["trash", path] => {
            if let Err(e) = trash(Path::new(path)) {
                eprintln!("Error: could not move to the Trash: {e}");
                return 1;
            }
        }
        ["iso", from, to, layout] => {
            if let Err(e) = write_iso(Path::new(from), Path::new(to), layout) {
                eprintln!("Error: could not read the disc image: {e}");
                return 1;
            }
        }
        _ => {
            eprintln!("usage: inspect file|folder|programs|shortcuts|iso ...");
            return 2;
        }
    }
    0
}

/// Prints one result. Names holding a tab or newline would break the format.
fn row(fields: &[&str]) {
    if fields.iter().all(|f| !f.contains(['\t', '\n', '\r'])) {
        println!("{}", fields.join("\t"));
    }
}

// ------------------------------------------------------------------- helpers

/// Splits launch options as Windows does: quotes group words, and a backslash
/// is part of a path.
fn split_args(line: &str) -> Vec<String> {
    let (mut all, mut word, mut quoted, mut started) = (Vec::new(), String::new(), false, false);
    for c in line.chars() {
        match c {
            '"' => (quoted, started) = (!quoted, true),
            c if c.is_whitespace() && !quoted => {
                if started {
                    all.push(std::mem::take(&mut word));
                }
                started = false;
            }
            c => {
                word.push(c);
                started = true;
            }
        }
    }
    if started {
        all.push(word);
    }
    all
}

fn read_at(path: &Path, start: u64, len: usize) -> Vec<u8> {
    let mut data = Vec::new();
    if let Ok(mut file) = File::open(path) {
        if file.seek(SeekFrom::Start(start)).is_ok() {
            let _ = file.take(len as u64).read_to_end(&mut data);
        }
    }
    data
}

fn find(data: &[u8], needle: &[u8]) -> Option<usize> {
    data.windows(needle.len()).position(|w| w == needle)
}

fn u16_at(data: &[u8], at: usize) -> Option<usize> {
    Some(u16::from_le_bytes(data.get(at..at.checked_add(2)?)?.try_into().ok()?) as usize)
}

fn u32_at(data: &[u8], at: usize) -> Option<usize> {
    Some(u32::from_le_bytes(data.get(at..at.checked_add(4)?)?.try_into().ok()?) as usize)
}

fn file_name(path: &Path) -> String {
    path.file_name().unwrap_or_default().to_string_lossy().into_owned()
}

fn stem(path: &Path) -> String {
    path.file_stem().unwrap_or_default().to_string_lossy().into_owned()
}

fn extension(path: &Path) -> String {
    path.extension().unwrap_or_default().to_string_lossy().to_lowercase()
}

/// Letters and digits only, in lower case, for loose comparisons.
fn squash(text: &str) -> String {
    text.chars().filter(|c| c.is_alphanumeric()).flat_map(char::to_lowercase).collect()
}

/// The entry of `dir` called `name`, whatever its upper and lower case.
fn entry(dir: &Path, name: &str) -> Option<PathBuf> {
    let direct = dir.join(name);
    if direct.exists() {
        return Some(direct);
    }
    let name = name.to_lowercase();
    fs::read_dir(dir).ok()?.flatten().find(|e| e.file_name().to_string_lossy().to_lowercase() == name).map(|e| e.path())
}

/// Follows a Windows path below `base`; refuses to climb out of it.
fn windows_path(base: &Path, path: &str) -> Option<PathBuf> {
    let mut at = base.to_path_buf();
    for part in path.split(['\\', '/']).filter(|p| !p.is_empty() && *p != ".") {
        if part == ".." {
            return None;
        }
        at = entry(&at, part)?;
    }
    Some(at)
}

// ---------------------------------------------------------- Windows programs

#[derive(Default)]
struct Program {
    dos: bool,
    dll: bool,
    x64: bool,
    arm: bool,
    window: bool,
    graphics: bool,
    installer: bool,
    self_extracting: bool,
    product: String,
}

const GRAPHICS: [&str; 10] = ["d3d", "ddraw", "dxgi", "opengl32", "vulkan-1", "sdl", "xinput", "dinput", "unityplayer", "glfw"];

fn read_program(path: &Path) -> Option<Program> {
    let head = read_at(path, 0, 8 * MB);
    if !head.starts_with(b"MZ") {
        return None;
    }
    let mut program = Program::default();
    let pe = u32_at(&head, 0x3c).unwrap_or(0);
    if pe == 0 || head.get(pe..pe + 4) != Some(b"PE\0\0") {
        // 16-bit Windows ("NE") cannot run here either, so it counts as DOS.
        program.dos = true;
        return Some(program);
    }
    let machine = u16_at(&head, pe + 4)?;
    (program.x64, program.arm) = (machine == 0x8664, machine == 0xaa64);
    program.dll = u16_at(&head, pe + 22)? & 0x2000 != 0;
    let optional = pe + 24;
    program.window = u16_at(&head, optional + 68)? == 2;
    let directories = optional + if u16_at(&head, optional)? == 0x20b { 112 } else { 96 };

    // Sections: (address, size in the file, position in the file, name)
    let table = optional + u16_at(&head, pe + 20)?;
    let mut sections = Vec::new();
    for i in 0..u16_at(&head, pe + 6)?.min(96) {
        let at = table + i * 40;
        let name = head.get(at..at + 8)?.to_vec();
        sections.push((u32_at(&head, at + 12)?, u32_at(&head, at + 16)?, u32_at(&head, at + 20)?, name));
    }
    let position = |address: usize| sections.iter().find(|s| address >= s.0 && address - s.0 < s.1).map(|s| s.2 + address - s.0);

    if let Some(imports) = u32_at(&head, directories + 8).and_then(position) {
        for i in 0..200 {
            let Some(name) = u32_at(&head, imports + i * 20 + 12).filter(|n| *n != 0).and_then(position) else { break };
            let Some(text) = head.get(name..(name + 40).min(head.len())) else { break };
            let text = String::from_utf8_lossy(text).to_lowercase();
            program.graphics |= GRAPHICS.iter().any(|g| text.starts_with(g));
        }
    }

    // Whatever follows the last section is a payload added by an installer or packer.
    let end = sections.iter().map(|s| s.2 + s.1).max().unwrap_or(0) as u64;
    let payload = read_at(path, end, 64 * 1024);
    let resources = sections.iter().find(|s| s.3.starts_with(b".rsrc")).map(|s| read_at(path, s.2 as u64, s.1.min(8 * MB))).unwrap_or_default();
    let has = |needle: &[u8]| find(&head, needle).is_some() || find(&resources, needle).is_some();
    program.installer = find(&payload[..payload.len().min(4096)], b"NullsoftInst").is_some()
        || sections.iter().any(|s| s.3.starts_with(b".wixburn") || s.3.starts_with(b"_winzip_"))
        || has(b"JR.Inno.Setup")
        || has(b"Inno Setup Setup Data")
        || has(b"InstallShield")
        || has(b"Wise Installation")
        || has(b"BitRock Installer")
        || has(b"Setup Factory");
    // A zip does not count: engines such as LÖVE append the game itself that way.
    program.self_extracting = !program.installer
        && (payload.starts_with(b"Rar!\x1a\x07") || payload.starts_with(b"7z\xbc\xaf\x27\x1c") || payload.starts_with(b";!@Install@!UTF-8!"));
    program.product = version_text(&resources, "ProductName");
    let about = version_text(&resources, "FileDescription").to_lowercase();
    program.installer |= about.ends_with(" setup") || about.ends_with(" installer") || about == "setup" || about == "installer" || about.starts_with("setup launcher");
    Some(program)
}

/// A value such as ProductName from a program's version details.
fn version_text(resources: &[u8], key: &str) -> String {
    let wide: Vec<u8> = key.encode_utf16().chain([0]).flat_map(u16::to_le_bytes).collect();
    let Some(at) = find(resources, &wide) else { return String::new() };
    let units: Vec<u16> = resources[at + wide.len()..].chunks_exact(2).take(130).map(|c| u16::from_le_bytes([c[0], c[1]])).collect();
    let start = units.iter().take(2).take_while(|u| **u == 0).count();
    String::from_utf16_lossy(units[start..].split(|u| *u == 0).next().unwrap_or_default()).trim().to_string()
}

// ----------------------------------------------------------------- one file

const ARCHIVES: [&str; 30] = [
    "zip", "rar", "7z", "iso", "001", "tar", "gz", "tgz", "bz2", "xz", "txz", "zst", "cab", "arj", "lzh", "lha", "udf", "img", "wim", "vhd", "vhdx", "msix",
    "lzma", "tlz", "tzst", "tbz", "tbz2", "z", "squashfs", "esd",
];
const RAW_DISCS: [&str; 5] = ["bin", "img", "mdf", "nrg", "ima"];
const CONSOLE: [&str; 24] = [
    "nes", "sfc", "smc", "gb", "gbc", "gba", "nds", "3ds", "cia", "n64", "z64", "v64", "wbfs", "rvz", "wua", "nsp", "xci", "nsz", "gcm", "cso", "chd", "pbp", "vpk", "xex",
];
const PARTIAL: [&str; 9] = ["crdownload", "part", "partial", "download", "aria2", "!ut", "!qb", "opdownload", "fdmdownload"];

fn is_archive(head: &[u8]) -> bool {
    let starts = |magic: &[u8]| head.starts_with(magic);
    starts(b"PK\x03\x04") || starts(b"PK\x07\x08") || starts(b"Rar!\x1a\x07") || starts(b"7z\xbc\xaf\x27\x1c") || starts(b"MSCF") || starts(b"\x1f\x8b\x08")
        || starts(b"\xfd7zXZ") || starts(b"BZh") || starts(b"\x28\xb5\x2f\xfd") || starts(b"MSWIM\0") || starts(b"hsqs") || head.get(257..262) == Some(b"ustar")
        || head.get(32769..32774) == Some(b"BEA01")
}

/// Where the 2048 useful bytes of each sector sit in a raw disc image:
/// (first byte, distance between sectors). A plain .iso gives (0, 2048).
fn disc_layout(path: &Path) -> Option<(u64, u64)> {
    let head = read_at(path, 0, MB);
    let first = find(&head, b"\x01CD001\x01")?;
    let next = find(&head[first + 7..], b"CD001\x01")? as u64 + 6;
    let start = (first as u64).checked_sub(16 * next)?;
    [2048, 2336, 2352, 2448].contains(&next).then_some((start, next))
}

/// The first part of a multi-part archive, or None if this file is not a part.
/// The inner None means that the first part is missing.
fn first_part(path: &Path) -> Option<Option<PathBuf>> {
    let (dir, name) = (path.parent()?, file_name(path));
    let (base, ext) = name.rsplit_once('.')?;
    let lower = ext.to_lowercase();
    let digits = |s: &str| !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit());
    if lower == "rar" {
        let (title, part) = base.rsplit_once('.')?;
        let number = part.to_lowercase().strip_prefix("part")?.to_string();
        if !digits(&number) {
            return None;
        }
        return Some((1..=4).find_map(|width| entry(dir, &format!("{title}.part{:0width$}.rar", 1))));
    }
    if lower.len() == 3 && digits(&lower) {
        return Some(entry(dir, &format!("{base}.001")));
    }
    if lower.len() == 3 && digits(&lower[1..]) {
        return match lower.as_bytes()[0] {
            b'r' | b's' => Some(entry(dir, &format!("{base}.rar"))),
            b'z' => Some(entry(dir, &format!("{base}.zip"))),
            _ => None,
        };
    }
    None
}

/// All files belonging to the archive that starts at `first`.
fn parts_of(first: &Path) -> Vec<PathBuf> {
    let siblings = first.parent().and_then(|d| fs::read_dir(d).ok()).into_iter().flatten().flatten().map(|e| e.path());
    let mut parts: Vec<PathBuf> = siblings.filter(|p| p != first && first_part(p).flatten().as_deref() == Some(first)).collect();
    parts.push(first.to_path_buf());
    parts
}

/// What a file is, the file to really open (the first part of a set, the image
/// behind a .cue sheet, the installer that a data file belongs to), and details.
fn identify(path: &Path) -> (String, PathBuf, String) {
    let is = |kind: &str| (kind.to_string(), path.to_path_buf(), String::new());
    let ext = extension(path);
    if path.is_dir() {
        return if ["app", "pkg"].contains(&ext.as_str()) { is("mac") } else if ext == "download" { is("partial") } else { is("folder") };
    }
    let Ok(meta) = fs::metadata(path) else { return is("missing") };
    if PARTIAL.contains(&ext.as_str()) {
        return is("partial");
    }
    if meta.len() == 0 {
        return is("empty");
    }
    if let Some(first) = first_part(path) {
        return match first {
            Some(first) if extension(path) != "001" || first != path => ("archive".into(), first, String::new()),
            Some(_) => is("archive"),
            None => is("no-first-part"),
        };
    }
    let head = read_at(path, 0, 40 * 1024);
    if let Some(program) = read_program(path) {
        return match program {
            p if p.dos => is("dos"),
            p if p.arm => is("arm"),
            p if p.dll => is("dll"),
            p if p.self_extracting => is("archive"),
            p if p.installer || names_installer(&stem(path)) => is("installer"),
            _ => is("program"),
        };
    }
    match ext.as_str() {
        "msi" => return is("installer"),
        "bat" | "cmd" => return is("script"),
        "torrent" => return is("torrent"),
        "lnk" | "url" | "webloc" => return is("shortcut"),
        "dmg" | "pkg" => return is("mac"),
        "deb" | "rpm" | "appimage" | "flatpakref" | "x86_64" => return is("linux"),
        "apk" | "xapk" | "aab" | "ipa" => return is("phone"),
        "jar" => return is("java"),
        "com" => return is("dos"),
        e if CONSOLE.contains(&e) => return is("console"),
        "cue" | "ccd" | "mds" => {
            let dir = path.parent().unwrap_or(Path::new("."));
            let sheet = String::from_utf8_lossy(&head).into_owned();
            let named = sheet.lines().find_map(|l| l.trim().strip_prefix("FILE \"")?.split('"').next()).and_then(|n| entry(dir, n));
            let image = named.or_else(|| ["bin", "img", "mdf", "iso"].iter().find_map(|e| entry(dir, &format!("{}.{e}", stem(path)))));
            return match image {
                Some(image) if image != path => identify(&image),
                _ => is("no-image"),
            };
        }
        _ => {}
    }
    if [&b"\xcf\xfa\xed\xfe"[..], b"\xca\xfe\xba\xbe", b"xar!"].iter().any(|m| head.starts_with(m)) {
        return is("mac");
    }
    if head.starts_with(b"\x7fELF") {
        return is("linux");
    }
    if head.starts_with(b"\xd0\xcf\x11\xe0") && ext != "doc" && ext != "xls" {
        return is("installer");
    }
    match disc_layout(path) {
        Some((0, 2048)) => return is("disc"),
        Some((start, step)) => return ("raw".into(), path.to_path_buf(), format!("{start}:{step}")),
        None => {}
    }
    if is_archive(&head) {
        return is(if head.get(32769..32774) == Some(b"BEA01") { "disc" } else { "archive" });
    }
    // A data file of an installer, such as setup_game-1.bin beside setup_game.exe
    if ext == "bin" || ext == "cab" {
        let siblings = path.parent().and_then(|d| fs::read_dir(d).ok()).into_iter().flatten().flatten().map(|e| e.path());
        let own = squash(&stem(path));
        let owner = siblings.filter(|p| extension(p) == "exe" && own.starts_with(&squash(&stem(p)))).max_by_key(|p| stem(p).len());
        if let Some(owner) = owner {
            return identify(&owner);
        }
    }
    if ARCHIVES.contains(&ext.as_str()) || RAW_DISCS.contains(&ext.as_str()) {
        return is("archive"); // let the unpacker have a try
    }
    is("unknown")
}

// ----------------------------------------------------------------- a folder

fn names_installer(stem: &str) -> bool {
    let s = stem.to_lowercase();
    let word = |w: &str| s == w || [' ', '_', '-', '.'].iter().any(|c| s.starts_with(&format!("{w}{c}")) || s.ends_with(&format!("{c}{w}")));
    word("setup") || word("install") || word("installer") || s.ends_with("setup") || s.ends_with("installer")
}

/// Programs that come with games but are never the game.
fn is_junk(relative: &str) -> bool {
    let path = relative.to_lowercase().replace('\\', "/");
    let name = path.rsplit('/').next().unwrap_or_default();
    const NAMES: [&str; 30] = [
        "unins", "uninst", "vcredist", "vc_redist", "vc-redist", "dxsetup", "dxwebsetup", "directx", "dotnet", "ndp4", "windowsdesktop-runtime", "oalinst", "physx",
        "xnafx", "crash", "unitycrashhandler", "bugreport", "errorreport", "cefprocess", "cefsharp", "subprocess", "webhelper", "notification_helper", "easyanticheat",
        "beservice", "touchup", "quicksfv", "ue4prereqsetup", "ueprereqsetup", "prereq",
    ];
    const DIRS: [&str; 12] = [
        "_commonredist/", "commonredist/", "redist/", "_redist/", "redistributables/", "__installer/", "directx/", "dotnet/", "engine/extras/", "__macosx/", "acrobat/", "adobe/",
    ];
    NAMES.iter().any(|n| name.contains(n)) || DIRS.iter().any(|d| path.starts_with(d) || path.contains(&format!("/{d}")))
}

struct Candidate {
    path: PathBuf,
    name: String,
    args: String,
    workdir: String,
    depth: usize,
    score: i64,
    strong: bool,
    listed: bool, // named by a store's manifest
}

#[derive(Default)]
struct Survey {
    programs: Vec<Candidate>,
    installers: Vec<(bool, usize, u64, PathBuf)>, // certain, depth, size, path
    archives: Vec<(PathBuf, u64)>,
    autorun: bool,
    other: Option<&'static str>,
}

fn walk(dir: &Path, depth: usize, files: &mut Vec<(PathBuf, usize, u64)>, apps: &mut bool) {
    let mut entries: Vec<_> = fs::read_dir(dir).into_iter().flatten().flatten().collect();
    entries.sort_by_key(|e| e.file_name());
    for e in entries {
        let (path, Ok(kind)) = (e.path(), e.file_type()) else { continue };
        if kind.is_dir() {
            if extension(&path) == "app" && path.join("Contents").is_dir() {
                *apps = true;
            } else if depth < 14 && files.len() < 300_000 {
                walk(&path, depth + 1, files, apps);
            }
        } else if kind.is_file() && !file_name(&path).starts_with("._") {
            files.push((path, depth, e.metadata().map(|m| m.len()).unwrap_or(0)));
        }
    }
}

/// The game a GOG manifest names: (program, arguments, working folder, title).
fn gog_game(file: &Path) -> Option<(PathBuf, String, String, String)> {
    let text = fs::read_to_string(file).ok()?;
    let info: Value = serde_json::from_str(text.trim_start_matches('\u{feff}')).ok()?;
    let dir = file.parent()?;
    let tasks = info["playTasks"].as_array()?;
    let is_game = |t: &&Value| t["type"] == "FileTask" && t["path"].is_string();
    let task = tasks.iter().filter(is_game).find(|t| t["isPrimary"] == true).or_else(|| tasks.iter().find(is_game))?;
    let workdir = task["workingDir"].as_str().and_then(|w| windows_path(dir, w)).map(|p| p.to_string_lossy().into_owned()).unwrap_or_default();
    Some((windows_path(dir, task["path"].as_str()?)?, task["arguments"].as_str().unwrap_or("").to_string(), workdir, info["name"].as_str().unwrap_or("").to_string()))
}

fn survey(root: &Path, hint: &str) -> Survey {
    let (mut files, mut found, mut mac) = (Vec::new(), Survey::default(), false);
    walk(root, 0, &mut files, &mut mac);
    let title = tidy(hint);
    let gog: Vec<_> = files.iter().filter(|f| extension(&f.0) == "info" && file_name(&f.0).starts_with("goggame-")).filter_map(|f| gog_game(&f.0)).collect();
    let (mut dos, mut arm, mut linux, mut java, mut console) = (false, false, false, false, false);
    let mut unnamed = Vec::new();

    for (path, depth, size) in &files {
        let (ext, name) = (extension(path), file_name(path).to_lowercase());
        let relative = path.strip_prefix(root).unwrap_or(path).to_string_lossy().into_owned();
        found.autorun |= *depth <= 2 && name == "autorun.inf";
        java |= ext == "jar";
        linux |= ["x86_64", "x86", "appimage"].contains(&ext.as_str());
        console |= CONSOLE.contains(&ext.as_str()) || name == "system.cnf" || name == "param.sfo";
        dos |= ext == "com" && *size < 65536;
        if ext == "msi" && !is_junk(&relative) {
            found.installers.push((true, *depth, *size, path.clone()));
        } else if ext == "exe" {
            consider(root, path, *depth, *size, &title, &gog, &mut found, &mut dos, &mut arm);
        } else if *size > 64 * 1024 && *depth < 4 {
            unnamed.push((path, *depth, *size));
        }
    }
    if found.programs.is_empty() && found.installers.is_empty() {
        // Nothing called .exe. Look for a program whose name was lost, then for more archives.
        for (path, depth, size) in &unnamed {
            if read_at(path, 0, 2) == b"MZ" && !["dll", "sys", "ocx", "drv", "scr", "cpl", "ax"].contains(&extension(path).as_str()) {
                consider(root, path, *depth, *size, &title, &gog, &mut found, &mut dos, &mut arm);
            }
        }
    }
    let (mut seen, mut incomplete) = (HashSet::new(), false);
    for (path, _, size) in &unnamed {
        let known = first_part(path).is_some() || ["cue", "mds", "ccd"].contains(&extension(path).as_str());
        if known || ["zip", "rar", "7z", "iso", "bin", "img", "mdf", "nrg", "tar", "gz", "xz", "cab"].contains(&extension(path).as_str()) || is_archive(&read_at(path, 0, 300)) {
            let (kind, first, _) = identify(path);
            incomplete |= kind == "no-first-part";
            if ["archive", "disc", "raw"].contains(&kind.as_str()) && seen.insert(first.clone()) {
                let size = parts_of(&first).iter().filter_map(|p| fs::metadata(p).ok()).map(|m| m.len()).sum::<u64>().max(*size);
                found.archives.push((first, size));
            }
        }
    }
    found.programs.sort_by(|a, b| b.score.cmp(&a.score).then(a.path.cmp(&b.path)));
    // Confirmed installers first, then the shallowest, then real "setup" names, then the biggest.
    found.installers.sort_by_key(|i| (!i.0, i.1, !names_installer(&stem(&i.3)), u64::MAX - i.2));
    found.other = [(incomplete, "no-first-part"), (dos, "dos"), (mac, "mac"), (arm, "arm"), (console, "console"), (linux, "linux"), (java, "java")].iter().find(|o| o.0).map(|o| o.1);
    found
}

#[allow(clippy::too_many_arguments)]
fn consider(root: &Path, path: &Path, depth: usize, size: u64, title: &str, gog: &[(PathBuf, String, String, String)], found: &mut Survey, dos: &mut bool, arm: &mut bool) {
    let relative = path.strip_prefix(root).unwrap_or(path).to_string_lossy().into_owned();
    let Some(program) = read_program(path).filter(|p| !p.dll) else { return };
    let manifest = gog.iter().find(|g| g.0 == path);
    *dos |= program.dos;
    *arm |= program.arm;
    if program.dos || program.arm || (is_junk(&relative) && manifest.is_none()) {
        return;
    }
    let (name, dir) = (stem(path), path.parent().unwrap_or(root));
    if program.self_extracting {
        found.archives.push((path.to_path_buf(), size));
        return;
    }
    if manifest.is_none() && (program.installer || names_installer(&name)) {
        // InstallShield keeps its data in cabinets beside a plain setup.exe.
        let certain = program.installer || entry(dir, "data1.cab").is_some();
        found.installers.push((certain, depth, size, path.to_path_buf()));
        return;
    }

    let mut score = -6 * depth as i64 + (size / 65536 + 1).ilog2().min(10) as i64;
    let mut strong = program.graphics;
    let engine = dir.join(format!("{name}_Data")).is_dir()
        || dir.join(format!("{name}.pck")).is_file()
        || dir.join(&name).join("Binaries").is_dir()
        || (dir.join("Engine").is_dir() && depth <= 1);
    if engine {
        score += 45;
        strong = true;
    }
    if manifest.is_some() {
        score += 200;
        strong = true;
    }
    score += 15 * program.graphics as i64 + 3 * program.x64 as i64 + if program.window { 5 } else { -15 };
    let (own, lower) = (squash(&name), name.to_lowercase());
    let resembles = |other: &str| {
        let short = squash(other);
        let initials: String = other.split_whitespace().filter_map(|w| w.chars().next()).flat_map(char::to_lowercase).collect();
        own.len() >= 3 && short.len() >= 3 && (own.contains(&short) || short.contains(&own)) || initials.len() >= 3 && own.starts_with(&initials)
    };
    if resembles(title) || resembles(&file_name(dir)) {
        score += 20;
    }
    for (word, cost) in [
        ("launcher", 8), ("config", 35), ("settings", 35), ("setup", 35), ("benchmark", 30), ("editor", 35), ("server", 35), ("dedicated", 35), ("tool", 30), ("dosbox", 30),
        ("updater", 40), ("patch", 30), ("autorun", 40), ("autoplay", 40), ("register", 40), ("helper", 40), ("test", 20), ("7z", 40), ("unrar", 40), ("ffmpeg", 40), ("python", 40),
        ("readme", 40), ("manual", 40), ("report", 40), ("checksum", 60), ("md5", 60), ("sfv", 60),
    ] {
        if lower.contains(word) {
            score -= cost;
        }
    }
    let product = Some(program.product).filter(|p| is_title(p));
    let folder = Some(title.to_string()).filter(|t| !t.is_empty());
    let given = manifest.map(|g| g.3.clone()).filter(|n| !n.is_empty());
    let (args, workdir) = manifest.map(|g| (g.1.clone(), g.2.clone())).unwrap_or_default();
    let name = given.or(product).or(folder).unwrap_or_else(|| tidy(&name));
    found.programs.push(Candidate { path: path.to_path_buf(), name, args, workdir, depth, score, strong, listed: manifest.is_some() });
}

/// Whether a program's ProductName is a real title, not its engine's default.
fn is_title(name: &str) -> bool {
    let n = name.to_lowercase();
    name.chars().count() > 2 && name.len() < 60 && !name.contains('$') && !name.contains('<')
        && !["unity", "unreal", "bootstrap", "electron", "microsoft", "todo", "application", "nw.js", "nwjs", "chromium", "sdl", "java", "godot engine", "product name", "game", "launcher"]
            .iter()
            .any(|bad| n == *bad || n.starts_with(&format!("{bad} ")) || n.starts_with("bootstrappackaged"))
}

/// A readable title from a download's name: "My.Game.v1.2-WIN64" gives "My Game".
fn tidy(name: &str) -> String {
    let mut plain = String::new();
    let mut nested = 0;
    let chars: Vec<char> = name.chars().collect();
    let digit = |i: Option<usize>| i.and_then(|i| chars.get(i)).is_some_and(char::is_ascii_digit);
    for (i, &c) in chars.iter().enumerate() {
        match c {
            '[' | '(' | '{' => nested += 1,
            ']' | ')' | '}' => nested -= 1,
            _ if nested > 0 => {}
            '_' | '+' => plain.push(' '),
            '.' if !name.contains(' ') && !(digit(i.checked_sub(1)) && digit(Some(i + 1))) => plain.push(' '),
            _ => plain.push(c),
        }
    }
    const TAGS: [&str; 24] = [
        "win", "win32", "win64", "windows", "x64", "x86", "64bit", "32bit", "64-bit", "32-bit", "pc", "setup", "install", "installer", "build", "portable", "multi", "gog", "final",
        "release", "disc", "disc1", "cd1", "dvd",
    ];
    let mut words = Vec::new();
    for word in plain.split_whitespace().flat_map(|w| if TAGS.iter().any(|t| w.to_lowercase().ends_with(&format!("-{t}"))) { w.rsplitn(2, '-').skip(1).collect::<Vec<_>>() } else { vec![w] }) {
        let w = word.to_lowercase();
        let version = w.strip_prefix('v').unwrap_or("").starts_with(|c: char| c.is_ascii_digit()) || (w.contains('.') && w.starts_with(|c: char| c.is_ascii_digit()));
        if version || TAGS.contains(&w.as_str()) {
            if words.is_empty() {
                continue; // "setup_my_game" keeps what follows
            }
            break;
        }
        words.push(word);
    }
    let title = words.join(" ").trim_matches(|c: char| c == '-' || c.is_whitespace()).to_string();
    if title.is_empty() { name.trim().to_string() } else { title }
}

fn print_folder(root: &Path, hint: &str) {
    let found = survey(root, hint);
    let (game, installer) = (found.programs.first(), found.installers.first());
    let packed: u64 = found.archives.iter().map(|a| a.1).sum();

    let play = |c: &Candidate| row(&["game", &c.path.to_string_lossy(), &c.name, &c.args, &c.workdir]);
    if let (Some(g), Some(i)) = (game, installer) {
        // A ready-to-play game may carry installers for extras; a disc or a real
        // installer may carry small loose programs.
        let ready = if i.0 { g.strong && g.depth <= i.1 } else { g.strong || g.depth <= i.1 };
        if g.listed || (ready && !found.autorun) {
            return play(g);
        }
    }
    if let Some(i) = installer {
        return row(&["installer", &i.3.to_string_lossy(), &tidy(hint)]);
    }
    if let Some(g) = game {
        // One small, unrelated utility next to a huge archive is not the game.
        let own = fs::metadata(&g.path).map(|m| m.len()).unwrap_or(0);
        if g.strong || g.score >= 20 || packed < own.saturating_mul(10) {
            return play(g);
        }
    }
    if !found.archives.is_empty() {
        println!("archives");
        for (first, _) in &found.archives {
            let (kind, _, layout) = identify(first);
            row(&[&kind, &first.to_string_lossy(), &layout]);
            for part in parts_of(first) {
                row(&["part", &part.to_string_lossy()]);
            }
        }
        return;
    }
    if let Some(g) = game {
        return play(g);
    }
    println!("{}", found.other.unwrap_or("nothing"));
}

// ---------------------------------------------------- after an installer ran

/// Target, arguments and working folder of a Windows .lnk shortcut.
fn read_shortcut(path: &Path) -> Option<(String, String, String)> {
    let data = read_at(path, 0, 64 * 1024);
    if u32_at(&data, 0)? != 0x4c {
        return None;
    }
    let flags = u32_at(&data, 20)?;
    let mut at = 76;
    if flags & 1 != 0 {
        at += 2 + u16_at(&data, at)?;
    }
    let mut target = String::new();
    if flags & 2 != 0 {
        let size = u32_at(&data, at)?;
        if u32_at(&data, at + 8)? & 1 != 0 {
            let text = |start: usize| data.get(start..).map(|d| String::from_utf8_lossy(d.split(|b| *b == 0).next().unwrap_or_default()).into_owned());
            target = text(at + u32_at(&data, at + 16)?)? + &text(at + u32_at(&data, at + 24)?)?;
            if u32_at(&data, at + 4)? >= 0x24 {
                let wide: Vec<u16> = data.get(at + u32_at(&data, at + 28)?..)?.chunks_exact(2).map(|c| u16::from_le_bytes([c[0], c[1]])).take_while(|u| *u != 0).collect();
                target = String::from_utf16_lossy(&wide);
            }
        }
        at += size;
    }
    let mut texts = [const { String::new() }; 5]; // description, relative path, folder, arguments, icon
    for (i, text) in texts.iter_mut().enumerate() {
        if flags & (4 << i) != 0 {
            let count = u16_at(&data, at)?;
            at += 2;
            let bytes = if flags & 0x80 != 0 { count * 2 } else { count };
            let raw = data.get(at..at + bytes)?;
            *text = if flags & 0x80 != 0 {
                String::from_utf16_lossy(&raw.chunks_exact(2).map(|c| u16::from_le_bytes([c[0], c[1]])).collect::<Vec<_>>())
            } else {
                String::from_utf8_lossy(raw).into_owned()
            };
            at += bytes;
        }
    }
    let [_, _, folder, arguments, _] = texts;
    Some((target, arguments, folder))
}

/// The programs that shortcuts made in the last `minutes` point at, best first.
fn print_shortcuts(drive: &Path, minutes: u64) {
    let since = SystemTime::now() - Duration::from_secs(minutes * 60);
    let mut files = Vec::new();
    for place in ["users", "ProgramData"] {
        walk(&drive.join(place), 0, &mut files, &mut false);
    }
    let on_drive = |p: &str| p.get(1..3).filter(|c| *c == ":\\").and(p.get(..1)).filter(|c| c.eq_ignore_ascii_case("c")).and_then(|_| windows_path(drive, &p[3..]));
    let (mut seen, mut found) = (HashSet::new(), Vec::new());
    for (link, _, _) in files.iter().filter(|f| extension(&f.0) == "lnk") {
        if fs::metadata(link).and_then(|m| m.modified()).map(|t| t < since).unwrap_or(true) {
            continue;
        }
        let Some((target, args, folder)) = read_shortcut(link) else { continue };
        let Some(program) = on_drive(&target).filter(|p| extension(p) == "exe") else { continue };
        let relative = program.strip_prefix(drive).unwrap_or(&program).to_string_lossy().into_owned();
        let name = stem(link);
        if is_junk(&relative) || is_junk(&name) || relative.to_lowercase().starts_with("windows/") || !seen.insert(program.clone()) {
            continue;
        }
        let extra = ["config", "settings", "setup", "editor", "server", "manual", "readme", "register", "benchmark"].iter().any(|w| name.to_lowercase().contains(w));
        let workdir = on_drive(&folder).map(|p| p.to_string_lossy().into_owned()).unwrap_or_default();
        found.push((extra, program, name, args, workdir));
    }
    found.sort();
    // Settings tools and the like matter only if nothing else was installed.
    if found.iter().any(|f| !f.0) {
        found.retain(|f| !f.0);
    }
    for (_, program, name, args, workdir) in found {
        row(&["program", &program.to_string_lossy(), &name, &args, &workdir]);
    }
}

// -------------------------------------------------------------- disc images

/// Copies the useful bytes of a raw disc image into a plain .iso.
fn write_iso(from: &Path, to: &Path, layout: &str) -> std::io::Result<()> {
    let bad = || std::io::Error::other("unknown layout");
    let (start, step) = layout.split_once(':').ok_or_else(bad)?;
    let (start, step): (u64, u64) = (start.parse().map_err(|_| bad())?, step.parse().map_err(|_| bad())?);
    if step < 2048 {
        return Err(bad());
    }
    // The volume descriptor says how long the data track is; music tracks follow it.
    let sectors = u32_at(&read_at(from, start + 16 * step + 80, 4), 0).unwrap_or(0) as u64;
    let mut input = std::io::BufReader::with_capacity(MB, File::open(from)?);
    input.seek(SeekFrom::Start(start))?;
    let mut output = BufWriter::with_capacity(MB, File::create(to)?);
    let mut sector = vec![0u8; step as usize];
    for _ in 0..sectors {
        let got = input.by_ref().take(step).read(&mut sector)?;
        let mut have = got;
        while have < sector.len() {
            let n = input.read(&mut sector[have..])?;
            if n == 0 {
                break;
            }
            have += n;
        }
        if have < 2048 {
            break;
        }
        output.write_all(&sector[..2048])?;
    }
    output.flush()
}

/// macOS runs an app that was never moved after its download from a hidden, read-only
/// copy. This is the place of the real one.
#[cfg(target_os = "macos")]
fn original(app: &str) -> Option<String> {
    use objc2_foundation::{NSString, NSURL};
    use std::ffi::{c_char, c_void};
    extern "C" { fn dlopen(file: *const c_char, how: i32) -> *mut c_void; fn dlsym(lib: *mut c_void, name: *const c_char) -> *mut c_void; }
    unsafe {
        let lib = dlopen(c"/System/Library/Frameworks/Security.framework/Security".as_ptr(), 1);
        let find = dlsym(lib, c"SecTranslocateCreateOriginalPathForURL".as_ptr());
        if lib.is_null() || find.is_null() { return None; }
        let find: extern "C" fn(*const NSURL, *mut *mut c_void) -> *mut NSURL = std::mem::transmute(find);
        let url = NSURL::fileURLWithPath(&NSString::from_str(app));
        let real = objc2::rc::Retained::from_raw(find(&*url, std::ptr::null_mut()))?;
        real.path().map(|p| p.to_string())
    }
}
#[cfg(not(target_os = "macos"))]
fn original(_: &str) -> Option<String> { None }

/// Uses the system's own Trash, because macOS does not let programs write there.
#[cfg(target_os = "macos")]
fn trash(path: &Path) -> Result<(), String> {
    use objc2_foundation::{NSFileManager, NSString, NSURL};
    let url = NSURL::fileURLWithPath(&NSString::from_str(&path.to_string_lossy()));
    NSFileManager::defaultManager().trashItemAtURL_resultingItemURL_error(&url, None).map_err(|e| e.localizedDescription().to_string())
}

#[cfg(not(target_os = "macos"))]
fn trash(path: &Path) -> Result<(), String> {
    let trash = PathBuf::from(env::var_os("HOME").ok_or("no home folder")?).join(".Trash");
    fs::create_dir_all(&trash).and_then(|_| fs::rename(path, trash.join(file_name(path)))).map_err(|e| e.to_string())
}

/// This program itself, for the script to call back.
pub fn helper_path() -> PathBuf {
    env::current_exe().unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn titles() {
        for (from, to) in [
            ("My.Game.v1.2-WIN64", "My Game"),
            ("setup_my_game_1.0.4_(64bit)", "my game"),
            ("Cool Quest [Windows]", "Cool Quest"),
            ("half-life-win", "half-life"),
            ("Portal 2", "Portal 2"),
            ("v2", "v2"),
            ("Quest-pc", "Quest"),
        ] {
            assert_eq!(tidy(from), to, "{from}");
        }
    }

    #[test]
    fn installer_names() {
        for yes in ["setup", "Setup_Quest", "quest-installer", "QuestSetup", "install"] {
            assert!(names_installer(yes), "{yes}");
        }
        for no in ["Quest", "setuptheworld", "installation quest"] {
            assert!(!names_installer(no), "{no}");
        }
    }

    #[test]
    fn launch_options() {
        assert_eq!(split_args(r#"-conf "..\my game.conf"  -d C:\x -e "" a"b c"#), ["-conf", r"..\my game.conf", "-d", r"C:\x", "-e", "", "ab c"]);
        assert!(split_args("  ").is_empty());
    }

    #[test]
    fn stays_inside() {
        assert!(windows_path(Path::new("/tmp"), "..\\etc\\passwd").is_none());
    }
}
