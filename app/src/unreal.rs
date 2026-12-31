//! Makes Unreal Engine games lighter. The engine reads extra settings from a
//! file in the player's own folder, so the game itself stays untouched, and
//! taking the lines out again restores everything.
use std::fs;
use std::path::Path;

/// Costly effects that are hardly missed. No waiting for the screen either: that
/// would turn 55 pictures a second into 30, and Metal never tears them apart. Players
/// often add that line themselves; written as 00, ours can be told from theirs.
const LIGHT: &[(&str, &str)] = &[
    ("r.VSync", "00"),
    ("r.MotionBlurQuality", "0"), ("r.SceneColorFringeQuality", "0"), ("r.LightShaftQuality", "0"), ("r.LensFlareQuality", "0"),
    ("r.DepthOfFieldQuality", "1"), ("r.BloomQuality", "3"), ("r.AmbientOcclusionLevels", "1"),
    ("r.SSR.Quality", "1"), ("r.Shadow.MaxResolution", "1024"), ("r.Shadow.MaxCSMResolution", "1024"),
    ("r.Shadow.CSM.MaxCascades", "2"), ("r.MaxAnisotropy", "4"),
    ("r.Shadow.RadiusThreshold", "0.03"),
];
/// Everything that costs a lot, plus drawing fewer pixels and letting the
/// engine rebuild the rest from earlier pictures.
const STRONG: &[(&str, &str)] = &[
    ("r.VSync", "00"),
    ("r.ScreenPercentage", "75"), ("r.TemporalAA.Upsampling", "1"),
    ("r.MotionBlurQuality", "0"), ("r.SceneColorFringeQuality", "0"), ("r.LightShaftQuality", "0"), ("r.LensFlareQuality", "0"),
    ("r.DepthOfFieldQuality", "0"), ("r.BloomQuality", "2"), ("r.AmbientOcclusionLevels", "0"),
    ("r.SSR.Quality", "0"), ("r.VolumetricFog", "0"), ("r.ShadowQuality", "2"), ("r.TranslucencyLightingVolumeDim", "24"),
    ("r.Shadow.MaxResolution", "512"), ("r.Shadow.MaxCSMResolution", "512"), ("r.Shadow.CSM.MaxCascades", "1"),
    ("r.Shadow.DistanceScale", "0.6"), ("r.ViewDistanceScale", "0.8"), ("r.MaxAnisotropy", "2"),
    ("foliage.DensityScale", "0.6"), ("grass.DensityScale", "0.5"),
    ("r.Lumen.Reflections.Allow", "0"), ("r.Shadow.Virtual.ResolutionLodBiasDirectional", "1"), ("r.Nanite.MaxPixelsPerEdge", "2"),
    // Fewer things to hand to the graphics chip, which is work for the processor.
    ("r.Shadow.RadiusThreshold", "0.06"), ("r.StaticMeshLODDistanceScale", "1.5"), ("r.SkeletalMeshLODBias", "1"), ("r.DetailMode", "1"),
];
/// For games that the processor holds back: as few things to draw as possible.
const MAX: &[(&str, &str)] = &[
    ("r.VSync", "00"),
    ("r.ScreenPercentage", "66"), ("r.TemporalAA.Upsampling", "1"),
    ("r.MotionBlurQuality", "0"), ("r.SceneColorFringeQuality", "0"), ("r.LightShaftQuality", "0"), ("r.LensFlareQuality", "0"),
    ("r.DepthOfFieldQuality", "0"), ("r.BloomQuality", "1"), ("r.AmbientOcclusionLevels", "0"),
    ("r.SSR.Quality", "0"), ("r.VolumetricFog", "0"), ("r.ShadowQuality", "1"), ("r.TranslucencyLightingVolumeDim", "24"),
    ("r.TranslucencyVolumeBlur", "0"), ("r.RefractionQuality", "0"), ("r.SSS.Quality", "0"),
    ("r.DistanceFieldAO", "0"), ("r.DistanceFieldShadowing", "0"), ("r.CapsuleShadows", "0"), ("r.ContactShadows", "0"),
    ("r.Shadow.MaxResolution", "512"), ("r.Shadow.MaxCSMResolution", "512"), ("r.Shadow.CSM.MaxCascades", "1"),
    ("r.Shadow.DistanceScale", "0.4"), ("r.ViewDistanceScale", "0.6"), ("r.MaxAnisotropy", "1"),
    ("foliage.DensityScale", "0.3"), ("grass.DensityScale", "0"),
    ("r.Lumen.Reflections.Allow", "0"), ("r.Lumen.DiffuseIndirect.Allow", "0"), ("r.Shadow.Virtual.Enable", "0"), ("r.Nanite.MaxPixelsPerEdge", "4"),
    ("r.Shadow.RadiusThreshold", "0.1"), ("r.StaticMeshLODDistanceScale", "2.5"), ("r.SkeletalMeshLODBias", "2"), ("r.DetailMode", "0"),
    ("r.EmitterSpawnRateScale", "0.4"), ("r.LightMaxDrawDistanceScale", "0.5"),
    // Leaves memory for the rest, which a Mac shares between both chips.
    ("r.Streaming.PoolSize", "1200"),
];
/// For Macs with 8 GB, which both chips share: textures take less of it.
const SMALL: &[(&str, &str)] = &[("r.Streaming.PoolSize", "1000")];
/// For games that hold themselves to 30 pictures a second, or wait for the screen.
/// Winepress keeps them to what the screen can show.
const FREE: &[(&str, &str)] = &[("r.VSync", "00"), ("t.MaxFPS", "00"), ("rhi.SyncInterval", "00")];
/// The game draws this share of each side, in percent, and rebuilds the rest from its
/// earlier pictures. Written as 064, which nobody types, so that it can be told from a
/// player's own line. Rebuilt pictures are a little soft, so they get sharpened.
const REBUILD: &[(&str, &str)] = &[("r.TemporalAA.Upsampling", "1"), ("r.Tonemapper.Sharpen", "0.50")];
const SHARE: &str = "r.ScreenPercentage";
fn share(value: &str) -> bool { value.len() == 3 && value.starts_with('0') && value.bytes().all(|b| b.is_ascii_digit()) }
const SECTION: &str = "[SystemSettings]";

fn key(line: &str) -> &str { line.split('=').next().unwrap_or("").trim() }

/// The file's text with the settings of `level` in it, or without any.
fn edit(text: &str, level: &str) -> String {
    let ours = |line: &str| line.split_once('=').is_some_and(|(k, v)| (k == SHARE && share(v.trim_end())) || LIGHT.iter().chain(STRONG).chain(MAX).chain(SMALL).chain(FREE).chain(REBUILD).any(|s| s.0 == k && s.1 == v.trim_end()));
    let (mut out, mut inside): (Vec<String>, bool) = (Vec::new(), false);
    for line in text.lines() {
        if line.trim_start().starts_with('[') { inside = line.trim().eq_ignore_ascii_case(SECTION); }
        if !(inside && ours(line)) { out.push(line.to_string()); }
    }
    let at = out.iter().position(|l| l.trim().eq_ignore_ascii_case(SECTION));
    let end = |from: usize, out: &[String]| out[from + 1..].iter().position(|l| l.trim_start().starts_with('[')).map_or(out.len(), |n| from + 1 + n);
    let mut parts = level.split('+');
    let level = parts.next().unwrap_or("");
    let (mut small, mut free, mut drawn) = (false, false, String::new());
    for p in parts {
        match p {
            "small" => small = true,
            "free" => free = true,
            _ => if let Some(n) = p.strip_prefix("share").and_then(|n| n.parse::<u32>().ok()).filter(|n| (50..100).contains(n)) { drawn = format!("{n:03}"); }
        }
    }
    let mut wanted = match level { "light" => LIGHT, "strong" => STRONG, "max" => MAX, _ => &[] }.to_vec();
    if small && !wanted.is_empty() { wanted.retain(|s| s.0 != SMALL[0].0); wanted.extend(SMALL); }
    if !drawn.is_empty() && !wanted.is_empty() {
        wanted.retain(|s| s.0 != SHARE && !REBUILD.iter().any(|r| r.0 == s.0));
        wanted.push((SHARE, &drawn)); wanted.extend(REBUILD);
    }
    if free { wanted.retain(|s| s.0 != "r.VSync"); wanted.extend(FREE); }
    if wanted.is_empty() {
        // A section that only held these goes too.
        if let Some(a) = at {
            let b = end(a, &out);
            if out[a + 1..b].iter().all(|l| l.trim().is_empty()) { out.drain(a..b); }
        }
    } else {
        let at = at.unwrap_or_else(|| {
            if out.last().is_some_and(|l| !l.trim().is_empty()) { out.push(String::new()); }
            out.push(SECTION.into());
            out.len() - 1
        });
        let theirs: Vec<String> = out[at + 1..end(at, &out)].iter().map(|l| key(l).to_lowercase()).collect();
        let new = wanted.iter().filter(|s| !theirs.contains(&s.0.to_lowercase())).map(|s| format!("{}={}", s.0, s.1));
        let new: Vec<String> = new.collect();
        out.splice(at + 1..at + 1, new);
    }
    while out.last().is_some_and(|l| l.trim().is_empty()) { out.pop(); }
    if out.is_empty() { String::new() } else { out.join("\r\n") + "\r\n" }
}

/// Unreal writes these files in plain text or in UTF-16, and keeps to either.
fn read(file: &Path) -> std::io::Result<(String, bool)> {
    let b = fs::read(file)?;
    if b.starts_with(&[0xff, 0xfe]) {
        let wide: Vec<u16> = b[2..].chunks_exact(2).map(|c| u16::from_le_bytes([c[0], c[1]])).collect();
        return Ok((String::from_utf16_lossy(&wide), true));
    }
    let b = b.strip_prefix(&[0xef, 0xbb, 0xbf]).unwrap_or(&b);
    match std::str::from_utf8(b) {
        Ok(t) => Ok((t.to_string(), false)),
        Err(_) => Err(std::io::Error::other("unknown text encoding")),
    }
}
fn write(file: &Path, text: &str, wide: bool) -> std::io::Result<()> {
    let bytes = if wide { [0xff, 0xfe].into_iter().chain(text.encode_utf16().flat_map(u16::to_le_bytes)).collect() } else { text.as_bytes().to_vec() };
    let part = file.with_extension("winepress-new");
    fs::write(&part, bytes)?;
    fs::rename(part, file)
}

/// Tunes the game `project`, whose player folder is in `local` (AppData/Local).
pub fn tune(local: &Path, project: &str, level: &str) -> std::io::Result<usize> {
    let config = local.join(project).join("Saved").join("Config");
    let known = ["WindowsNoEditor", "Windows", "WinGDK", "WindowsClient"]; // Unreal 4, 5, Xbox app, some 5
    let mut places: Vec<_> = known.iter().map(|k| config.join(k)).filter(|d| d.is_dir()).collect();
    let nothing = level.starts_with("off") && !level.contains("+free");
    if places.is_empty() && !nothing { places = vec![config.join("WindowsNoEditor"), config.join("Windows")]; }
    let mut changed = 0;
    for dir in places {
        let file = dir.join("Engine.ini");
        let (old, wide) = match read(&file) {
            Ok(x) => x,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => { if nothing { continue; } (String::new(), false) }
            Err(e) => return Err(e),
        };
        let new = edit(&old, level);
        if new.trim() == old.trim() { continue; }
        fs::create_dir_all(&dir)?;
        write(&file, &new, wide)?;
        changed += 1;
    }
    Ok(changed)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn adds_switches_and_removes() {
        let own = "[Core.System]\r\nPaths=../../../Engine/Content\r\n\r\n[SystemSettings]\r\nr.BloomQuality=5\r\nr.VSync=0\r\n\r\n[Other]\r\nr.SSR.Quality=1\r\n";
        let light = edit(own, "light");
        assert!(light.contains("r.MotionBlurQuality=0\r\n") && !light.contains("r.ScreenPercentage"));
        assert!(light.contains("r.BloomQuality=5") && !light.contains("r.BloomQuality=3"), "the player's own setting wins");
        assert_eq!(light.matches("[SystemSettings]").count(), 1);
        assert_eq!(edit(&light, "light"), light);
        let strong = edit(&light, "strong");
        assert!(strong.contains("r.ScreenPercentage=75") && strong.contains("r.SSR.Quality=0") && !strong.contains("r.DepthOfFieldQuality=1"));
        assert_eq!(edit(&strong, "off"), own);
        let max = edit(&strong, "max");
        assert!(max.contains("r.DetailMode=0") && !max.contains("r.DetailMode=1") && max.contains("r.VSync=0\r\n") && !max.contains("r.VSync=00"));
        assert_eq!(edit(&max, "off"), own);
        assert_eq!(edit(&edit("", "strong"), "off"), "");
        let small = edit(own, "max+small");
        assert!(small.contains("r.Streaming.PoolSize=1000") && !small.contains("PoolSize=1200"));
        let free = edit(own, "off+small+free");
        assert!(free.contains("t.MaxFPS=00") && !free.contains("r.VSync=00") && !free.contains("PoolSize"), "the player's own line stays: {free}");
        assert_eq!(edit(&free, "off"), own);
        assert!(edit("", "strong+free").contains("rhi.SyncInterval=00") && edit("", "strong+free").matches("r.VSync").count() == 1);
        let rebuilt = edit(&free, "strong+free+share64");
        assert!(rebuilt.contains("r.ScreenPercentage=064\r\n") && rebuilt.matches("r.ScreenPercentage").count() == 1 && rebuilt.matches("r.TemporalAA.Upsampling=1").count() == 1 && rebuilt.contains("r.Tonemapper.Sharpen=0.50"));
        assert!(edit(&rebuilt, "light+small+share84").contains("r.ScreenPercentage=084"));
        assert_eq!(edit(&rebuilt, "off"), own);
        assert_eq!(edit("[SystemSettings]\r\nr.ScreenPercentage=64\r\n", "off"), "[SystemSettings]\r\nr.ScreenPercentage=64\r\n", "the player's own");
        assert!(!edit("", "off+share64").contains("Percentage") && !edit("", "light+share200").contains("Percentage"));
        assert_eq!(edit(&small, "max"), max); assert_eq!(edit(&small, "off+small"), own);
    }

    #[test]
    fn finds_the_files() {
        let d = std::env::temp_dir().join(format!("winepress-unreal-{}", std::process::id()));
        fs::create_dir_all(&d).unwrap();
        assert_eq!(tune(&d, "Game", "off").unwrap(), 0);
        assert!(!d.join("Game").exists());
        assert_eq!(tune(&d, "Game", "strong").unwrap(), 2);
        assert_eq!(tune(&d, "Game", "strong").unwrap(), 0);
        let f = d.join("Game/Saved/Config/Windows/Engine.ini");
        write(&f, "[A]\r\nName=é\r\n", true).unwrap();
        assert_eq!(tune(&d, "Game", "light").unwrap(), 2);
        let (t, wide) = read(&f).unwrap();
        assert!(wide && t.contains("Name=é") && t.contains("r.LightShaftQuality=0"));
        assert_eq!(tune(&d, "Game", "off").unwrap(), 2);
        assert_eq!(read(&f).unwrap().0, "[A]\r\nName=é\r\n");
        fs::remove_dir_all(d).unwrap();
    }
}
