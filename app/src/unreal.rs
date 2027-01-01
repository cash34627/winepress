//! Until version 1.4 Winepress wrote settings of its own into the files of Unreal
//! games, to make them lighter. It no longer does. This takes them out again.
use std::fs;
use std::path::Path;

/// Each setting that Winepress ever wrote, with its values.
const OURS: &[(&str, &str)] = &[
    ("r.VSync", "00"), ("r.MotionBlurQuality", "0"), ("r.SceneColorFringeQuality", "0"), ("r.LightShaftQuality", "0"), ("r.LensFlareQuality", "0"),
    ("r.DepthOfFieldQuality", "1 0"), ("r.BloomQuality", "3 2 1"), ("r.AmbientOcclusionLevels", "1 0"), ("r.SSR.Quality", "1 0"),
    ("r.Shadow.MaxResolution", "1024 512"), ("r.Shadow.MaxCSMResolution", "1024 512"), ("r.Shadow.CSM.MaxCascades", "2 1"),
    ("r.MaxAnisotropy", "4 2 1"), ("r.Shadow.RadiusThreshold", "0.03 0.06 0.1"), ("r.ScreenPercentage", "75 66"), ("r.TemporalAA.Upsampling", "1"),
    ("r.VolumetricFog", "0"), ("r.ShadowQuality", "2 1"), ("r.TranslucencyLightingVolumeDim", "24"), ("r.Shadow.DistanceScale", "0.6 0.4"),
    ("r.ViewDistanceScale", "0.8 0.6"), ("foliage.DensityScale", "0.6 0.3"), ("grass.DensityScale", "0.5 0"), ("r.Lumen.Reflections.Allow", "0"),
    ("r.Shadow.Virtual.ResolutionLodBiasDirectional", "1"), ("r.Nanite.MaxPixelsPerEdge", "2 4"), ("r.StaticMeshLODDistanceScale", "1.5 2.5"),
    ("r.SkeletalMeshLODBias", "1 2"), ("r.DetailMode", "1 0"), ("r.TranslucencyVolumeBlur", "0"), ("r.RefractionQuality", "0"),
    ("r.SSS.Quality", "0"), ("r.DistanceFieldAO", "0"), ("r.DistanceFieldShadowing", "0"), ("r.CapsuleShadows", "0"), ("r.ContactShadows", "0"),
    ("r.Lumen.DiffuseIndirect.Allow", "0"), ("r.Shadow.Virtual.Enable", "0"), ("r.EmitterSpawnRateScale", "0.4"),
    ("r.LightMaxDrawDistanceScale", "0.5"), ("r.Streaming.PoolSize", "1200 1000"), ("t.MaxFPS", "00"), ("rhi.SyncInterval", "00"),
    ("r.Tonemapper.Sharpen", "0.50"),
];
/// The share of the picture that a game drew was written as 064, which nobody types.
const SHARE: &str = "r.ScreenPercentage";
const SECTION: &str = "[SystemSettings]";

fn ours(line: &str) -> bool {
    let Some((k, v)) = line.split_once('=') else { return false };
    let v = v.trim_end();
    (k == SHARE && v.len() == 3 && v.starts_with('0') && v.bytes().all(|b| b.is_ascii_digit())) || OURS.iter().any(|o| o.0 == k && o.1.split(' ').any(|x| x == v))
}

/// The file's text without those lines, and without a section that only held them.
fn clean(text: &str) -> String {
    let (mut out, mut inside): (Vec<&str>, bool) = (Vec::new(), false);
    for line in text.lines() {
        if line.trim_start().starts_with('[') { inside = line.trim().eq_ignore_ascii_case(SECTION); }
        if !(inside && ours(line)) { out.push(line); }
    }
    if let Some(a) = out.iter().position(|l| l.trim().eq_ignore_ascii_case(SECTION)) {
        let b = out[a + 1..].iter().position(|l| l.trim_start().starts_with('[')).map_or(out.len(), |n| a + 1 + n);
        if out[a + 1..b].iter().all(|l| l.trim().is_empty()) { out.drain(a..b); }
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

/// Cleans the files of the game `project`, whose player folder is in `local`
/// (AppData/Local). Returns how many it changed.
pub fn untune(local: &Path, project: &str) -> std::io::Result<usize> {
    let config = local.join(project).join("Saved").join("Config");
    let mut changed = 0;
    for kind in ["WindowsNoEditor", "Windows", "WinGDK", "WindowsClient"] { // Unreal 4, 5, Xbox app, some 5
        let file = config.join(kind).join("Engine.ini");
        let (old, wide) = match read(&file) {
            Ok(x) => x,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => continue,
            Err(e) => return Err(e),
        };
        if !old.lines().any(ours) { continue; }
        let new = clean(&old);
        if new.trim() == old.trim() { continue; }
        write(&file, &new, wide)?;
        changed += 1;
    }
    Ok(changed)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn takes_out_what_winepress_wrote_and_nothing_else() {
        let own = "[Core.System]\r\nPaths=../../../Engine/Content\r\n\r\n[SystemSettings]\r\nr.BloomQuality=5\r\nr.VSync=0\r\n\r\n[Other]\r\nr.SSR.Quality=1\r\n";
        let tuned = own.replace("[SystemSettings]\r\n", "[SystemSettings]\r\nr.ScreenPercentage=064\r\nr.TemporalAA.Upsampling=1\r\nr.VSync=00\r\nt.MaxFPS=00\r\nr.DetailMode=0\r\nr.Shadow.MaxResolution=512\r\n");
        assert_eq!(clean(&tuned), own);
        assert_eq!(clean(own), own);
        assert_eq!(clean("[SystemSettings]\r\nr.VSync=00\r\nr.ScreenPercentage=75\r\n"), "", "a section of ours goes too");
        assert_eq!(clean("[SystemSettings]\r\nr.ScreenPercentage=64\r\n"), "[SystemSettings]\r\nr.ScreenPercentage=64\r\n", "the player's own");
    }

    #[test]
    fn finds_the_files() {
        let d = std::env::temp_dir().join(format!("winepress-unreal-{}", std::process::id()));
        assert_eq!(untune(&d, "Game").unwrap(), 0);
        let dir = d.join("Game/Saved/Config/Windows");
        fs::create_dir_all(&dir).unwrap();
        let f = dir.join("Engine.ini");
        write(&f, "[A]\r\nName=é\r\n\r\n[SystemSettings]\r\nr.LightShaftQuality=0\r\n", true).unwrap();
        assert_eq!(untune(&d, "Game").unwrap(), 1);
        assert_eq!(read(&f).unwrap(), ("[A]\r\nName=é\r\n".to_string(), true));
        assert_eq!(untune(&d, "Game").unwrap(), 0);
        fs::remove_dir_all(d).unwrap();
    }
}
