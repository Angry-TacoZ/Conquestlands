#!/usr/bin/env python3
"""Unit and HTTP integration tests for tools/serve_builds.py."""

from __future__ import annotations

import hashlib
import json
import shutil
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import serve_builds  # noqa: E402


class _NoRedirectHandler(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


class BuildDistributorTests(unittest.TestCase):
    def _create_fake_windows_dir(self, path: Path, tag: str) -> tuple[bytes, bytes]:
        path.mkdir(parents=True, exist_ok=True)
        exe_bytes = f"FAKE-EXE-{tag}".encode("utf-8")
        dll_bytes = f"FAKE-TERRAIN-DLL-{tag}".encode("utf-8")
        (path / "Conquestlands.exe").write_bytes(exe_bytes)
        (path / "libterrain.windows.release.x86_64.dll").write_bytes(dll_bytes)
        return exe_bytes, dll_bytes

    def test_missing_required_files_raises(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            win_dir = Path(tmp) / "windows"
            share_dir = Path(tmp) / "share"
            local_dir = Path(tmp) / "local_builds"
            win_dir.mkdir()
            (win_dir / "Conquestlands.exe").write_bytes(b"only-exe")
            with self.assertRaises(FileNotFoundError) as ctx:
                serve_builds.package_build(win_dir, share_dir, local_dir=local_dir)
            self.assertIn("libterrain.windows.release.x86_64.dll", str(ctx.exception))

            (win_dir / "Conquestlands.exe").unlink()
            (win_dir / "libterrain.windows.release.x86_64.dll").write_bytes(b"only-dll")
            with self.assertRaises(FileNotFoundError) as ctx2:
                serve_builds.package_build(win_dir, share_dir, local_dir=local_dir)
            self.assertIn("Conquestlands.exe", str(ctx2.exception))

    def test_rolling_five_builds_local_archives_and_monotonic_versioning(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            win_dir = Path(tmp) / "windows"
            share_dir = Path(tmp) / "share"
            local_dir = Path(tmp) / "local_builds"
            builds_dir = share_dir / serve_builds.BUILDS_SUBDIR

            expected_contents: dict[int, tuple[bytes, bytes]] = {}
            for i in range(1, 7):
                expected_contents[i] = self._create_fake_windows_dir(win_dir, f"build-{i}")
                summary = serve_builds.package_build(
                    win_dir, share_dir, max_builds=5, local_dir=local_dir
                )
                self.assertEqual(summary["version"], i)
                self.assertEqual(summary["filename"], f"conquestlandsv{i:03d}.zip")
                self.assertTrue(Path(summary["local_exe"]).is_file())
                if i == 6:
                    self.assertEqual(summary["pruned"], ["conquestlandsv001.zip"])
                    self.assertEqual(summary["pruned_local"], ["conquestlandsv001"])
                    self.assertEqual(summary["remaining_count"], 5)

            zips = sorted(p.name for p in builds_dir.glob("*.zip"))
            self.assertEqual(
                zips,
                [
                    "conquestlandsv002.zip",
                    "conquestlandsv003.zip",
                    "conquestlandsv004.zip",
                    "conquestlandsv005.zip",
                    "conquestlandsv006.zip",
                ],
            )

            local_folders = sorted(p.name for p in local_dir.iterdir() if p.is_dir())
            self.assertEqual(
                local_folders,
                [
                    "conquestlandsv002",
                    "conquestlandsv003",
                    "conquestlandsv004",
                    "conquestlandsv005",
                    "conquestlandsv006",
                ],
            )

            index = json.loads((builds_dir / serve_builds.INDEX_FILENAME).read_text(encoding="utf-8"))
            self.assertEqual(index["next_version"], 7)
            self.assertNotIn("1", index["builds"])

            for ver in range(2, 7):
                zpath = builds_dir / f"conquestlandsv{ver:03d}.zip"
                expected_sha = hashlib.sha256(zpath.read_bytes()).hexdigest()
                self.assertEqual(index["builds"][str(ver)]["sha256"], expected_sha)
                with zipfile.ZipFile(zpath, "r") as zf:
                    self.assertEqual(
                        sorted(zf.namelist()),
                        ["Conquestlands.exe", "libterrain.windows.release.x86_64.dll"],
                    )
                    self.assertEqual(zf.read("Conquestlands.exe"), expected_contents[ver][0])
                    self.assertEqual(
                        zf.read("libterrain.windows.release.x86_64.dll"),
                        expected_contents[ver][1],
                    )
                lfolder = local_dir / f"conquestlandsv{ver:03d}"
                self.assertEqual((lfolder / "Conquestlands.exe").read_bytes(), expected_contents[ver][0])
                self.assertEqual(
                    (lfolder / "libterrain.windows.release.x86_64.dll").read_bytes(),
                    expected_contents[ver][1],
                )

            # Deleting .builds_index.json must still preserve monotonic numbering from zip names.
            (builds_dir / serve_builds.INDEX_FILENAME).unlink()
            self._create_fake_windows_dir(win_dir, "build-7")
            s7 = serve_builds.package_build(win_dir, share_dir, max_builds=5, local_dir=local_dir)
            self.assertEqual(s7["version"], 7)
            self.assertEqual(s7["filename"], "conquestlandsv007.zip")
            self.assertEqual(s7["pruned"], ["conquestlandsv002.zip"])
            self.assertEqual(s7["pruned_local"], ["conquestlandsv002"])
            self.assertEqual(s7["remaining_count"], 5)

    def test_ensure_local_build_resolution_and_reextract(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            win_dir = Path(tmp) / "windows"
            share_dir = Path(tmp) / "share"
            local_dir = Path(tmp) / "local_builds"
            contents: dict[int, tuple[bytes, bytes]] = {}
            for i in range(1, 5):
                contents[i] = self._create_fake_windows_dir(win_dir, f"v{i}")
                serve_builds.package_build(win_dir, share_dir, max_builds=5, local_dir=local_dir)

            # Various valid spec forms
            exe_latest = serve_builds.ensure_local_build(share_dir, "latest", local_dir=local_dir)
            self.assertEqual(exe_latest.parent.name, "conquestlandsv004")
            self.assertEqual(exe_latest.read_bytes(), contents[4][0])

            exe_v3 = serve_builds.ensure_local_build(share_dir, "v003", local_dir=local_dir)
            self.assertEqual(exe_v3.parent.name, "conquestlandsv003")

            exe_3 = serve_builds.ensure_local_build(share_dir, "3", local_dir=local_dir)
            self.assertEqual(exe_3, exe_v3)

            exe_full = serve_builds.ensure_local_build(
                share_dir, "conquestlandsv002", local_dir=local_dir
            )
            self.assertEqual(exe_full.parent.name, "conquestlandsv002")

            # Deleting local folder causes clean re-extraction from zip
            shutil.rmtree(exe_v3.parent)
            self.assertFalse(exe_v3.exists())
            reextracted = serve_builds.ensure_local_build(share_dir, "003", local_dir=local_dir)
            self.assertTrue(reextracted.is_file())
            self.assertEqual(reextracted.read_bytes(), contents[3][0])
            self.assertEqual(
                (reextracted.parent / "libterrain.windows.release.x86_64.dll").read_bytes(),
                contents[3][1],
            )

            # Invalid specs rejected
            with self.assertRaises(FileNotFoundError):
                serve_builds.ensure_local_build(share_dir, "v999", local_dir=local_dir)
            with self.assertRaises(ValueError):
                serve_builds.ensure_local_build(share_dir, "../bad", local_dir=local_dir)

    def test_http_server_routes_downloads_and_boundaries(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            win_dir = Path(tmp) / "windows"
            share_dir = Path(tmp) / "share"
            local_dir = Path(tmp) / "local_builds"
            for i in range(1, 7):
                self._create_fake_windows_dir(win_dir, f"http-{i}")
                serve_builds.package_build(win_dir, share_dir, max_builds=5, local_dir=local_dir)

            server = serve_builds.make_server(share_dir, bind="127.0.0.1", port=0)
            port = server.server_address[1]
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            base_url = f"http://127.0.0.1:{port}"

            try:
                # 1. Root page links to conquestlands_builds/
                with urllib.request.urlopen(f"{base_url}/", timeout=5) as resp:
                    self.assertEqual(resp.status, 200)
                    root_html = resp.read().decode("utf-8")
                    self.assertIn("conquestlands_builds/", root_html)
                    self.assertIn("conquestlandsv006.zip", root_html)

                # 2. Missing trailing slash redirects with 301
                no_redir = urllib.request.build_opener(_NoRedirectHandler())
                with self.assertRaises(urllib.error.HTTPError) as redir_ctx:
                    no_redir.open(f"{base_url}/conquestlands_builds", timeout=5)
                self.assertEqual(redir_ctx.exception.code, 301)
                self.assertEqual(
                    redir_ctx.exception.headers.get("Location"),
                    "/conquestlands_builds/",
                )

                # 3. Directory page sorts newest first, includes rollback note, hides pruned/dotfiles
                with urllib.request.urlopen(f"{base_url}/conquestlands_builds/", timeout=5) as resp:
                    self.assertEqual(resp.status, 200)
                    page = resp.read().decode("utf-8")
                    pos_6 = page.index("conquestlandsv006.zip")
                    pos_2 = page.index("conquestlandsv002.zip")
                    self.assertLess(pos_6, pos_2)
                    self.assertIn("--launch v003", page)
                    self.assertNotIn("conquestlandsv001.zip", page)
                    self.assertNotIn(".builds_index.json", page)

                # 4. GET and HEAD download exact bytes with correct headers
                disk_zip = share_dir / serve_builds.BUILDS_SUBDIR / "conquestlandsv006.zip"
                disk_bytes = disk_zip.read_bytes()
                with urllib.request.urlopen(
                    f"{base_url}/conquestlands_builds/conquestlandsv006.zip", timeout=5
                ) as resp:
                    self.assertEqual(resp.status, 200)
                    self.assertEqual(resp.headers.get("Content-Type"), "application/zip")
                    self.assertEqual(resp.read(), disk_bytes)

                head_req = urllib.request.Request(
                    f"{base_url}/conquestlands_builds/conquestlandsv006.zip",
                    method="HEAD",
                )
                with urllib.request.urlopen(head_req, timeout=5) as resp:
                    self.assertEqual(resp.status, 200)
                    self.assertEqual(resp.headers.get("Content-Length"), str(len(disk_bytes)))
                    self.assertEqual(resp.read(), b"")

                # 5. Security & method boundaries
                for bad_path in (
                    "/conquestlands_builds/.builds_index.json",
                    "/conquestlands_builds/../AGENTS.md",
                    "/conquestlands_builds/%2e%2e/AGENTS.md",
                    "/../../AGENTS.md",
                    "/conquestlands_builds/conquestlandsv001.zip",
                    "/conquestlands_builds/not_a_build.txt",
                ):
                    with self.assertRaises(urllib.error.HTTPError, msg=bad_path) as err_ctx:
                        urllib.request.urlopen(f"{base_url}{bad_path}", timeout=5)
                    self.assertEqual(err_ctx.exception.code, 404, msg=bad_path)

                post_req = urllib.request.Request(
                    f"{base_url}/conquestlands_builds/",
                    data=b"nope",
                    method="POST",
                )
                with self.assertRaises(urllib.error.HTTPError) as post_ctx:
                    urllib.request.urlopen(post_req, timeout=5)
                self.assertEqual(post_ctx.exception.code, 405)
            finally:
                server.shutdown()
                server.server_close()
                thread.join(timeout=5)


if __name__ == "__main__":
    unittest.main()
