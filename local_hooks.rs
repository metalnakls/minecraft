//! Compile the hook declarations for an unpublished developer checkout.
//! Read Horizon's own package and SDK types, preserving every owner and
//! replacement check. No release metadata or player data is modified.
use horizon_mod_api_gen::{functions, patch};
use horizon_mod_package::{build_data, manifest::mixin::Kind, packages};
use std::{collections::BTreeMap, env, fs, path::PathBuf};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = env::args().skip(1);
    let root = PathBuf::from(args.next().unwrap());
    let sdk = PathBuf::from(args.next().unwrap());
    let out = PathBuf::from(args.next().unwrap());
    let pin = args.next().unwrap();
    let source = fs::read_to_string(sdk.join(functions::FILE))?;
    let (build, index): (_, functions::FunctionIndex) = build_data::read(functions::FILE, &source)?;
    if build.commit != pin {
        return Err("Different game in SDK function index".into());
    }
    let index = index.checked()?;
    let mut extras = patch::Extras::default();
    let mut owners = BTreeMap::<String, Vec<String>>::new();
    let mut mods = Vec::new();
    for path in args.map(PathBuf::from) {
        let package = packages::read_native(&path)?;
        let id = package.manifest.id;
        let version = package.manifest.version.to_string();
        let native = package.manifest.native.ok_or("Not a native mod")?;
        if native.horizon != pin {
            return Err(format!("Wrong SDK in {id}").into());
        }
        if !native.bridge.is_empty() || !native.r#loop.is_empty() || !native.state.is_empty() {
            return Err(format!("Unsupported extra hooks in {id}").into());
        }
        for module in native.module {
            extras.modules.push(patch::SupportModule {
                id: format!("{id}:{}", module.id),
                file: module.file,
                name: module.name,
                text: fs::read_to_string(path.join(module.source))?,
                public: module.visibility.as_deref() == Some("pub"),
            });
        }
        for row in &native.mixin {
            if row.kind == Kind::Overwrite {
                let func = index
                    .functions
                    .get(&functions::key(&row.target))
                    .ok_or("No function for overwrite")?;
                if row.fingerprint.as_ref() != Some(&func.sha256) {
                    return Err(format!(
                        "Review {id}:{} against {} before overwriting",
                        row.id, func.sha256
                    )
                    .into());
                }
            }
            let mut strings = vec![fs::read_to_string(path.join(&row.helper))?];
            fn collect(v: &toml::Value, strings: &mut Vec<String>) {
                match v {
                    toml::Value::String(s) => strings.push(s.replace('$', " ")),
                    toml::Value::Array(a) => a.iter().for_each(|v| collect(v, strings)),
                    toml::Value::Table(t) => t.values().for_each(|v| collect(v, strings)),
                    _ => (),
                }
            }
            for value in row.options.values() {
                collect(value, &mut strings)
            }
            for text in strings {
                if let Ok(tokens) = text.parse() {
                    patch::idents_in(&tokens, &mut extras.idents)
                }
            }
            owners
                .entry(row.target.clone())
                .or_default()
                .push(id.clone());
        }
        if !native.mixin.is_empty() {
            mods.push((id, version, native.mixin));
        }
    }
    let targets: Vec<_> = owners.keys().cloned().collect();
    let result =
        patch::generate(&root, "horizon_patched", &targets, &extras, &index).map_err(|es| {
            es.iter()
                .map(ToString::to_string)
                .collect::<Vec<_>>()
                .join("\n")
        })?;
    let mut redirects = Vec::new();
    let mut copies = BTreeMap::new();
    for function in result.patched {
        let ids = owners.get_mut(&function.target).ok_or("Missing owner")?;
        ids.sort();
        ids.dedup();
        let expr = function.install.ok_or("Missing install expression")?;
        redirects.push(format!("({:?}, &{:?}, {}),", function.target, ids, expr));
        copies.insert(function.target, function.id);
    }
    for (id, version, mut rows) in mods {
        for row in &mut rows {
            row.target = copies
                .get(&row.target)
                .ok_or("Missing mixin target")?
                .clone();
            // Already checked against the SDK before mapping onto the copied body.
            row.fingerprint = None;
        }
        let mut manifest = toml::Table::new();
        manifest.insert(
            "mod".into(),
            toml::Value::try_from(BTreeMap::from([("id", &id), ("version", &version)]))?,
        );
        manifest.insert(
            "compatibility".into(),
            toml::Value::try_from(BTreeMap::from([("horizon_revision", &pin)]))?,
        );
        manifest.insert("injection".into(), toml::Value::try_from(&rows)?);
        let dir = out.join("mods").join(id);
        fs::create_dir_all(&dir)?;
        fs::write(dir.join("horizon-mixin.toml"), toml::to_string(&manifest)?)?;
    }
    let ws = out.join("workspace");
    let mut packages = Vec::new();
    for (name, code) in result.libs {
        let dir = ws.join(&name);
        fs::create_dir_all(dir.join("src"))?;
        fs::write(dir.join("src/lib.rs"), code)?;
        fs::write(
            dir.join("Cargo.toml"),
            format!(
                "[package]\nname={name:?}\nversion=\"0.0.0\"\nedition=\"2024\"\n[lib]\npath=\"src/lib.rs\"\n"
            ),
        )?;
        packages.push(name);
    }
    fs::write(
        ws.join("Cargo.toml"),
        format!("[workspace]\nresolver=\"2\"\nmembers={packages:?}\n"),
    )?;
    fs::write(ws.join(".horizon-revision"), &pin)?;
    fs::write(out.join("redirects.rs"), redirects.join("\n"))?;
    println!("{} mod targets in {packages:?}", redirects.len());
    Ok(())
}
