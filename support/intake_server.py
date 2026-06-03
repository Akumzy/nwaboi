#!/usr/bin/env python3
import argparse
import hashlib
import json
import re
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse


MAX_UPLOAD_BYTES = 25 * 1024 * 1024
SAFE_NAME = re.compile(r"[^A-Za-z0-9._ -]+")


def safe_archive_name(value: str) -> str:
    name = Path(value or "Nwaboi Support.zip").name
    name = SAFE_NAME.sub("_", name).strip(" .")
    if not name:
        name = "Nwaboi Support.zip"
    if not name.lower().endswith(".zip"):
        name += ".zip"
    return name


class IntakeHandler(BaseHTTPRequestHandler):
    server_version = "NwaboiSupportIntake/0.1"

    def do_POST(self) -> None:
        parsed = urlparse(self.path)
        if parsed.path != "/nwaboi/support":
            self.respond_json(404, {"error": "not_found"})
            return

        if self.headers.get("Content-Type", "").split(";")[0].strip() != "application/zip":
            self.respond_json(415, {"error": "content_type_must_be_application_zip"})
            return

        try:
            content_length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self.respond_json(400, {"error": "invalid_content_length"})
            return

        if content_length <= 0:
            self.respond_json(400, {"error": "empty_upload"})
            return

        if content_length > self.server.max_upload_bytes:
            self.respond_json(413, {"error": "upload_too_large"})
            return

        body = self.rfile.read(content_length)
        if not body.startswith(b"PK"):
            self.respond_json(400, {"error": "payload_is_not_a_zip_archive"})
            return

        received_at = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
        digest = hashlib.sha256(body).hexdigest()
        archive_name = safe_archive_name(self.headers.get("X-Nwaboi-Support-Archive", ""))
        ticket = f"{int(time.time())}-{digest[:12]}"
        ticket_dir = self.server.storage_dir / ticket
        ticket_dir.mkdir(parents=True, exist_ok=True)

        archive_path = ticket_dir / archive_name
        archive_path.write_bytes(body)

        metadata = {
            "ticket": ticket,
            "receivedAt": received_at,
            "archiveName": archive_name,
            "sha256": digest,
            "sizeBytes": len(body),
            "remoteAddress": self.client_address[0],
            "contentType": self.headers.get("Content-Type"),
        }
        (ticket_dir / "metadata.json").write_text(json.dumps(metadata, indent=2, sort_keys=True) + "\n", encoding="utf-8")

        self.respond_json(201, {"ticket": ticket, "sha256": digest, "sizeBytes": len(body)})

    def log_message(self, format: str, *args: object) -> None:
        if self.server.quiet:
            return
        super().log_message(format, *args)

    def respond_json(self, status: int, payload: dict) -> None:
        data = json.dumps(payload, sort_keys=True).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


class IntakeServer(ThreadingHTTPServer):
    def __init__(self, server_address, RequestHandlerClass, storage_dir: Path, max_upload_bytes: int, quiet: bool):
        super().__init__(server_address, RequestHandlerClass)
        self.storage_dir = storage_dir
        self.max_upload_bytes = max_upload_bytes
        self.quiet = quiet


def main() -> None:
    parser = argparse.ArgumentParser(description="Nwaboi support bundle intake service.")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", default=8765, type=int)
    parser.add_argument("--storage-dir", default="./support-intake-data")
    parser.add_argument("--max-upload-mb", default=25, type=int)
    parser.add_argument("--quiet", action="store_true")
    args = parser.parse_args()

    storage_dir = Path(args.storage_dir).expanduser().resolve()
    storage_dir.mkdir(parents=True, exist_ok=True)
    max_upload_bytes = max(1, args.max_upload_mb) * 1024 * 1024

    server = IntakeServer(
        (args.host, args.port),
        IntakeHandler,
        storage_dir=storage_dir,
        max_upload_bytes=max_upload_bytes,
        quiet=args.quiet,
    )

    print(f"Nwaboi support intake listening on http://{args.host}:{args.port}/nwaboi/support")
    print(f"Writing uploads to {storage_dir}")
    server.serve_forever()


if __name__ == "__main__":
    main()
