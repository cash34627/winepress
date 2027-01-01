//! Lowers the resolution of the main display while a game runs, so that the
//! graphics chip has fewer pixels to draw, and tells whether macOS is saving power.
//!
//! macOS undoes the change by itself as soon as this helper process ends, also
//! when it crashes, so the screen cannot stay behind in the wrong resolution.

use std::{io::Write, thread, time::Duration};

#[derive(Clone, Copy, Debug, PartialEq)]
struct Mode {
    width: usize,
    height: usize,
    /// Real pixels across; twice the width in Retina ("HiDPI") modes.
    pixels: usize,
    hertz: f64,
}

impl Mode {
    fn scale(&self) -> f64 {
        (self.pixels as f64 / self.width.max(1) as f64).clamp(1.0, 2.0)
    }
    fn line(&self) -> String {
        format!("{} {} {:.2}", self.width, self.height, self.scale())
    }
}

/// The mode that comes closest to drawing `share` of the current width.
fn pick(now: Mode, all: &[Mode], share: f64) -> Option<usize> {
    let shape = |m: &Mode| m.width as f64 / m.height.max(1) as f64;
    let target = now.width as f64 * share;
    let fits = |m: &Mode| {
        m.width < now.width && m.width >= 960 && m.height >= 540 && (shape(m) / shape(&now) - 1.0).abs() < 0.03 && m.hertz + 1.0 >= now.hertz.min(60.0)
    };
    let cost = |m: &Mode| {
        // Retina modes come first: they keep the extra pixels that MetalFX fills.
        let blurry = if m.scale() < 1.5 { 10_000.0 } else { 0.0 };
        blurry + (m.width as f64 - target).abs() + if m.width as f64 > target { -0.5 } else { 0.0 } + (now.hertz - m.hertz).abs() / 1000.0
    };
    (0..all.len()).filter(|&i| fits(&all[i])).min_by(|&a, &b| cost(&all[a]).total_cmp(&cost(&all[b])))
}

/// A picture that a game can draw: the screen's mode for it, and whether the game has to
/// count the pixels of that mode instead of its points, two of which make one each way.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Size { width: usize, height: usize, mode: usize, every: bool }

/// Every size between small and all that the screen has, in the shape of the screen.
fn sizes(now: Mode, all: &[Mode]) -> Vec<Size> {
    let shape = |w: usize, h: usize| w as f64 / h.max(1) as f64;
    let retina = now.scale() >= 1.5;
    let mut out = vec![];
    for (mode, m) in all.iter().enumerate() {
        if (shape(m.width, m.height) / shape(now.width, now.height) - 1.0).abs() >= 0.03 || m.hertz + 1.0 < now.hertz.min(60.0) || (retina && m.scale() < 1.5) { continue; }
        out.push(Size { width: m.width, height: m.height, mode, every: false });
        if m.scale() >= 1.5 { out.push(Size { width: m.pixels, height: m.pixels * m.height / m.width.max(1), mode, every: true }); }
    }
    out.retain(|s| s.width >= 960 && s.height >= 540 && s.width <= now.pixels);
    // Of two ways to the same size, the one that leaves the upscaler pixels to fill, and
    // then the faster screen.
    out.sort_by(|a, b| (a.width, a.height, a.every).cmp(&(b.width, b.height, b.every)).then(all[b.mode].hertz.total_cmp(&all[a.mode].hertz)));
    out.dedup_by_key(|s| s.width);
    out
}

/// What the player can choose from, as "NAME=WIDTHxHEIGHT" with spaces between: "normal" is
/// the screen as it is, "native" every pixel of it, and "faster" and "fastest" are what the
/// automatic settings use.
fn choices(now: Mode, all: &[Mode]) -> String {
    let named = |share| pick(now, all, share).map(|i| all[i].width);
    let (faster, fastest) = (named(FASTER), named(FASTEST));
    let mut list: Vec<(String, usize, usize)> = sizes(now, all).iter().map(|s| (format!("{}x{}", s.width, s.height), s.width, s.height)).collect();
    if !list.iter().any(|s| s.1 == now.width) { list.push((String::new(), now.width, now.height)); list.sort_by_key(|s| s.1); }
    for s in &mut list {
        if s.1 == now.width { s.0 = "normal".into(); }
        else if now.scale() >= 1.5 && s.1 == now.pixels { s.0 = "native".into(); }
        else if Some(s.1) == fastest && fastest != faster { s.0 = "fastest".into(); }
        else if Some(s.1) == faster { s.0 = "faster".into(); }
    }
    list.iter().map(|(name, w, h)| format!("{name}={w}x{h}")).collect::<Vec<_>>().join(" ")
}

const FASTER: f64 = 0.8;
const FASTEST: f64 = 0.65;

/// The mode to switch to for a wish, and whether the game counts pixels in it.
fn wish(now: Mode, all: &[Mode], name: &str) -> Option<(Option<usize>, bool)> {
    Some(match name {
        "faster" => (pick(now, all, FASTER), false),
        "fastest" => (pick(now, all, FASTEST), false),
        "native" => (None, now.scale() >= 1.5),
        _ => {
            // Another screen may not have that size, but one that comes close.
            let w: usize = name.split_once('x')?.0.parse().ok()?;
            match sizes(now, all).iter().min_by_key(|s| s.width.abs_diff(w)) { Some(s) => (Some(s.mode), s.every), None => (None, false) }
        }
    })
}

/// `now` prints "WIDTH HEIGHT SCALE", `sizes` what there is to choose from. `hold SIZE`
/// switches first, prints what the game gets and "on" if it counts every pixel, and keeps
/// the new mode until the program that started this one has ended.
pub fn main(args: &[&str]) -> i32 {
    let Some((now, all)) = system::modes() else {
        eprintln!("Error: could not read the screen's resolutions");
        return 1;
    };
    let (mode, every) = match args {
        ["now"] => {
            println!("{}", now.line());
            return 0;
        }
        ["sizes"] => {
            println!("{}", choices(now, &all));
            return 0;
        }
        ["hold", name] => match wish(now, &all, name) { Some(w) => w, None => return 2 },
        _ => return 2,
    };
    let parent = std::os::unix::process::parent_id();
    let chosen = mode.filter(|&i| all[i] != now && system::switch(i));
    let got = chosen.map_or(now, |i| all[i]);
    if every && (chosen.is_some() || mode.is_none_or(|i| all[i] == now)) { println!("{} {} 1.00 on", got.pixels, got.pixels * got.height / got.width.max(1)); }
    else { println!("{} off", got.line()); }
    let _ = std::io::stdout().flush();
    while chosen.is_some() && std::os::unix::process::parent_id() == parent {
        thread::sleep(Duration::from_millis(500));
    }
    0
}

pub fn low_power() -> bool {
    system::low_power()
}

/// What decides how fast games can run here.
pub fn mac() -> crate::plan::Mac {
    let mut mac = system::mac();
    if let Some((now, _)) = system::modes() {
        (mac.width, mac.height, mac.hertz) = (now.width as u32, now.height as u32, now.hertz.round() as u32);
    }
    mac.low_power = low_power();
    mac
}

/// Asks the app to quit like its own Quit command does, so it can still ask about
/// unsaved work. True if it was running and got the message.
pub fn quit(name: &str) -> bool {
    system::quit(name)
}

#[cfg(target_os = "macos")]
mod system {
    use super::Mode;
    use std::ffi::c_void;
    type Ref = *const c_void;

    #[link(name = "CoreGraphics", kind = "framework")]
    extern "C" {
        static kCGDisplayShowDuplicateLowResolutionModes: Ref;
        fn CGMainDisplayID() -> u32;
        fn CGDisplayCopyDisplayMode(display: u32) -> Ref;
        fn CGDisplayCopyAllDisplayModes(display: u32, options: Ref) -> Ref;
        fn CGDisplayModeGetWidth(mode: Ref) -> usize;
        fn CGDisplayModeGetHeight(mode: Ref) -> usize;
        fn CGDisplayModeGetPixelWidth(mode: Ref) -> usize;
        fn CGDisplayModeGetRefreshRate(mode: Ref) -> f64;
        fn CGDisplayModeIsUsableForDesktopGUI(mode: Ref) -> bool;
        fn CGDisplaySetDisplayMode(display: u32, mode: Ref, options: Ref) -> i32;
    }
    #[link(name = "CoreFoundation", kind = "framework")]
    extern "C" {
        static kCFBooleanTrue: Ref;
        static kCFTypeDictionaryKeyCallBacks: c_void;
        static kCFTypeDictionaryValueCallBacks: c_void;
        fn CFDictionaryCreate(allocator: Ref, keys: *const Ref, values: *const Ref, count: isize, key_calls: Ref, value_calls: Ref) -> Ref;
        fn CFArrayGetCount(array: Ref) -> isize;
        fn CFArrayGetValueAtIndex(array: Ref, index: isize) -> Ref;
    }

    // What these return is never released: the process is short-lived.
    fn usable() -> Vec<Ref> {
        unsafe {
            let (key, value) = (kCGDisplayShowDuplicateLowResolutionModes, kCFBooleanTrue);
            let options = CFDictionaryCreate(std::ptr::null(), &key, &value, 1, std::ptr::addr_of!(kCFTypeDictionaryKeyCallBacks), std::ptr::addr_of!(kCFTypeDictionaryValueCallBacks));
            let all = CGDisplayCopyAllDisplayModes(CGMainDisplayID(), options);
            if all.is_null() {
                return Vec::new();
            }
            (0..CFArrayGetCount(all)).map(|i| CFArrayGetValueAtIndex(all, i)).filter(|&m| CGDisplayModeIsUsableForDesktopGUI(m)).collect()
        }
    }

    fn read(mode: Ref) -> Mode {
        unsafe {
            let hertz = CGDisplayModeGetRefreshRate(mode);
            Mode {
                width: CGDisplayModeGetWidth(mode),
                height: CGDisplayModeGetHeight(mode),
                pixels: CGDisplayModeGetPixelWidth(mode),
                hertz: if hertz > 0.0 { hertz } else { 60.0 }, // built-in screens may say 0
            }
        }
    }

    pub fn modes() -> Option<(Mode, Vec<Mode>)> {
        let now = unsafe { CGDisplayCopyDisplayMode(CGMainDisplayID()) };
        (!now.is_null()).then(|| (read(now), usable().into_iter().map(read).collect()))
    }

    pub fn switch(index: usize) -> bool {
        usable().get(index).is_some_and(|&mode| unsafe { CGDisplaySetDisplayMode(CGMainDisplayID(), mode, std::ptr::null()) } == 0)
    }

    pub fn quit(name: &str) -> bool {
        use objc2::{class, msg_send, rc::Retained, runtime::AnyObject};
        use objc2_foundation::NSString;
        let wanted = format!("{name}.app");
        let mut found = false;
        unsafe {
            let space: Retained<AnyObject> = msg_send![class!(NSWorkspace), sharedWorkspace];
            let apps: Retained<AnyObject> = msg_send![&*space, runningApplications];
            let count: usize = msg_send![&*apps, count];
            for i in 0..count {
                let app: Retained<AnyObject> = msg_send![&*apps, objectAtIndex: i];
                let url: Option<Retained<AnyObject>> = msg_send![&*app, bundleURL];
                let Some(url) = url else { continue };
                let file: Option<Retained<NSString>> = msg_send![&*url, lastPathComponent];
                if file.is_some_and(|f| f.to_string() == wanted) {
                    let sent: bool = msg_send![&*app, terminate];
                    found |= sent;
                }
            }
        }
        found
    }

    pub fn low_power() -> bool {
        objc2_foundation::NSProcessInfo::processInfo().isLowPowerModeEnabled()
    }

    pub fn mac() -> crate::plan::Mac {
        let ask = |program: &str, args: &[&str]| std::process::Command::new(program).args(args).output().map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string()).unwrap_or_default();
        // As in: "gpu-core-count" = 8
        let cores = ask("/usr/sbin/ioreg", &["-r", "-d", "1", "-w", "0", "-c", "AGXAccelerator"]);
        let cores = cores.lines().find_map(|l| l.split_once("\"gpu-core-count\" = ")).and_then(|(_, n)| n.trim().parse().ok()).unwrap_or(0);
        let state = objc2_foundation::NSProcessInfo::processInfo().thermalState();
        crate::plan::Mac {
            chip: ask("/usr/sbin/sysctl", &["-n", "machdep.cpu.brand_string"]),
            cores,
            memory: ask("/usr/sbin/sysctl", &["-n", "hw.memsize"]).parse::<u64>().map_or(0, |b| (b >> 30) as u32),
            battery: ask("/usr/bin/pmset", &["-g", "ps"]).contains("Battery Power"),
            hot: state.0 >= 2, // serious or critical
            ..Default::default()
        }
    }
}

/// Stand-in for tests on other systems, with the screen of a 13-inch MacBook.
#[cfg(not(target_os = "macos"))]
mod system {
    use super::Mode;
    pub fn modes() -> Option<(Mode, Vec<Mode>)> {
        let mode = |width, height, pixels| Mode { width, height, pixels, hertz: 60.0 };
        if std::env::var("T_BIG_SCREEN").is_ok() {
            return Some((mode(3840, 2160, 3840), vec![]));
        }
        Some((mode(1440, 900, 2880), vec![mode(1680, 1050, 3360), mode(1440, 900, 2880), mode(1280, 800, 2560), mode(1280, 800, 1280), mode(1024, 640, 2048)]))
    }
    pub fn switch(_: usize) -> bool {
        true
    }
    pub fn quit(name: &str) -> bool {
        std::env::var("T_QUIT").is_ok_and(|f| std::fs::write(f, name).is_ok())
    }
    pub fn low_power() -> bool {
        std::env::var("T_LOW_POWER").is_ok()
    }
    pub fn mac() -> crate::plan::Mac {
        let text = std::env::var("T_CHIP").unwrap_or("Apple M1".into());
        crate::plan::Mac { chip: text, cores: 8, memory: 16, ..Default::default() }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn mode(width: usize, height: usize, pixels: usize, hertz: f64) -> Mode {
        Mode { width, height, pixels, hertz }
    }

    #[test]
    fn picks_a_smaller_retina_mode_of_the_same_shape() {
        let air = mode(1440, 900, 2880, 60.0);
        let all = [mode(1680, 1050, 3360, 60.0), air, mode(1280, 800, 1280, 60.0), mode(1280, 800, 2560, 60.0), mode(1024, 768, 2048, 60.0), mode(1024, 640, 1024, 60.0), mode(1024, 640, 2048, 60.0)];
        assert_eq!(pick(air, &all, 0.8).map(|i| all[i]), Some(mode(1280, 800, 2560, 60.0)));
        assert_eq!(pick(air, &all, 0.65).map(|i| all[i]), Some(mode(1024, 640, 2048, 60.0)));
    }

    #[test]
    fn keeps_a_fast_refresh_rate_and_copes_with_no_choice() {
        let pro = mode(1512, 982, 3024, 120.0);
        let all = [mode(1147, 745, 2294, 60.0), mode(1147, 745, 2294, 120.0), mode(1147, 745, 2294, 24.0)];
        assert_eq!(pick(pro, &all, 0.8), Some(1));
        assert_eq!(pick(pro, &[pro], 0.65), None);
        assert_eq!(pick(mode(1024, 640, 2048, 60.0), &[mode(800, 500, 1600, 60.0)], 0.8), None);
    }

    #[test]
    fn offers_every_size_up_to_all_pixels() {
        let air = mode(1440, 900, 2880, 60.0);
        let all = [mode(1680, 1050, 3360, 60.0), air, mode(1280, 800, 1280, 60.0), mode(1280, 800, 2560, 60.0), mode(1024, 768, 2048, 60.0), mode(1920, 1200, 1920, 60.0), mode(1024, 640, 2048, 60.0), mode(1440, 900, 2880, 30.0)];
        assert_eq!(choices(air, &all), "fastest=1024x640 faster=1280x800 normal=1440x900 1680x1050=1680x1050 2048x1280=2048x1280 2560x1600=2560x1600 native=2880x1800");
        assert_eq!(wish(air, &all, "1680x1050"), Some((Some(0), false)));
        assert_eq!(wish(air, &all, "2560x1600"), Some((Some(3), true)));
        assert_eq!(wish(air, &all, "1700x1060"), Some((Some(0), false)), "the closest one");
        assert_eq!(wish(air, &all, "native"), Some((None, true)));
        assert_eq!((wish(air, &all, "odd"), wish(air, &[], "1680x1050")), (None, Some((None, false))));
        // A screen that is not Retina, and one that offers nothing else.
        let plain = mode(2560, 1440, 2560, 60.0);
        let all = [plain, mode(1920, 1080, 1920, 60.0), mode(1280, 720, 2560, 60.0), mode(3840, 2160, 3840, 30.0)];
        assert!(choices(plain, &all).ends_with("normal=2560x1440") && choices(plain, &all).contains("1920x1080"), "{}", choices(plain, &all));
        assert_eq!(choices(plain, &[]), "normal=2560x1440");
    }
}
