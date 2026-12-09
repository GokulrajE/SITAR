"""Starts the NeuroDash laptop agent (agent.py) for SITAR. SITAR runs this when the agent is not answering:

    python run_agent.py --settings <SITAR developer settings JSON>

It points agent.py at sender_sitar.py (SITAR's device ID and per-patient sessions files), sets the agent's port from the
settings, writes the agent's output to <data root>/neurodash/agent.log and then runs agent.py as if it were started on
its own. agent.py itself is not changed.
"""

import json
import os
import runpy
import sys
import threading
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEFAULT_AGENT = r"C:\agent.py"

# A change to one of these in SITAR's developer settings stops this agent; SITAR then starts it with the new values.
AGENT_KEYS = ("server_ip", "server_port", "agent_port", "device_id", "client_name", "agent_script", "sender_script",
              "patients_path", "data_root")
WATCH_SECONDS = 2
LOCK_TRIES = 12  # x 0.5 s: longer than an old agent takes to stop after a settings change


def watch_settings(path, started_with):
    """Ends the process when the agent's own settings change (an agent cannot be told new ones while running)."""

    while True:
        time.sleep(WATCH_SECONDS)
        try:
            now = json.loads(Path(path).read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        if any(now.get(k) != started_with.get(k) for k in AGENT_KEYS):
            print("--- settings changed: agent stopping so SITAR can start it again ---")
            os._exit(0)


def main():
    sys.path.insert(0, str(HERE))
    os.environ["NEURODASH_SENDER"] = "sender_sitar"

    if "--settings" in sys.argv[:-1]:
        os.environ["NEURODASH_SITAR_SETTINGS"] = sys.argv[sys.argv.index("--settings") + 1]

    import sender_sitar  # reads the settings

    settings = sender_sitar.SETTINGS
    os.environ["NEURODASH_AGENT_PORT"] = str(settings.get("agent_port") or 5055)
    # Where agent.py keeps its record of sent assessments (it defaults to C:\NeuroDash).
    os.environ.setdefault("NEURODASH_ASSESSMENT_STATE", str(Path(sender_sitar.PATIENTS_FILE).parent))

    log_dir = sender_sitar.DATA_ROOT / "neurodash"
    log_dir.mkdir(parents=True, exist_ok=True)

    # One agent per laptop: the lock is held as long as this process runs (Windows lets two
    # servers share a port, so the port alone does not stop a second copy).
    # After a settings change the old agent needs up to WATCH_SECONDS to stop: wait that long.
    lock = open(log_dir / "agent.lock", "a+")
    try:
        import msvcrt
    except ImportError:
        msvcrt = None  # not Windows
    if msvcrt:
        for attempt in range(LOCK_TRIES):
            try:
                lock.seek(0)
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
                break
            except OSError:
                time.sleep(0.5)
        else:
            sys.exit(0)  # another agent is already running

    log = open(log_dir / "agent.log", "a", encoding="utf-8", buffering=1)
    sys.stdout = sys.stderr = log
    print(f"--- agent starting (pid {os.getpid()}) ---")

    settings_file = os.environ.get("NEURODASH_SITAR_SETTINGS")
    if settings_file:
        threading.Thread(target=watch_settings, args=(settings_file, dict(settings)), daemon=True).start()

    agent = settings.get("agent_script") or DEFAULT_AGENT
    sys.argv = [agent]
    runpy.run_path(agent, run_name="__main__")


if __name__ == "__main__":
    main()
