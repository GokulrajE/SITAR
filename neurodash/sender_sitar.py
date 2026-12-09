"""NeuroDash sender for SITAR.

SITAR keeps one data folder per patient (<data root>/data/<ID>/sessions/sessions.csv), not the single PLUTO/MARS folder
that sender.py reads from uploadStatus.txt. This module reuses sender.py for everything that talks to the server (the
patient lock, the patient-list sync, nudges) and only changes what is SITAR's own:

  * DEVICE_ID "SITAR" and this laptop's CLIENT_ID (from SITAR's developer settings)
  * sessions_file_for(patient): the file agent.py watches for a trial ending
  * upload_sessions(patient): sends that patient's sessions.csv after every trial. The server knows whose file it is from
    the file's own preheader (":Device: SITAR", ":User: <ID>").

The settings come from SITAR's developer settings file (JSON), given with --settings or NEURODASH_SITAR_SETTINGS:
    server_ip, server_port, device_id, client_name, data_root, sender_script, patients_path
(client_name and patients_path are client_id and patients_file with "automatic" worked out by SITAR)

Used two ways:
    agent.py imports it as its sender (run_agent.py sets this up)
    python sender_sitar.py --upload <ID> --settings <file>     exit code 0 = sent, 1 = not sent
    python sender_sitar.py --sync --settings <file>            refresh patients.json now
"""

import importlib.util
import json
import os
import socket
import sys
from pathlib import Path

DEFAULT_SENDER = r"C:\sender.py"
UPLOAD_TIMEOUT_SECONDS = 30


def _settings_path():
    if "--settings" in sys.argv[:-1]:
        return sys.argv[sys.argv.index("--settings") + 1]
    return os.environ.get("NEURODASH_SITAR_SETTINGS", "")


def load_settings(path=None):
    path = path or _settings_path()
    if not path:
        return {}
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}


SETTINGS = load_settings()

CLIENT_NAME = str(SETTINGS.get("client_name") or SETTINGS.get("client_id") or "")
PATIENTS_PATH = str(SETTINGS.get("patients_path") or SETTINGS.get("patients_file") or "")

# sender.py reads NEURODASH_CLIENT_ID when it is loaded: set it first.
if CLIENT_NAME:
    os.environ["NEURODASH_CLIENT_ID"] = CLIENT_NAME


def _load_base(path):
    """sender.py, loaded from its own path and registered as the module "sender"."""

    spec = importlib.util.spec_from_file_location("sender", path)
    module = importlib.util.module_from_spec(spec)
    sys.modules["sender"] = module
    spec.loader.exec_module(module)
    return module


base = _load_base(SETTINGS.get("sender_script") or DEFAULT_SENDER)

# sender.py's functions read these from their own module: change them there, and mirror them here for agent.py.
base.DEVICE_ID = str(SETTINGS.get("device_id") or "SITAR")
base.SERVER_IP = str(SETTINGS.get("server_ip") or base.SERVER_IP)
base.SERVER_PORT = int(SETTINGS.get("server_port") or base.SERVER_PORT)
if CLIENT_NAME:
    base.CLIENT_ID = CLIENT_NAME
# One list per device, so SITAR never overwrites PLUTO's or MARS's C:\NeuroDash\patients.json on a shared laptop.
base.PATIENTS_FILE = Path(PATIENTS_PATH or rf"C:\NeuroDash\{base.DEVICE_ID}\patients.json")
base.CSV_FILES = []  # no PLUTO-style shared folder; HomerIDs are not used by SITAR

DEVICE_ID = base.DEVICE_ID
CLIENT_ID = base.CLIENT_ID
SERVER_IP = base.SERVER_IP
SERVER_PORT = base.SERVER_PORT
PATIENTS_FILE = base.PATIENTS_FILE
DATA_ROOT = Path(SETTINGS.get("data_root") or Path.home() / "Documents" / "SITAR")


def __getattr__(name):
    """Everything else agent.py asks for (PatientInUse, _ask_server, sync_patients, listen_for_nudge, ...) is sender.py's."""

    return getattr(base, name)


def sessions_file_for(patient):
    """This patient's sessions.csv (one row per trial), or None while no patient is logged in."""

    if not patient:
        return None
    return DATA_ROOT / "data" / str(patient) / "sessions" / "sessions.csv"


def upload_sessions(patient, timeout=UPLOAD_TIMEOUT_SECONDS):
    """Send this patient's sessions.csv, the same way sender.py sends PLUTO's. Returns (ok, message)."""

    path = sessions_file_for(patient)

    if path is None or not path.exists():
        return False, f"no sessions.csv for {patient}"

    size = path.stat().st_size
    header = json.dumps({
        "device_id": DEVICE_ID,
        "client_id": CLIENT_ID,
        "filename": path.name,
        "file_size": size,
    }).encode("utf-8")

    try:
        with socket.create_connection((SERVER_IP, SERVER_PORT), timeout=timeout) as client:
            client.sendall(len(header).to_bytes(4, "big"))
            client.sendall(header)

            with open(path, "rb") as handle:
                for block in iter(lambda: handle.read(64 * 1024), b""):
                    client.sendall(block)

            reply = json.loads(client.recv(4096).decode("utf-8"))
    except (OSError, ValueError) as error:
        return False, str(error)

    if reply.get("success"):
        return True, "sent"

    return False, str(reply.get("message", "the server refused the file"))


def main(argv):
    if "--upload" in argv[:-1]:
        patient = argv[argv.index("--upload") + 1]
        ok, message = upload_sessions(patient)
        print(f"Upload {patient}: {message}")
        return 0 if ok else 1

    if "--sync" in argv:
        base.sync_patients()
        return 0

    print("Usage: sender_sitar.py --upload <ID> --settings <file>  |  --sync --settings <file>")
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
