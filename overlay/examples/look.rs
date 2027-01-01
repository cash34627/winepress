//! Draws the menu to pictures, to check how it looks.
use winepress_overlay::{menu::Menu, paint};
fn main() {
    let out = std::env::args().nth(1).expect("a folder");
    let d = std::path::PathBuf::from(&out).join("game"); std::fs::create_dir_all(&d).unwrap();
    for (k, v) in [("name", "A Game With Quite A Long Name: Definitive Edition"), ("boost", "on"), ("sharp", "on"), ("speed", "normal")] { std::fs::write(d.join(k), v).unwrap(); }
    let f = paint::font();
    let mut m = Menu::new(d, "d3dmetal dxmt dxvk d9vk wined3d", "fastest=1024x640 faster=1280x800 normal=1440x900 1680x1050=1680x1050 native=2880x1800", "dxmt d3dmetal");
    let save = |n: &str, c: paint::Canvas| { let mut v = format!("P7\nWIDTH {}\nHEIGHT {}\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n", c.w, c.h).into_bytes(); v.extend(c.data); std::fs::write(format!("{out}/{n}.pam"), v).unwrap(); };
    m.step(1); m.step(1);
    let rates: Vec<f32> = (0..40).map(|i| 52.0 + 8.0 * (i as f32 * 0.7).sin() - if i == 25 { 25.0 } else { 0.0 }).collect();
    save("menu", paint::menu(&f, &m, "120 › 144 FPS  ·  Winepress  ·  1209×756 › 1728×1117", ("Upscaler on: 1728×1117 › 2864×1851, denoiser on", Some(true)), "", &rates, 2.0));
    m.press(1, false); for _ in 0..3 { m.step(1); } m.press(1, false); m.at = m.rows.len() - 1; m.press(1, false);
    save("sure", paint::menu(&f, &m, "31 FPS  ·  DXMT", ("Upscaler on, but the game fills the screen by itself", None), "Frame Boost is waiting: the game keeps up with the screen by itself.", &[], 2.0));
    for (n, over, hint, left) in [("button", false, false, false), ("over", true, false, false), ("hint", false, true, false), ("left", false, true, true)] { save(n, paint::button(&f, over, hint, left, 2.0)); }
    save("counter", paint::counter(&f, "31 › 60 FPS · Upscaler on", 2.0));
}
