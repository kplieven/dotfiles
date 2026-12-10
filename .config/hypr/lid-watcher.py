#!/usr/bin/python3
"""Keep laptop internal display in sync across hotplug and suspend/resume."""

import os
import socket
import subprocess
import threading
import time

INTERNAL = "eDP-1"
LID_SCRIPT = os.path.expanduser("~/.config/hypr/lid.sh")


def run_lid(action: str) -> None:
    subprocess.Popen(
        [LID_SCRIPT, action],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def watch_hypr_socket() -> None:
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    if not sig:
        return
    sock_path = os.path.join(runtime, "hypr", sig, ".socket2.sock")

    while True:
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.connect(sock_path)
                buf = b""
                while True:
                    chunk = s.recv(4096)
                    if not chunk:
                        break
                    buf += chunk
                    while b"\n" in buf:
                        line, buf = buf.split(b"\n", 1)
                        text = line.decode("utf-8", errors="ignore")
                        if text.startswith(("monitoradded>>", "monitorremoved>>")):
                            mon = text.split(">>", 1)[1].strip()
                            if mon and mon != INTERNAL:
                                run_lid("sync")
        except OSError:
            time.sleep(2)


def watch_logind_sleep() -> None:
    cmd = [
        "/usr/bin/gdbus",
        "monitor",
        "--system",
        "--dest",
        "org.freedesktop.login1",
        "--object-path",
        "/org/freedesktop/login1",
    ]
    while True:
        try:
            proc = subprocess.Popen(
                cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                bufsize=1,
            )
            assert proc.stdout is not None
            for line in proc.stdout:
                if "PrepareForSleep" in line and "false" in line.lower():
                    run_lid("wake")
                elif "LidClosed" in line:
                    run_lid("sync")
            proc.wait()
        except OSError:
            pass
        time.sleep(2)


def main() -> None:
    t1 = threading.Thread(target=watch_hypr_socket, daemon=True)
    t2 = threading.Thread(target=watch_logind_sleep, daemon=True)
    t1.start()
    t2.start()
    t1.join()
    t2.join()


if __name__ == "__main__":
    main()
