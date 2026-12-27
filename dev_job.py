"""One terminal-independent build per workspace. Only its parent signals the build group."""
import fcntl
import os
from pathlib import Path
import signal
import socket
import subprocess
import sys

CONTROLS = ("status", "pause", "resume", "cancel")


def control(folder, action):
    # Never signal a PID read from disk. After a crash or reboot it may belong to another job.
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(5)
        try:
            client.connect(str(folder / "build.sock"))
            client.sendall(action.encode())
            client.shutdown(socket.SHUT_WR)
            result = client.makefile("r").read().strip()
            if not result:
                raise RuntimeError("build finished during request. check ./dev status")
            return result
        except (FileNotFoundError, ConnectionRefusedError):
            if action != "status":
                raise RuntimeError("no active background build") from None
            last = folder / "build.result"
            return last.read_text().strip() if last.is_file() else "no background build"


def start(folder, command):
    path = folder / "build.sock"
    log = folder / "build.log"
    with os.fdopen(os.open(log, os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW, 0o600), "wb") as out:
        try:
            fcntl.flock(out, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise RuntimeError("a build is already active. check ./dev status") from None
        with socket.socket(socket.AF_UNIX) as server:
            if path.is_socket() and not path.is_symlink():
                path.unlink()
            server.bind(str(path))
            path.chmod(0o600)
            server.listen()
            out.truncate(0)
            # The supervisor inherits the log's lock. No terminal, login item or restart policy.
            subprocess.Popen(
                [sys.executable, "-B", __file__, str(server.fileno()), *command],
                cwd=folder, start_new_session=True, pass_fds=(server.fileno(),),
                stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT,
            )
    print(control(folder, "status"), log, flush=True)


def supervise(server, command):
    server.settimeout(0.4)
    with subprocess.Popen(command, process_group=0) as build:
        state = "running"
        try:
            while build.poll() is None:
                try:
                    client, _ = server.accept()
                except TimeoutError:
                    continue
                with client:
                    client.settimeout(1)
                    try:
                        action = client.makefile("r").read(16)
                        if action == "pause" and state == "running":
                            os.killpg(build.pid, signal.SIGSTOP)
                            state = "paused"
                        elif action == "resume" and state == "paused":
                            os.killpg(build.pid, signal.SIGCONT)
                            state = "running"
                        elif action == "cancel" and state != "cancelling":
                            os.killpg(build.pid, signal.SIGTERM)
                            if state == "paused":
                                os.killpg(build.pid, signal.SIGCONT)
                            state = "cancelling"
                        client.sendall((state + "\n").encode())
                    except (ConnectionError, TimeoutError):
                        continue
        finally:
            if build.poll() is None:
                os.killpg(build.pid, signal.SIGTERM)
                os.killpg(build.pid, signal.SIGCONT)
        if state == "cancelling":
            return "cancelled"
        return "finished" if build.returncode == 0 else f"failed (exit {build.returncode})"


if __name__ == "__main__":
    result = Path("build.result")
    with socket.socket(fileno=int(sys.argv[1])) as listener:
        try:
            if result.is_symlink():
                raise RuntimeError("refusing linked build result")
            result.write_text("interrupted. restart the build to reuse the cache\n")
            result.write_text(supervise(listener, sys.argv[2:]) + "\n")
        finally:
            Path("build.sock").unlink(missing_ok=True)
