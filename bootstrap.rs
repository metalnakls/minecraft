//! Minecraft.app's launch bootstrap: play directly, or open Horizon on request.
use std::ffi::OsString;
use std::os::unix::process::CommandExt;
use std::{env, fs, io, path::PathBuf, process::Command};

const HORIZON_LAUNCHER: &str = "dev.horizon.launcher";
const COMBINED_SESSION: u32 = 0;
const OPTION_OR_COMMAND: u64 = (1 << 19) | (1 << 20);

#[link(name = "CoreGraphics", kind = "framework")]
unsafe extern "C" {
    fn CGEventSourceFlagsState(state_id: u32) -> u64;
}

fn game_args() -> Vec<OsString> {
    env::args_os()
        .skip(1)
        .filter(|arg| !arg.to_string_lossy().starts_with("-psn_"))
        .collect()
}

fn wants_launcher(args: &[OsString], flags: u64) -> bool {
    args.iter().any(|arg| arg == "--launcher")
        || (args.is_empty() && flags & OPTION_OR_COMMAND != 0)
}

fn run() -> io::Result<()> {
    let args = game_args();
    // The query takes a system enum and returns the current flags by value.
    let flags = if args.is_empty() {
        unsafe { CGEventSourceFlagsState(COMBINED_SESSION) }
    } else {
        0
    };
    if wants_launcher(&args, flags) {
        if args.iter().any(|arg| arg == "--print-paths") {
            println!("launcher={HORIZON_LAUNCHER}");
            return Ok(());
        }
        return Err(Command::new("/usr/bin/open")
            .args(["-b", HORIZON_LAUNCHER])
            .exec());
    }
    let executable = env::current_exe()?;
    let binaries = executable
        .parent()
        .ok_or_else(|| io::Error::other("Missing application directory"))?;
    let data = match env::var_os("MCR_DATA_DIR") {
        Some(path) => PathBuf::from(path),
        None => PathBuf::from(
            env::var_os("HOME").ok_or_else(|| io::Error::other("Missing home directory"))?,
        )
        .join("Library/Application Support/mcr"),
    };
    fs::create_dir_all(data.join("logs"))?;
    let resources = env::var_os("MCR_RESOURCES_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|| data.join("resources"));
    let game = binaries.join("horizon-client");
    if args.iter().any(|arg| arg == "--print-paths") {
        println!(
            "game={}\ndata={}\nresources={}",
            game.display(),
            data.display(),
            resources.display()
        );
        return Ok(());
    }
    if !resources.join("horizon-resources.json").is_file() {
        return Err(io::Error::other(format!(
            "Game resources are missing from {}. Run the installer first.",
            resources.display()
        )));
    }
    let log = fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(data.join("logs/app-start.log"))?;
    let mut cmd = Command::new(game);
    cmd.current_dir(&data)
        .arg("--game-dir")
        .arg(&data)
        .arg("--home")
        .arg(&data)
        .arg("--resources")
        .arg(&resources)
        .args(args)
        .stdout(log.try_clone()?)
        .stderr(log);
    // Neither render settings nor the selected world are forced at each start.
    // A legacy skin remains available as an import source. OnceLock
    // offline skins cannot be switched live by the Home picker.
    if env::var_os("MCR_SKIN_PROFILE").is_some() {
        cmd.env_remove("HORIZON_OFFLINE_SKIN");
        cmd.env_remove("HORIZON_OFFLINE_SKIN_MODEL");
    } else if data.join("skin.png").is_file() {
        cmd.env("HORIZON_OFFLINE_SKIN", data.join("skin.png"));
        let model = fs::read_to_string(data.join("skin-model.txt")).unwrap_or_default();
        cmd.env(
            "HORIZON_OFFLINE_SKIN_MODEL",
            if model.trim() == "slim" { "slim" } else { "classic" },
        );
    }
    Err(cmd.exec())
}
fn main() {
    if let Err(error) = run() {
        eprintln!("Minecraft: {error}");
        std::process::exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn direct_by_default_and_launcher_by_request() {
        assert!(!wants_launcher(&[], 0));
        assert!(!wants_launcher(&[], 1 << 17));
        assert!(wants_launcher(&[], 1 << 19));
        assert!(wants_launcher(&[], 1 << 20));
        assert!(wants_launcher(&["--launcher".into()], 0));
        assert!(!wants_launcher(&["--offscreen".into()], OPTION_OR_COMMAND));
    }
}
