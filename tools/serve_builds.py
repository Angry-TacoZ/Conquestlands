#!/usr/bin/env python3
"""Package rolling Windows builds, keep local archived copies, and serve over LAN.

Layout under ``build/`` (gitignored):
    share/conquestlands_builds/
        .builds_index.json
        conquestlandsv001.zip
        conquestlandsv002.zip
        ... (keeps the N most recent builds, default 5)
    local_builds/
        conquestlandsv001/
            Conquestlands.exe
            libterrain.windows.release.x86_64.dll
        conquestlandsv002/
            ...
"""

from __future__ import annotations

import argparse
import hashlib
import html
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import zipfile
from datetime import datetime, timezone
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any
from urllib.parse import unquote, urlsplit

BUILDS_SUBDIR = "conquestlands_builds"
LOCAL_BUILDS_SUBDIR = "local_builds"
INDEX_FILENAME = ".builds_index.json"
REQUIRED_FILES = ("Conquestlands.exe", "libterrain.windows.release.x86_64.dll")
BUILD_NAME_RE = re.compile(r"^conquestlandsv(\d{3,})\.zip$")
LOCAL_DIR_RE = re.compile(r"^conquestlandsv(\d{3,})$")
VERSION_SPEC_RE = re.compile(r"^(?:conquestlands)?v?(\d+)$", re.IGNORECASE)
DEFAULT_MAX_BUILDS = 5
DEFAULT_PORT = 8000
DEFAULT_BIND = "0.0.0.0"
STREAM_CHUNK_BYTES = 1024 * 1024


def _default_repo_root() -> Path:
    return Path(__file__).resolve().parent.parent


def _default_local_dir(share_dir: str | Path) -> Path:
    share = Path(share_dir)
    # Preserve build/share + build/local_builds. Custom shares own their cache.
    if share.name == "share":
        return share.parent / LOCAL_BUILDS_SUBDIR
    return share / LOCAL_BUILDS_SUBDIR


def _sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        while True:
            chunk = fh.read(STREAM_CHUNK_BYTES)
            if not chunk:
                break
            digest.update(chunk)
    return digest.hexdigest()


def _get_git_metadata(repo_root: Path | None) -> tuple[str, str]:
    if repo_root is None:
        return "unknown", ""
    try:
        commit = subprocess.check_output(
            ["git", "-C", str(repo_root), "rev-parse", "--short", "HEAD"],
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=5,
        ).strip()
        subject = subprocess.check_output(
            ["git", "-C", str(repo_root), "log", "-1", "--pretty=%s"],
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=5,
        ).strip()
        return (commit or "unknown"), subject
    except (OSError, subprocess.SubprocessError):
        return "unknown", ""


def _load_index(builds_dir: Path) -> dict[str, Any]:
    index_path = builds_dir / INDEX_FILENAME
    if not index_path.is_file():
        return {"next_version": 1, "builds": {}}
    try:
        raw = json.loads(index_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {"next_version": 1, "builds": {}}
    if not isinstance(raw, dict):
        return {"next_version": 1, "builds": {}}
    builds = raw.get("builds")
    if not isinstance(builds, dict):
        builds = {}
    next_ver = raw.get("next_version", 1)
    if not isinstance(next_ver, int) or next_ver < 1:
        next_ver = 1
    return {"next_version": next_ver, "builds": builds}


def _save_index(builds_dir: Path, data: dict[str, Any]) -> None:
    index_path = builds_dir / INDEX_FILENAME
    tmp_path = builds_dir / f"{INDEX_FILENAME}.tmp"
    payload = json.dumps(data, indent=2, sort_keys=True) + "\n"
    try:
        tmp_path.write_text(payload, encoding="utf-8")
        os.replace(tmp_path, index_path)
    finally:
        if tmp_path.exists():
            tmp_path.unlink(missing_ok=True)


def _scan_zip_versions(builds_dir: Path) -> list[tuple[int, Path]]:
    if not builds_dir.is_dir():
        return []
    found: list[tuple[int, Path]] = []
    for entry in builds_dir.iterdir():
        if not entry.is_file():
            continue
        match = BUILD_NAME_RE.fullmatch(entry.name)
        if match:
            found.append((int(match.group(1)), entry))
    found.sort(key=lambda item: item[0], reverse=True)
    return found


def _scan_local_versions(local_dir: Path) -> list[tuple[int, Path]]:
    if not local_dir.is_dir():
        return []
    found: list[tuple[int, Path]] = []
    for entry in local_dir.iterdir():
        if not entry.is_dir():
            continue
        match = LOCAL_DIR_RE.fullmatch(entry.name)
        if match:
            found.append((int(match.group(1)), entry))
    found.sort(key=lambda item: item[0], reverse=True)
    return found


def _has_required_files(folder: Path) -> bool:
    return folder.is_dir() and all((folder / name).is_file() for name in REQUIRED_FILES)


def _safe_extract_zip(zip_path: Path, target_dir: Path) -> None:
    """Safely extract ``zip_path`` into ``target_dir`` rejecting path traversal."""
    local_root = target_dir.parent
    local_root.mkdir(parents=True, exist_ok=True)
    tmp_dir = local_root / f".{target_dir.name}.extract.tmp"
    if tmp_dir.exists():
        shutil.rmtree(tmp_dir, ignore_errors=True)
    tmp_dir.mkdir(parents=True, exist_ok=True)
    tmp_root_resolved = tmp_dir.resolve()
    try:
        with zipfile.ZipFile(zip_path, "r") as zf:
            for info in zf.infolist():
                member_name = info.filename
                if (
                    "\x00" in member_name
                    or "\\" in member_name
                    or member_name.startswith("/")
                    or ".." in member_name.split("/")
                ):
                    raise ValueError(f"Unsafe zip entry rejected: {member_name}")
                dest = (tmp_dir / member_name).resolve()
                if dest != tmp_root_resolved and tmp_root_resolved not in dest.parents:
                    raise ValueError(f"Zip entry escapes target directory: {member_name}")
                if info.is_dir():
                    dest.mkdir(parents=True, exist_ok=True)
                else:
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    with zf.open(info, "r") as src, dest.open("wb") as out:
                        shutil.copyfileobj(src, out, length=STREAM_CHUNK_BYTES)
        if not _has_required_files(tmp_dir):
            raise FileNotFoundError(
                f"Extracted archive {zip_path.name} is missing required files: {', '.join(REQUIRED_FILES)}"
            )
        if target_dir.exists():
            shutil.rmtree(target_dir)
        os.replace(tmp_dir, target_dir)
    finally:
        if tmp_dir.exists():
            shutil.rmtree(tmp_dir, ignore_errors=True)


def package_build(
    windows_dir: str | Path,
    share_dir: str | Path,
    max_builds: int = DEFAULT_MAX_BUILDS,
    repo_root: str | Path | None = None,
    local_dir: str | Path | None = None,
) -> dict[str, Any]:
    """Zip ``windows_dir`` into ``conquestlandsvNNN.zip``, save a local copy, and prune old builds."""
    if max_builds < 1:
        raise ValueError("max_builds must be at least 1")

    win_path = Path(windows_dir)
    if not win_path.is_dir():
        raise FileNotFoundError(f"Windows build directory not found: {win_path}")

    missing = [name for name in REQUIRED_FILES if not (win_path / name).is_file()]
    if missing:
        raise FileNotFoundError(
            f"Missing required Windows build file(s) in {win_path}: {', '.join(missing)}"
        )

    builds_dir = Path(share_dir) / BUILDS_SUBDIR
    builds_dir.mkdir(parents=True, exist_ok=True)
    local_root = Path(local_dir) if local_dir is not None else _default_local_dir(share_dir)

    index = _load_index(builds_dir)
    existing = _scan_zip_versions(builds_dir)
    existing_local = _scan_local_versions(local_root)
    max_existing = max(
        existing[0][0] if existing else 0,
        existing_local[0][0] if existing_local else 0,
    )
    version = max(int(index["next_version"]), max_existing + 1, 1)

    label = f"v{version:03d}"
    folder_name = f"conquestlands{label}"
    filename = f"{folder_name}.zip"
    final_zip = builds_dir / filename
    final_local_dir = local_root / folder_name
    local_root.mkdir(parents=True, exist_ok=True)
    commit, commit_subject = _get_git_metadata(Path(repo_root) if repo_root else None)
    # Drop stale records left by interrupted cleanup or manually removed files.
    active = {str(v) for v, _ in existing}
    active.update(str(v) for v, _ in existing_local)
    builds_meta = {k: v for k, v in index["builds"].items() if k in active}
    new_index = {"next_version": version + 1, "builds": builds_meta}

    # Stage on the same volumes as the destinations. Zip the local snapshot so
    # a subsequent export cannot change only one copy of this version.
    with tempfile.TemporaryDirectory(dir=local_root) as staging, tempfile.TemporaryDirectory(
        dir=builds_dir
    ) as packaging:
        snapshot = Path(staging) / folder_name
        snapshot.mkdir()
        tmp_zip = Path(packaging) / filename
        with zipfile.ZipFile(tmp_zip, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
            for name in REQUIRED_FILES:
                shutil.copy2(win_path / name, snapshot / name)
                zf.write(snapshot / name, arcname=name)

        entry = {
            "version": version,
            "label": label,
            "filename": filename,
            "commit": commit,
            "commit_subject": commit_subject,
            "built_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC"),
            "size_bytes": tmp_zip.stat().st_size,
            "sha256": _sha256_file(tmp_zip),
            "local_dir": str(final_local_dir),
            "local_exe": str(final_local_dir / REQUIRED_FILES[0]),
        }
        builds_meta[str(version)] = entry
        # Readers discover builds by ZIP name. Publish that name last.
        snapshot.rename(final_local_dir)
        try:
            had_index = (builds_dir / INDEX_FILENAME).exists()
            _save_index(builds_dir, new_index)
            try:
                os.replace(tmp_zip, final_zip)
            except OSError:
                if had_index:
                    _save_index(builds_dir, index)
                else:
                    (builds_dir / INDEX_FILENAME).unlink(missing_ok=True)
                raise
        except OSError:
            final_local_dir.rename(snapshot)
            raise

    pruned: list[str] = []
    pruned_local: list[str] = []
    # Only remove folders paired with this share's expired ZIPs. Never sweep
    # unrelated version directories just because they are absent from this index.
    expired = set()
    for old_ver, old_path in existing[max_builds - 1:]:
        try:
            old_path.unlink(missing_ok=True)
        except OSError as exc:
            print(f"[package] Warning: deferring {old_path.name} cleanup until next build: {exc}",
                  file=sys.stderr)
            continue
        pruned.append(old_path.name)
        expired.add(old_ver)

    for old_ver, old_local in existing_local:
        meta = builds_meta.get(str(old_ver))
        if old_ver not in expired and not (isinstance(meta, dict) and meta.get("cleanup_pending")):
            continue
        if isinstance(meta, dict) and meta.get("local_dir"):
            if Path(str(meta.get("local_dir"))).resolve() != old_local.resolve():
                continue
        try:
            shutil.rmtree(old_local)
            pruned_local.append(old_local.name)
            expired.add(old_ver)
        except OSError as exc:
            # Retry only this share's locked folder on the next run.
            builds_meta[str(old_ver)] = {"local_dir": str(old_local), "cleanup_pending": True}
            expired.discard(old_ver)
            print(f"[package] Warning: could not prune {old_local.name}: {exc}", file=sys.stderr)

    if pruned or pruned_local:
        for old_ver in expired:
            builds_meta.pop(str(old_ver), None)
        # A failed metadata cleanup is harmless: readers only list existing ZIPs.
        try:
            _save_index(builds_dir, new_index)
        except OSError as exc:
            print(f"[package] Warning: could not trim old index entries: {exc}", file=sys.stderr)

    return {
        **entry,
        "path": str(final_zip),
        "remaining_count": len(existing) + 1 - len(pruned),
        "pruned": pruned,
        "pruned_local": pruned_local,
    }


def list_builds(
    share_dir: str | Path,
    local_dir: str | Path | None = None,
) -> list[dict[str, Any]]:
    """Return available build archives sorted newest first."""
    builds_dir = Path(share_dir) / BUILDS_SUBDIR
    local_root = Path(local_dir) if local_dir is not None else _default_local_dir(share_dir)
    versions = _scan_zip_versions(builds_dir)
    index = _load_index(builds_dir)
    meta_map: dict[str, Any] = index.get("builds", {})
    results: list[dict[str, Any]] = []

    for version, path in versions:
        try:
            stat = path.stat()
        except FileNotFoundError:
            continue  # Pruned after the directory scan.
        meta = meta_map.get(str(version), {})
        if not isinstance(meta, dict):
            meta = {}
        label = str(meta.get("label") or f"v{version:03d}")
        folder_path = local_root / f"conquestlands{label}"
        local_exe = folder_path / "Conquestlands.exe"
        fallback_time = datetime.fromtimestamp(stat.st_mtime, tz=timezone.utc).strftime(
            "%Y-%m-%d %H:%M:%S UTC"
        )
        results.append(
            {
                "version": version,
                "label": label,
                "filename": path.name,
                "commit": str(meta.get("commit") or "unknown"),
                "commit_subject": str(meta.get("commit_subject") or ""),
                "built_at_utc": str(meta.get("built_at_utc") or fallback_time),
                "size_bytes": int(stat.st_size),
                "sha256": str(meta.get("sha256") or ""),
                "path": path,
                "local_dir": str(folder_path),
                "local_exe": str(local_exe),
                "local_ready": _has_required_files(folder_path),
            }
        )
    return results


def ensure_local_build(
    share_dir: str | Path,
    version_spec: str,
    local_dir: str | Path | None = None,
) -> Path:
    """Resolve ``version_spec`` to a ready-to-run local ``Conquestlands.exe``.

    Accepts ``latest``, ``v003``, ``003``, ``3``, or ``conquestlandsv003``.
    Extracts from the matching zip archive if the local folder is missing or incomplete.
    """
    builds = list_builds(share_dir, local_dir=local_dir)
    if not builds:
        raise FileNotFoundError("No packaged builds found in conquestlands_builds/.")

    spec = version_spec.strip()
    if not spec:
        raise ValueError("Version specifier must not be empty.")

    target: dict[str, Any] | None = None
    if spec.lower() == "latest":
        target = builds[0]
    else:
        match = VERSION_SPEC_RE.fullmatch(spec)
        if not match:
            raise ValueError(
                f"Invalid version specifier '{version_spec}'. "
                "Use 'latest', 'v003', '003', '3', or 'conquestlandsv003'."
            )
        wanted_ver = int(match.group(1))
        for b in builds:
            if int(b["version"]) == wanted_ver:
                target = b
                break

    if target is None:
        available = ", ".join(b["label"] for b in builds)
        raise FileNotFoundError(
            f"Build '{version_spec}' not found. Available versions: {available}"
        )

    local_root = Path(local_dir) if local_dir is not None else _default_local_dir(share_dir)
    folder_path = local_root / f"conquestlands{target['label']}"
    if not _has_required_files(folder_path):
        _safe_extract_zip(Path(target["path"]), folder_path)
    return folder_path / "Conquestlands.exe"


def _format_mb(num_bytes: int) -> str:
    return f"{num_bytes / (1024 * 1024):.2f} MB"


def _page_shell(title: str, body_html: str) -> bytes:
    doc = f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{html.escape(title)}</title>
<style>
  body {{
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    background: #14181e; color: #e8edf2; margin: 0; padding: 2rem;
    line-height: 1.5;
  }}
  .wrap {{ max-width: 960px; margin: 0 auto; }}
  h1 {{ margin: 0 0 0.4rem; color: #f3c46b; }}
  .sub {{ color: #9eb0c2; margin: 0 0 1.4rem; }}
  a {{ color: #7ac7ff; text-decoration: none; }}
  a:hover {{ text-decoration: underline; }}
  .card {{
    background: #1d242d; border: 1px solid #303a48; border-radius: 10px;
    padding: 1.1rem 1.3rem; margin-bottom: 1.2rem;
  }}
  table {{ width: 100%; border-collapse: collapse; }}
  th, td {{ text-align: left; padding: 0.65rem 0.5rem; border-bottom: 1px solid #2b3440; }}
  th {{ color: #9eb0c2; font-size: 0.85rem; text-transform: uppercase; letter-spacing: 0.04em; }}
  tr:last-child td {{ border-bottom: none; }}
  .badge {{
    display: inline-block; background: #2d7a46; color: #eefbf1;
    font-size: 0.72rem; font-weight: 700; padding: 0.15rem 0.45rem;
    border-radius: 4px; margin-left: 0.45rem; vertical-align: middle;
  }}
  code {{
    background: #101419; border: 1px solid #2b3440; border-radius: 4px;
    padding: 0.08rem 0.35rem; font-size: 0.92em;
  }}
  .muted {{ color: #9eb0c2; font-size: 0.9rem; }}
</style>
</head>
<body><div class="wrap">{body_html}</div></body>
</html>
"""
    return doc.encode("utf-8")


def _render_root_page(builds: list[dict[str, Any]]) -> bytes:
    latest_text = (
        f"Latest: <code>{html.escape(builds[0]['filename'])}</code> ({html.escape(builds[0]['label'])})"
        if builds
        else "No packaged builds yet"
    )
    count_label = f"{len(builds)} build" + ("" if len(builds) == 1 else "s")
    body = f"""
<h1>Conquestlands LAN Build Server</h1>
<p class="sub">Trusted home network / Tailscale only &mdash; download, unzip, and run <code>Conquestlands.exe</code>.</p>
<div class="card">
  <table>
    <thead><tr><th>Folder</th><th>Available</th><th>Status</th></tr></thead>
    <tbody>
      <tr>
        <td><a href="/{BUILDS_SUBDIR}/"><strong>{BUILDS_SUBDIR}/</strong></a></td>
        <td>{html.escape(count_label)}</td>
        <td>{latest_text}</td>
      </tr>
    </tbody>
  </table>
</div>
"""
    return _page_shell("Conquestlands Builds", body)


def _render_builds_page(builds: list[dict[str, Any]]) -> bytes:
    if builds:
        rows = []
        for idx, b in enumerate(builds):
            badge = '<span class="badge">LATEST</span>' if idx == 0 else ""
            fname = html.escape(b["filename"])
            label = html.escape(b["label"])
            size_txt = html.escape(_format_mb(b["size_bytes"]))
            built_txt = html.escape(b["built_at_utc"])
            commit_txt = html.escape(b["commit"])
            subj = html.escape(b["commit_subject"])
            commit_col = f"<code>{commit_txt}</code>" + (f" &mdash; {subj}" if subj else "")
            rows.append(
                f"<tr>"
                f"<td><strong>{label}</strong>{badge}</td>"
                f"<td><a href=\"/{BUILDS_SUBDIR}/{fname}\">{fname}</a></td>"
                f"<td>{size_txt}</td>"
                f"<td class=\"muted\">{built_txt}</td>"
                f"<td class=\"muted\">{commit_col}</td>"
                f"</tr>"
            )
        table_html = (
            "<table><thead><tr>"
            "<th>Build</th><th>Download</th><th>Size</th><th>Built (UTC)</th><th>Commit</th>"
            "</tr></thead><tbody>"
            + "".join(rows)
            + "</tbody></table>"
        )
    else:
        table_html = (
            "<p class=\"muted\">No builds packaged yet. Run "
            "<code>powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1</code> "
            "or <code>python tools/serve_builds.py --package</code> on the host PC.</p>"
        )

    body = f"""
<h1>{BUILDS_SUBDIR}/</h1>
<p class="sub"><a href="/">&larr; Back to root</a> &middot; Most recent builds listed first</p>
<div class="card">{table_html}</div>
<div class="card">
  <strong>Second PC Instructions</strong>
  <ol>
    <li>Click the top <code>.zip</code> file above (marked <strong>LATEST</strong>) to download it.</li>
    <li>Right-click the downloaded zip and choose <strong>Extract All...</strong> (keeps <code>Conquestlands.exe</code> and <code>libterrain.windows.release.x86_64.dll</code> together).</li>
    <li>Open the extracted folder and run <code>Conquestlands.exe</code>. If Windows SmartScreen appears, click <em>More info &rarr; Run anyway</em>.</li>
  </ol>
  <p class="muted"><strong>Testing an earlier version together:</strong> Both players must run the same build number (for example, <code>v003</code>). The second PC downloads <code>conquestlandsv003.zip</code> above while the host PC runs <code>python tools/serve_builds.py --launch v003</code> (or opens <code>build/local_builds/conquestlandsv003/Conquestlands.exe</code>).</p>
</div>
"""
    return _page_shell(f"{BUILDS_SUBDIR} - Conquestlands", body)


class _BuildDistributorServer(ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True

    def __init__(
        self,
        server_address: tuple[str, int],
        share_dir: Path,
    ) -> None:
        self.share_dir = share_dir
        self.builds_dir = (share_dir / BUILDS_SUBDIR).resolve()
        super().__init__(server_address, _BuildRequestHandler)


class _BuildRequestHandler(BaseHTTPRequestHandler):
    server: _BuildDistributorServer

    def do_GET(self) -> None:
        self._handle(head_only=False)

    def do_HEAD(self) -> None:
        self._handle(head_only=True)

    def _reject_method(self) -> None:
        body = b"405 Method Not Allowed\n"
        self.send_response(HTTPStatus.METHOD_NOT_ALLOWED)
        self.send_header("Allow", "GET, HEAD")
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)

    do_POST = _reject_method
    do_PUT = _reject_method
    do_DELETE = _reject_method
    do_PATCH = _reject_method

    def _send_bytes(
        self,
        status: HTTPStatus,
        body: bytes,
        content_type: str,
        head_only: bool,
        extra_headers: dict[str, str] | None = None,
    ) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Cache-Control", "no-store")
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.end_headers()
        if not head_only:
            self.wfile.write(body)

    def _send_404(self, head_only: bool) -> None:
        self._send_bytes(
            HTTPStatus.NOT_FOUND,
            b"404 Not Found\n",
            "text/plain; charset=utf-8",
            head_only,
        )

    def _handle(self, head_only: bool) -> None:
        raw_path = urlsplit(self.path).path
        decoded_path = unquote(raw_path)

        if (
            "\x00" in raw_path
            or "\x00" in decoded_path
            or "\\" in raw_path
            or "\\" in decoded_path
            or ".." in raw_path.split("/")
            or ".." in decoded_path.split("/")
        ):
            self._send_404(head_only)
            return

        if decoded_path in ("/", "/index.html"):
            builds = list_builds(self.server.share_dir)
            self._send_bytes(
                HTTPStatus.OK,
                _render_root_page(builds),
                "text/html; charset=utf-8",
                head_only,
            )
            return

        if decoded_path == f"/{BUILDS_SUBDIR}":
            self._send_bytes(
                HTTPStatus.MOVED_PERMANENTLY,
                b"",
                "text/plain; charset=utf-8",
                head_only,
                extra_headers={"Location": f"/{BUILDS_SUBDIR}/"},
            )
            return

        if decoded_path in (f"/{BUILDS_SUBDIR}/", f"/{BUILDS_SUBDIR}/index.html"):
            builds = list_builds(self.server.share_dir)
            self._send_bytes(
                HTTPStatus.OK,
                _render_builds_page(builds),
                "text/html; charset=utf-8",
                head_only,
            )
            return

        prefix = f"/{BUILDS_SUBDIR}/"
        if decoded_path.startswith(prefix):
            name = decoded_path[len(prefix) :]
            if "/" in name or not BUILD_NAME_RE.fullmatch(name):
                self._send_404(head_only)
                return
            candidate = (self.server.builds_dir / name).resolve()
            if candidate.parent != self.server.builds_dir or not candidate.is_file():
                self._send_404(head_only)
                return
            try:
                stream = candidate.open("rb")
            except FileNotFoundError:
                self._send_404(head_only)
                return
            with stream:
                self.send_response(HTTPStatus.OK)
                self.send_header("Content-Type", "application/zip")
                self.send_header("Content-Length", str(os.fstat(stream.fileno()).st_size))
                self.send_header("Content-Disposition", f'attachment; filename="{name}"')
                self.send_header("X-Content-Type-Options", "nosniff")
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                if not head_only:
                    try:
                        shutil.copyfileobj(stream, self.wfile, length=STREAM_CHUNK_BYTES)
                    except (BrokenPipeError, ConnectionResetError):
                        return
            return

        self._send_404(head_only)

    def log_message(self, format: str, *args: Any) -> None:
        sys.stderr.write(f"[serve_builds] {self.address_string()} - {format % args}\n")


def make_server(
    share_dir: str | Path,
    bind: str = DEFAULT_BIND,
    port: int = DEFAULT_PORT,
) -> ThreadingHTTPServer:
    share_path = Path(share_dir)
    (share_path / BUILDS_SUBDIR).mkdir(parents=True, exist_ok=True)
    return _BuildDistributorServer((bind, port), share_path)


def detect_lan_ipv4s() -> list[str]:
    ips: list[str] = []
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.connect(("8.8.8.8", 80))
            primary = sock.getsockname()[0]
            if primary and not primary.startswith("127."):
                ips.append(primary)
    except OSError:
        pass
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            addr = info[4][0]
            if addr and not addr.startswith("127.") and addr not in ips:
                ips.append(addr)
    except OSError:
        pass
    return ips


def _print_builds_table(builds: list[dict[str, Any]], local_dir: Path) -> None:
    if not builds:
        print("No archived builds found yet.")
        print("Create one with: powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1")
        return
    print(f"Available builds (newest first) | Local folder: {local_dir}")
    print("-" * 92)
    print(f"{'VER':<6} {'ZIP':<22} {'SIZE':>9}  {'COMMIT':<8} {'LOCAL':<7} {'BUILT (UTC)'}")
    print("-" * 92)
    for b in builds:
        ready = "ready" if b["local_ready"] else "zip"
        print(
            f"{b['label']:<6} {b['filename']:<22} {_format_mb(b['size_bytes']):>9}  "
            f"{b['commit']:<8} {ready:<7} {b['built_at_utc']}"
        )
        if b["commit_subject"]:
            print(f"       note: {b['commit_subject']}")
    print("-" * 92)
    print("Launch any version locally: python tools/serve_builds.py --launch v001")


def _build_parser() -> argparse.ArgumentParser:
    root = _default_repo_root()
    parser = argparse.ArgumentParser(
        description="Package rolling Conquestlands Windows builds, keep local copies, and serve over LAN."
    )
    parser.add_argument(
        "--package",
        action="store_true",
        help="Package build/windows into zip + local_builds/conquestlandsvNNN/.",
    )
    parser.add_argument(
        "--list",
        action="store_true",
        help="List available archived builds (newest first) and local exe status.",
    )
    parser.add_argument(
        "--launch",
        type=str,
        default=None,
        metavar="VERSION",
        help="Launch a specific archived version locally (e.g. 'latest', 'v003', '3').",
    )
    parser.add_argument(
        "--serve",
        action="store_true",
        help="Start the LAN HTTP server (default when no action flag is provided).",
    )
    parser.add_argument(
        "--windows-dir",
        type=Path,
        default=root / "build" / "windows",
        help="Directory containing Conquestlands.exe and libterrain DLL.",
    )
    parser.add_argument(
        "--share-dir",
        type=Path,
        default=root / "build" / "share",
        help="Directory containing the conquestlands_builds folder.",
    )
    parser.add_argument(
        "--local-dir",
        type=Path,
        default=None,
        help="Override local archive folder (build/local_builds, or local_builds under a custom share).",
    )
    parser.add_argument(
        "--max-builds",
        type=int,
        default=DEFAULT_MAX_BUILDS,
        help="Maximum number of recent builds to keep (default: 5).",
    )
    parser.add_argument(
        "--port",
        type=int,
        default=DEFAULT_PORT,
        help="HTTP port to listen on (default: 8000).",
    )
    parser.add_argument(
        "--bind",
        type=str,
        default=DEFAULT_BIND,
        help="Address to bind to (default: 0.0.0.0).",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = _build_parser().parse_args(argv)
    if args.local_dir is None:
        args.local_dir = _default_local_dir(args.share_dir)
    do_package = bool(args.package)
    do_list = bool(args.list)
    do_launch = args.launch is not None
    do_serve = bool(args.serve) or not (do_package or do_list or do_launch)
    repo_root = _default_repo_root()

    if do_package:
        summary = package_build(
            windows_dir=args.windows_dir,
            share_dir=args.share_dir,
            max_builds=args.max_builds,
            repo_root=repo_root,
            local_dir=args.local_dir,
        )
        print(
            f"[package] Created {summary['filename']} ({_format_mb(summary['size_bytes'])}, "
            f"commit={summary['commit']}, sha256={summary['sha256'][:12]}...)"
        )
        print(f"[package] Zip path:   {summary['path']}")
        print(f"[package] Local copy: {summary['local_exe']}")
        pruned_parts = []
        if summary["pruned"]:
            pruned_parts.append(f"zips={', '.join(summary['pruned'])}")
        if summary["pruned_local"]:
            pruned_parts.append(f"local={', '.join(summary['pruned_local'])}")
        pruned_msg = f" | Pruned: {'; '.join(pruned_parts)}" if pruned_parts else ""
        print(f"[package] Keeping {summary['remaining_count']} build(s){pruned_msg}")

    if do_list:
        builds = list_builds(args.share_dir, local_dir=args.local_dir)
        _print_builds_table(builds, args.local_dir)

    if do_launch:
        exe_path = ensure_local_build(args.share_dir, args.launch, local_dir=args.local_dir)
        print(f"[launch] Starting {exe_path} ...")
        subprocess.Popen([str(exe_path)], cwd=str(exe_path.parent))

    if do_serve:
        server = make_server(args.share_dir, bind=args.bind, port=args.port)
        actual_port = server.server_address[1]
        builds = list_builds(args.share_dir, local_dir=args.local_dir)
        lan_ips = detect_lan_ipv4s()
        print("=" * 72)
        print("Conquestlands LAN Build Server (trusted home network / Tailscale only)")
        print("=" * 72)
        print(f"Serving {len(builds)} build(s) from: {args.share_dir / BUILDS_SUBDIR}")
        print(f"Host PC local builds: {args.local_dir}")
        print("")
        print("On the SECOND PC (same Wi-Fi/router or Tailscale):")
        if lan_ips:
            for ip in lan_ips:
                print(f"  1. Open in a browser:  http://{ip}:{actual_port}/")
                print(f"     (Direct folder:     http://{ip}:{actual_port}/{BUILDS_SUBDIR}/)")
        else:
            print(f"  1. Find this PC's IPv4 with 'ipconfig', then open http://<IP>:{actual_port}/")
        print("  2. Click 'conquestlands_builds/' and download the .zip you want (top = LATEST).")
        print("  3. Right-click the .zip -> Extract All... -> run Conquestlands.exe.")
        print("")
        print(f"Host PC test URL: http://127.0.0.1:{actual_port}/")
        print("Press Ctrl+C to stop the server when finished.")
        print("=" * 72)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            print("\n[serve_builds] Stopped.")
        finally:
            server.server_close()

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
