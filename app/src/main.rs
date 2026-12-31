//! Winepress.app: a window around the `winepress` script in Contents/Resources.
//! The page (ui.html) asks for a command to run; output is streamed back to it.

#[cfg(target_os = "macos")]
mod glass;
mod icon;
mod inspect;
mod plan;
mod screen;
mod unreal;

use std::{
    env,
    io::Read,
    path::{Path, PathBuf},
    process::{Command, Stdio},
    thread,
};

use serde_json::{json, Value};
use tao::{
    dpi::LogicalSize,
    event::{Event, WindowEvent},
    event_loop::{ControlFlow, EventLoopBuilder, EventLoopProxy},
    window::WindowBuilder,
};
use wry::{DragDropEvent, WebViewBuilder};

enum Message {
    FromPage(String),
    ToPage(Value),
    JobDone(Value),
    Open(Vec<PathBuf>),
    Dragging(bool),
    #[cfg(target_os = "macos")]
    Uninstall,
    #[cfg(target_os = "macos")]
    Health,
}

fn script() -> PathBuf {
    let exe = env::current_exe().expect("the app's own path");
    exe.parent()
        .and_then(Path::parent)
        .expect("Contents folder")
        .join("Resources/winepress")
}

/// Runs `winepress ARGS`, sending the output so far whenever it grows.
fn run_job(id: Value, args: Vec<String>, proxy: EventLoopProxy<Message>) {
    thread::spawn(move || {
        let (mut reader, writer) = std::io::pipe().expect("a pipe");
        let errors = writer.try_clone().expect("a pipe");
        // The command is a temporary so that its copies of the pipe close here;
        // otherwise the read below would never see the end of the output.
        let child = Command::new("/bin/bash")
            .arg(script())
            .args(args)
            .env("WINEPRESS_HELPER", inspect::helper_path())
            .stdin(Stdio::null())
            .stdout(writer)
            .stderr(errors)
            .spawn();
        let mut child = match child {
            Ok(child) => child,
            Err(e) => {
                let out = format!("Error: could not start: {e}");
                let _ = proxy.send_event(Message::JobDone(json!({"id": id, "out": out, "done": true, "code": 1})));
                return;
            }
        };
        let (mut output, mut chunk) = (Vec::new(), [0u8; 8192]);
        while let Ok(n) = reader.read(&mut chunk) {
            if n == 0 {
                break;
            }
            output.extend_from_slice(&chunk[..n]);
            let out = String::from_utf8_lossy(&output);
            let _ = proxy.send_event(Message::ToPage(json!({"id": id, "out": out, "done": false})));
        }
        let code = child.wait().ok().and_then(|s| s.code()).unwrap_or(1);
        let out = String::from_utf8_lossy(&output);
        let _ = proxy.send_event(Message::JobDone(json!({"id": id, "out": out, "done": true, "code": code})));
    });
}

#[cfg(target_os = "macos")]
fn menu_bar(proxy: EventLoopProxy<Message>) -> muda::Menu {
    // Without these menus, macOS gives the window no Copy, Paste or Quit keys.
    use muda::{Menu, MenuEvent, MenuItem, PredefinedMenuItem as Item, Submenu};
    let uninstall = MenuItem::new("Uninstall Winepress…", true, None);
    let health = MenuItem::new("Check Health…", true, None);
    let (id, health_id) = (uninstall.id().clone(), health.id().clone());
    MenuEvent::set_event_handler(Some(std::sync::Arc::new(move |event: MenuEvent| {
        if event.id == id {
            let _ = proxy.send_event(Message::Uninstall);
        } else if event.id == health_id {
            let _ = proxy.send_event(Message::Health);
        }
    })));
    let app = Submenu::with_items(
        "Winepress",
        true,
        &[&Item::about(None, None), &Item::separator(), &health, &uninstall, &Item::separator(), &Item::hide(None), &Item::hide_others(None), &Item::separator(), &Item::quit(None)],
    )
    .expect("app menu");
    let edit = Submenu::with_items(
        "Edit",
        true,
        &[&Item::undo(None), &Item::redo(None), &Item::separator(), &Item::cut(None), &Item::copy(None), &Item::paste(None), &Item::select_all(None)],
    )
    .expect("edit menu");
    let window = Submenu::with_items("Window", true, &[&Item::minimize(None), &Item::close_window(None)]).expect("window menu");
    let menu = Menu::with_items(&[&app, &edit, &window]).expect("menu bar");
    menu.init_for_nsapp();
    menu
}

fn main() -> wry::Result<()> {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.first().is_some_and(|a| a == "inspect") {
        std::process::exit(inspect::main(&args[1..]));
    }

    let event_loop = EventLoopBuilder::<Message>::with_user_event().build();
    let proxy = event_loop.create_proxy();
    let builder = WindowBuilder::new().with_title("Winepress").with_inner_size(LogicalSize::new(1080.0, 720.0)).with_min_inner_size(LogicalSize::new(760.0, 520.0));
    #[cfg(target_os = "macos")]
    let builder = {
        use tao::platform::macos::WindowBuilderExtMacOS;
        // The page reaches up to the window's edge, with the three buttons in its sidebar.
        builder.with_titlebar_transparent(true).with_title_hidden(true).with_fullsize_content_view(true).with_traffic_light_inset(tao::dpi::LogicalPosition::new(20.0, 24.0))
    };
    let window = builder
        .build(&event_loop)
        .expect("a window");

    #[cfg(target_os = "macos")]
    let _menu = menu_bar(proxy.clone());

    let (from_page, dropped) = (proxy.clone(), proxy.clone());
    let builder = WebViewBuilder::new()
        .with_transparent(cfg!(target_os = "macos"))
        .with_accept_first_mouse(true)
        .with_html(include_str!("../ui.html"))
        .with_ipc_handler(move |request| {
            let _ = from_page.send_event(Message::FromPage(request.body().clone()));
        })
        .with_drag_drop_handler(move |event| {
            let _ = match event {
                DragDropEvent::Enter { .. } => dropped.send_event(Message::Dragging(true)),
                DragDropEvent::Leave => dropped.send_event(Message::Dragging(false)),
                DragDropEvent::Drop { paths, .. } => dropped.send_event(Message::Open(paths)),
                _ => Ok(()),
            };
            true // never let the page navigate to the dropped file
        });
    #[cfg(not(target_os = "linux"))]
    let page = builder.build(&window)?;
    #[cfg(target_os = "linux")]
    let page = {
        use tao::platform::unix::WindowExtUnix;
        use wry::WebViewBuilderExtUnix;
        builder.build_gtk(window.default_vbox().expect("a box"))?
    };

    #[cfg(target_os = "macos")]
    let look = {
        use tao::platform::macos::WindowExtMacOS;
        glass::install(window.ns_window())
    };
    #[cfg(not(target_os = "macos"))]
    let look: Option<&str> = None;

    let mut page_ready = false;
    let mut to_open: Vec<Vec<PathBuf>> = Vec::new();
    let mut jobs = 0usize;
    let mut closed = false;

    event_loop.run(move |event, _, control| {
        *control = ControlFlow::Wait;
        let send = |message: &Value| {
            let _ = page.evaluate_script(&format!("receive({message})"));
        };
        match event {
            Event::UserEvent(Message::FromPage(text)) => {
                let Ok(message) = serde_json::from_str::<Value>(&text) else { return };
                if message["hello"] == true {
                    page_ready = true;
                    send(&json!({"look": look, "mac": cfg!(target_os = "macos")}));
                } else if message["drag"] == true {
                    let _ = window.drag_window();
                } else if message["zoom"] == true {
                    window.set_maximized(!window.is_maximized());
                } else if let Some(text) = message["save"].as_str() {
                    let to = rfd::FileDialog::new().set_title("Save report").set_file_name("Winepress report.txt").set_parent(&window).save_file();
                    let saved = to.as_ref().map(|to| std::fs::write(to, text));
                    let out = match &saved { Some(Err(e)) => format!("Error: could not save the report: {e}"), _ => String::new() };
                    let code = match saved { Some(Ok(())) => 0, Some(Err(_)) => 1, None => 2 };
                    send(&json!({"id": message["id"], "out": out, "done": true, "code": code}));
                } else if message["quit"] == true {
                    *control = ControlFlow::Exit;
                    return;
                } else if let Some(title) = message["pick"].as_str() {
                    let dialog = rfd::FileDialog::new().set_title(title).set_parent(&window);
                    #[cfg(target_os = "macos")]
                    let picked = dialog.pick_file_or_folder();
                    #[cfg(not(target_os = "macos"))]
                    let picked = dialog.pick_file();
                    let out = picked.as_ref().map(|p| p.to_string_lossy()).unwrap_or_default();
                    send(&json!({"id": message["id"], "out": out, "done": true, "code": i32::from(picked.is_none())}));
                } else if let Some(args) = message["args"].as_array() {
                    let args = args.iter().filter_map(|a| a.as_str().map(String::from)).collect();
                    jobs += 1;
                    run_job(message["id"].clone(), args, proxy.clone());
                }
            }
            Event::UserEvent(Message::ToPage(message)) => send(&message),
            Event::UserEvent(Message::JobDone(message)) => {
                jobs -= 1;
                send(&message);
            }
            Event::UserEvent(Message::Open(paths)) => to_open.push(paths),
            Event::UserEvent(Message::Dragging(on)) => send(&json!({"drag": on})),
            #[cfg(target_os = "macos")]
            Event::UserEvent(Message::Uninstall) => {
                window.set_visible(true);
                closed = false;
                send(&json!({"uninstall": true}));
            }
            #[cfg(target_os = "macos")]
            Event::UserEvent(Message::Health) => {
                window.set_visible(true);
                closed = false;
                send(&json!({"health": true}));
            }
            #[cfg(target_os = "macos")]
            Event::Opened { urls } => to_open.push(urls.iter().filter_map(|u| u.to_file_path().ok()).collect()),
            #[cfg(target_os = "macos")]
            Event::Reopen { .. } => {
                closed = false;
                window.set_visible(true);
                window.set_focus();
            }
            Event::WindowEvent { event: WindowEvent::Focused(on), .. } => send(&json!({"focus": on})),
            Event::WindowEvent { event: WindowEvent::CloseRequested, .. } => {
                closed = true;
                window.set_visible(false);
            }
            _ => {}
        }
        if page_ready {
            for paths in to_open.drain(..).filter(|p| !p.is_empty()) {
                let paths: Vec<_> = paths.iter().map(|p| p.to_string_lossy()).collect();
                send(&json!({"open": paths}));
            }
        }
        // A closed window only ends the app once no game or download needs it.
        if closed && jobs == 0 {
            *control = ControlFlow::Exit;
        }
    });
}
