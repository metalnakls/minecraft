"""Use Horizon's builder and its existing Cargo cache from a clean checkout."""
from pathlib import Path
import sys


def staging_command(command, root):
    # Horizon runs the staging tool from stage.next, a fresh source copy on
    # every invocation. Only the files the generator processes belong there.
    # Cargo should track generator inputs at their stable checkout paths.
    if command[:2] != ["cargo", "run"] or command[-1:] != ["--"] or "--manifest-path" in command:
        raise RuntimeError("Review the updated Horizon staging command")
    return [*command[:-1], "--manifest-path", str(root / "Cargo.toml"), "--"]


if __name__ == "__main__":
    import dev
    root = Path.cwd().resolve()
    pin, output = sys.argv[1:]
    destination = dev.sdk_path(pin).with_name(dev.sdk_path(pin).name + ".building")
    dev.require(root == dev.ENGINE and Path(output) == destination and not destination.exists()
                and not destination.is_symlink(), "Invalid SDK staging folder")
    dev.require(dev.revision() == pin and not dev.git(root, "status", "--porcelain"),
                "Only a clean checkout can supply the generator")
    sys.path.insert(0, str(root))
    from tools import prebuilt_game

    prebuilt_game.STAGE_TOOL = staging_command(prebuilt_game.STAGE_TOOL, root)
    # A cancellation during assembly must not leave a half-written SDK for promotion.
    # Horizon recreates this generated output from the Cargo cache on the next run.
    work = destination.with_name(destination.name + ".partial")
    dev.require(not work.is_symlink(), "Invalid SDK assembly folder")
    prebuilt_game.build(work, server=False)
    work.rename(destination)
