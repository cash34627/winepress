//! A game's own icon out of its .exe, and the gist of a macOS crash report.
use std::fs::File;
use std::io::{Read, Seek, SeekFrom};
use std::path::Path;

fn u16_at(d: &[u8], at: usize) -> Option<usize> { Some(u16::from_le_bytes(d.get(at..at.checked_add(2)?)?.try_into().ok()?) as usize) }
fn u32_at(d: &[u8], at: usize) -> Option<usize> { Some(u32::from_le_bytes(d.get(at..at.checked_add(4)?)?.try_into().ok()?) as usize) }

fn read_at(file: &mut File, start: usize, len: usize) -> Option<Vec<u8>> {
    let mut data = Vec::new();
    file.seek(SeekFrom::Start(start as u64)).ok()?;
    file.take(len as u64).read_to_end(&mut data).ok()?;
    Some(data)
}

const ICON: usize = 3;
const ICON_GROUP: usize = 14;

/// The resources of a program: a tree of kind, name and language.
struct Resources { data: Vec<u8>, address: usize }

impl Resources {
    /// (id, position, whether another level follows) for each entry of a folder.
    fn entries(&self, folder: usize) -> Vec<(usize, usize, bool)> {
        let count = u16_at(&self.data, folder + 12).unwrap_or(0) + u16_at(&self.data, folder + 14).unwrap_or(0);
        (0..count.min(4096)).filter_map(|i| {
            let at = folder + 16 + i * 8;
            let to = u32_at(&self.data, at + 4)?;
            Some((u32_at(&self.data, at)?, to & 0x7fff_ffff, to >> 31 == 1))
        }).collect()
    }
    /// The bytes behind an entry, in whichever language comes first.
    fn bytes(&self, mut entry: (usize, usize, bool)) -> Option<&[u8]> {
        for _ in 0..4 {
            if !entry.2 {
                let start = u32_at(&self.data, entry.1)?.checked_sub(self.address)?;
                return self.data.get(start..start.checked_add(u32_at(&self.data, entry.1 + 4)?)?);
            }
            entry = *self.entries(entry.1).first()?;
        }
        None
    }
    fn kind(&self, kind: usize) -> Vec<(usize, usize, bool)> {
        self.entries(0).into_iter().find(|e| e.0 == kind && e.2).map(|e| self.entries(e.1)).unwrap_or_default()
    }
}

/// The largest picture of the program's first icon, as an .ico file of its own.
pub fn icon(path: &Path) -> Option<Vec<u8>> {
    let mut file = File::open(path).ok()?;
    let head = read_at(&mut file, 0, 4096)?;
    let pe = u32_at(&head, 0x3c)?;
    if !head.starts_with(b"MZ") || head.get(pe..pe + 4)? != b"PE\0\0" { return None; }
    let table = pe + 24 + u16_at(&head, pe + 20)?;
    let section = (0..u16_at(&head, pe + 6)?.min(90)).map(|i| table + i * 40).find(|at| head.get(*at..*at + 5) == Some(b".rsrc"))?;
    let (address, size, start) = (u32_at(&head, section + 12)?, u32_at(&head, section + 16)?, u32_at(&head, section + 20)?);
    let r = Resources { data: read_at(&mut file, start, size.min(64 << 20))?, address };
    let icons = r.kind(ICON);
    let group = r.bytes(*r.kind(ICON_GROUP).first()?)?;
    let best = (0..u16_at(group, 4)?.min(64)).filter_map(|i| {
        let e = group.get(6 + i * 14..20 + i * 14)?;
        let wide = if e[0] == 0 { 256 } else { e[0] as usize };
        let bytes = r.bytes(*icons.iter().find(|x| Some(x.0) == u16_at(e, 12))?)?;
        Some((wide, u16_at(e, 6)?, e, bytes))
    }).max_by_key(|b| (b.0, b.1))?;
    let (_, _, entry, picture) = best;
    if picture.len() > 4 << 20 || picture.len() < 40 { return None; }
    let mut ico = vec![0, 0, 1, 0, 1, 0];
    ico.extend_from_slice(&entry[..8]);
    ico.extend_from_slice(&(picture.len() as u32).to_le_bytes());
    ico.extend_from_slice(&22u32.to_le_bytes());
    ico.extend_from_slice(picture);
    Some(ico)
}

/// What crashed, from one of macOS's crash reports: the signal, the library and
/// the function. The report is a line of JSON followed by a larger piece of it.
pub fn crash(report: &str) -> Option<String> {
    let body: serde_json::Value = serde_json::from_str(report.split_once('\n')?.1).ok()?;
    let thread = body["threads"].as_array()?.iter().find(|t| t["triggered"] == true)?;
    let signal = body["exception"]["signal"].as_str().or(body["exception"]["type"].as_str()).unwrap_or("unknown");
    let images = body["usedImages"].as_array()?;
    // The first frames are often the system's own abort functions.
    let named = |f: &serde_json::Value| {
        let image = images.get(f["imageIndex"].as_u64()? as usize)?;
        let system = image["path"].as_str().is_some_and(|p| p.starts_with("/usr/lib/"));
        Some((system, image["name"].as_str().unwrap_or("unnamed code").to_string(), f["symbol"].as_str().unwrap_or("").to_string()))
    };
    let frames: Vec<_> = thread["frames"].as_array()?.iter().filter_map(named).collect();
    let top = frames.iter().find(|f| !f.0).or(frames.first())?;
    Some(format!("{signal} in {} {}", top.1, top.2).trim_end().to_string())
}

#[cfg(test)]
mod tests {
    #[test]
    fn reads_crash_reports() {
        let r = "{\"app_name\":\"wine\"}\n{\"exception\":{\"type\":\"EXC_CRASH\",\"signal\":\"SIGABRT\"},\"threads\":[{\"frames\":[]},{\"triggered\":true,\"frames\":[{\"imageIndex\":0,\"symbol\":\"abort\"},{\"imageIndex\":1,\"symbol\":\"makePipeline\"}]}],\"usedImages\":[{\"name\":\"libsystem_c.dylib\",\"path\":\"/usr/lib/system/libsystem_c.dylib\"},{\"name\":\"D3DMetal\",\"path\":\"/x/D3DMetal\"}]}";
        assert_eq!(super::crash(r).unwrap(), "SIGABRT in D3DMetal makePipeline");
        for bad in ["", "{}", "{}\n{}", "{}\nnot json", "{}\n{\"threads\":[{\"triggered\":true}],\"usedImages\":[]}"] { assert!(super::crash(bad).is_none(), "{bad}"); }
    }
    #[test]
    fn takes_icons_only_from_programs() {
        let p = std::env::temp_dir().join(format!("winepress-icon-{}", std::process::id()));
        for bad in [&b""[..], b"MZ", &[b'M'; 5000], &{ let mut x = vec![0xffu8; 5000]; x[0] = b'M'; x[1] = b'Z'; x }] {
            std::fs::write(&p, bad).unwrap();
            assert!(super::icon(&p).is_none());
        }
        std::fs::remove_file(p).unwrap();
    }
}
