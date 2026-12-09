"""A stand-in NeuroDash server for tests: the same wire protocol sender.py and agent.py use.

    python fake_server.py --port 5099 --state <folder> [--busy ID ...]

Every request: 4-byte length + JSON header.
  action claim_user / check_user / release   -> 4-byte length + JSON reply
  action sync                                -> 4-byte length + JSON reply (the patient list below)
  no action, "filename"                      -> file_size bytes follow; reply is plain JSON (a session upload)
  action assessment                          -> reply {"send": true}, the zip's bytes follow, reply again
--busy IDs are held by another laptop ("OTHER-LAPTOP"), so a claim of them is refused.
What happened is written to <state>/events.jsonl (one JSON object per line) and uploads to <state>/uploads/.
"""

import argparse
import json
import socket
import threading
import time
from pathlib import Path

PATIENTS = [
    {"user_id": "SIT001", "status": "active", "side": "left", "devices": ["SITAR"], "assessment_devices": []},
    {"user_id": "Sit_002", "status": "active", "side": "right", "devices": ["SITAR", "MARS"], "assessment_devices": []},
    {"user_id": "SIT003", "status": "discharged", "side": "left", "devices": ["SITAR"], "assessment_devices": []},
    {"user_id": "MARS01", "status": "active", "side": "left", "devices": ["MARS"], "assessment_devices": []},
    {"user_id": "BUSY01", "status": "active", "side": "right", "devices": ["SITAR"], "assessment_devices": []},
]
VERSION = 7


def read_exact(conn, size):
    data = bytearray()
    while len(data) < size:
        packet = conn.recv(size - len(data))
        if not packet:
            raise ConnectionError("closed")
        data.extend(packet)
    return bytes(data)


class FakeServer:
    def __init__(self, port, state, busy):
        self.port = port
        self.state = Path(state)
        (self.state / "uploads").mkdir(parents=True, exist_ok=True)
        self.holders = {b.upper(): "OTHER-LAPTOP" for b in busy}
        self.lock = threading.Lock()

    def log(self, **event):
        event["t"] = time.time()
        with self.lock, open(self.state / "events.jsonl", "a", encoding="utf-8") as f:
            f.write(json.dumps(event) + "\n")

    def reply(self, conn, body):
        data = json.dumps(body).encode("utf-8")
        conn.sendall(len(data).to_bytes(4, "big") + data)

    def handle(self, conn):
        with conn:
            size = int.from_bytes(read_exact(conn, 4), "big")
            header = json.loads(read_exact(conn, size).decode("utf-8"))
            action = header.get("action")
            client = header.get("client_id", "")
            user = str(header.get("user_id", "")).upper()

            if action == "claim_user":
                with self.lock:
                    holder = self.holders.get(user)
                    if holder and holder != client:
                        ok = False
                    else:
                        self.holders[user] = client
                        ok = True
                self.log(action=action, user=user, client=client, device=header.get("device_id"), claimed=ok)
                body = {"success": True, "claimed": ok}
                if not ok:
                    body["in_use_by"] = {"device": "SITAR", "client": holder, "seconds_ago": 4}
                return self.reply(conn, body)

            if action == "release":
                with self.lock:
                    released = self.holders.get(user) == client
                    if released:
                        del self.holders[user]
                self.log(action=action, user=user, client=client, released=released)
                return self.reply(conn, {"success": True, "released": released})

            if action == "check_user":
                holder = self.holders.get(user)
                in_use = bool(holder and holder != client)
                return self.reply(conn, {"success": True, "in_use": in_use,
                                         "in_use_by": {"client": holder} if in_use else None})

            if action == "sync":
                self.log(action=action, client=client, device=header.get("device_id"))
                if int(header.get("patients_version", 0)) == VERSION:
                    return self.reply(conn, {"success": True, "up_to_date": True, "version": VERSION})
                return self.reply(conn, {"success": True, "up_to_date": False, "version": VERSION,
                                         "updated_at": "2026-12-08T10:00:00", "view": "test", "patients": PATIENTS})

            if action == "assessment":
                # The offer: say "send", then the zip's bytes follow and get a second reply.
                self.reply(conn, {"success": True, "send": True})
                data = read_exact(conn, int(header["file_size"]))
                name = f"assessment-{header.get('patient_id')}-{header.get('limb')}-{header.get('timepoint')}.zip"
                (self.state / "uploads" / name).write_bytes(data)
                self.log(action="assessment", user=header.get("patient_id"), limb=header.get("limb"),
                         timepoint=header.get("timepoint"), size=len(data), client=client, device=header.get("device_id"))
                return self.reply(conn, {"success": True})

            if "filename" in header:
                data = read_exact(conn, int(header["file_size"]))
                n = len(list((self.state / "uploads").iterdir())) + 1
                (self.state / "uploads" / f"{n:03d}-{header['filename']}").write_bytes(data)
                self.log(action="upload", filename=header["filename"], size=len(data), client=client,
                         device=header.get("device_id"))
                conn.sendall(json.dumps({"success": True}).encode("utf-8"))
                return

            self.reply(conn, {"success": False, "message": "unknown request"})

    def serve(self):
        sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        sock.bind(("127.0.0.1", self.port))
        sock.listen(16)
        self.log(action="listening", port=self.port)
        while True:
            conn, _ = sock.accept()
            threading.Thread(target=self._safe, args=(conn,), daemon=True).start()

    def _safe(self, conn):
        try:
            self.handle(conn)
        except Exception as error:  # a broken request must not stop the server
            self.log(action="error", message=str(error))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=5099)
    parser.add_argument("--state", required=True)
    parser.add_argument("--busy", nargs="*", default=[])
    args = parser.parse_args()
    FakeServer(args.port, args.state, args.busy).serve()


if __name__ == "__main__":
    main()
