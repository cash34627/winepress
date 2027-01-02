//! Loaded into the game itself: the Winepress menu, the frame rate, the limit
//! and Frame Boost. If anything here does not fit, it stays out of the game's way.
pub mod button;
pub mod menu;
pub mod pace;
pub mod paint;
pub mod plan;
pub mod report;
pub mod large;
pub mod room;
pub mod versus;
#[cfg(target_os = "macos")]
mod mac;

/// The prediction shaders in Apple's shader language.
pub mod metal {
    include!(concat!(env!("OUT_DIR"), "/flow.rs"));
}
