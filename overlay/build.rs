//! Translates the shaders to Apple's shader language.
use naga::{back::msl, front::wgsl, valid};

fn main() {
    let source: String = ["src/flow.wgsl", "src/scale.wgsl", "src/look.wgsl", "src/soft.wgsl"].iter().map(|f| { println!("cargo:rerun-if-changed={f}"); std::fs::read_to_string(f).unwrap() }).collect();
    let module = wgsl::parse_str(&source).unwrap_or_else(|e| panic!("{}", e.emit_to_string(&source)));
    let info = valid::Validator::new(valid::ValidationFlags::all(), valid::Capabilities::empty()).validate(&module).unwrap();
    let mut resources = msl::EntryPointResources::default();
    let bind = |binding| naga::ResourceBinding { group: 0, binding };
    for n in 0..3 {
        resources.resources.insert(bind(n), msl::BindTarget { texture: Some(n as u8), ..Default::default() });
    }
    for (n, at) in [(5, 3), (6, 4)] { resources.resources.insert(bind(n), msl::BindTarget { texture: Some(at), ..Default::default() }); }
    resources.resources.insert(bind(3), msl::BindTarget { sampler: Some(msl::BindSamplerTarget::Resource(0)), ..Default::default() });
    resources.resources.insert(bind(4), msl::BindTarget { buffer: Some(0), ..Default::default() });
    let options = msl::Options {
        lang_version: (2, 4),
        per_entry_point_map: module.entry_points.iter().map(|e| (e.name.clone(), resources.clone())).collect(),
        fake_missing_bindings: false,
        zero_initialize_workgroup_memory: false,
        ..Default::default()
    };
    let (text, translated) = msl::write_string(&module, &info, &options, &Default::default()).unwrap();
    let names: Vec<_> = module.entry_points.iter().zip(translated.entry_point_names).map(|(e, n)| (e.name.clone(), n.unwrap())).collect();
    let out = std::path::Path::new(&std::env::var("OUT_DIR").unwrap()).join("flow.rs");
    std::fs::write(out, format!("pub const METAL: &str = {text:?};\npub const NAMES: &[(&str, &str)] = &{names:?};\n")).unwrap();
}
