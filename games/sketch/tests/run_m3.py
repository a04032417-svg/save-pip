"""Run real ENet peers in distinct Godot processes."""
import os
import signal
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[1]


def run(godot: str, directory: Path, port: int) -> None:
    processes: dict[str, subprocess.Popen] = {}

    def start(role: str, role_port: int = port) -> subprocess.Popen:
        env = {**os.environ, "SKETCH_M3_DIR": str(directory), "SKETCH_M3_PORT": str(role_port),
               "XDG_DATA_HOME": str(directory / role)}
        with (directory / f"{role}.log").open("w") as log:
            process = subprocess.Popen(
                [godot, "--headless", "--path", str(PROJECT), "--", f"--m3-test={role}"],
                env=env, stdout=log, stderr=subprocess.STDOUT,
            )
        processes[role] = process
        return process

    def marker(name: str, seconds: float, host_role: str = "host") -> None:
        deadline = time.monotonic() + seconds
        while not (directory / name).exists():
            if time.monotonic() >= deadline or processes[host_role].poll() is not None:
                raise AssertionError(f"Missing M3 checkpoint: {name}")
            time.sleep(0.025)

    def passed(role: str, seconds: float) -> None:
        if processes[role].wait(timeout=seconds) != 0:
            raise AssertionError(f"M3 {role} failed")

    try:
        start("errors")
        host = start("host")
        marker("listening", 5)
        for role in ("hold", "drop", "survivor"):
            start(role)
        marker("full", 8)
        start("overflow")
        passed("overflow", 5)
        (directory / "overflow-checked").touch()
        passed("hold", 5)
        marker("started", 5)
        passed("drop", 5)
        marker("refilled", 8)
        started = time.time()
        host.kill()
        if host.wait(timeout=1) != -signal.SIGKILL:
            raise AssertionError("Host did not terminate abruptly")
        stamp = directory / "host-killed.tmp"
        stamp.write_text(str(started))
        stamp.replace(directory / "host-killed")
        passed("survivor", 5)
        passed("errors", 2)

        start("stall-host")
        marker("stall-listening", 5, "stall-host")
        stalled = start("stall-client")
        marker("stall-ready", 5, "stall-host")
        stalled.send_signal(signal.SIGSTOP)
        (directory / "stall-suspended").touch()
        passed("stall-host", 5)

        # SS-M4: two raids in a row from the airship hub.
        # Its own port, so nothing left from the earlier scenarios can touch these sessions.
        hub_port = port + 2
        start("hub-host", hub_port)
        marker("hub-listening", 5, "hub-host")
        start("hub-client", hub_port)
        marker("hub-airship-open", 25, "hub-host")
        start("hub-late", hub_port)
        passed("hub-late", 8)
        passed("hub-client", 20)
        passed("hub-host", 10)

        # SS-M5: solo play with bots and no network (the web build's mode).
        start("solo", port + 4)
        passed("solo", 35)

        # SS-F9: bots that play (Builder, Guard, Hauler) in a stage-2 solo raid.
        start("bots", port + 5)
        passed("bots", 100)

        # SS-F8b: today's daily raid (solo).
        start("daily", port + 7)
        passed("daily", 30)

        # SS-16: a guest that loses a running raid comes back to its seat; a stranger may not.
        rejoin_port = port + 6
        start("rejoin-host", rejoin_port)
        marker("rejoin-listening", 5, "rejoin-host")
        start("rejoin-client", rejoin_port)
        start("rejoin-stranger", rejoin_port)
        passed("rejoin-stranger", 30)
        passed("rejoin-client", 40)
        passed("rejoin-host", 20)

        # SS-M4: a purchase races a disconnect and a second buyer. Again its own port.
        race_port = port + 3
        start("race-host", race_port)
        marker("race-listening", 5, "race-host")
        start("race-client", race_port)
        passed("race-client", 20)
        passed("race-host", 10)
    finally:
        for process in processes.values():
            if process.poll() is None:
                process.kill()
                process.wait(timeout=2)
        for role in processes:
            output = (directory / f"{role}.log").read_text()
            print(f"--- {role} ---\n{output.rstrip()}", flush=True)
            if "SCRIPT ERROR" in output or "Parse Error" in output:
                raise AssertionError(f"M3 {role} emitted a script error")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="sketch-m3-") as directory:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        run(sys.argv[1], Path(directory), port)
