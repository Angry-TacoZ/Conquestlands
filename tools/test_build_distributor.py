#!/usr/bin/env python3
"""Unit and HTTP integration tests for tools/serve_builds.py."""

from __future__ import annotations

import contextlib
import hashlib
import io
import json
import random
import shutil
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
import zipfile
from pathlib import Path
from unittest import mock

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

    def test_cli_shares_preserve_each_others_local_builds(self) -> None:
        with tempfile.TemporaryDirectory() as tmp, mock.patch.object(
            serve_builds, "_default_repo_root", return_value=Path(tmp)
        ), contextlib.redirect_stdout(io.StringIO()):
            root = Path(tmp) / "build"
            original = self._create_fake_windows_dir(root / "windows", "first")
            serve_builds.main(["--package"])
            first = root / "local_builds/conquestlandsv001/Conquestlands.exe"
            other = root / "other"
            second = self._create_fake_windows_dir(root / "windows", "other")
            serve_builds.main(["--package", "--share-dir", str(other)])
            self.assertEqual(first.read_bytes(), original[0])
            self.assertEqual(serve_builds.ensure_local_build(other, "latest").read_bytes(), second[0])
            with mock.patch.object(serve_builds.subprocess, "Popen") as launch:
                serve_builds.main(["--share-dir", str(other), "--launch", "latest"])
                self.assertEqual(Path(launch.call_args.args[0][0]).read_bytes(), second[0])

    def test_prune_only_matching_archives_with_explicit_local_root(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            win, local = Path(tmp) / "win", Path(tmp) / "local"
            self._create_fake_windows_dir(win, "one")
            first = serve_builds.package_build(win, Path(tmp) / "one", local_dir=local)
            for i in range(2):
                self._create_fake_windows_dir(win, str(i))
                serve_builds.package_build(win, Path(tmp) / "two", max_builds=1, local_dir=local)
            self.assertTrue(Path(first["local_exe"]).is_file())

    def test_only_required_artifacts_are_distributed(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            win = Path(tmp) / "win"
            self._create_fake_windows_dir(win, "allowed")
            for name in ["notes.txt", ".debug", "previous.exe"]:
                (win / name).write_text("fixture")
            info = serve_builds.package_build(win, Path(tmp) / "share")
            with zipfile.ZipFile(info["path"]) as archive:
                self.assertCountEqual(archive.namelist(), serve_builds.REQUIRED_FILES)
            self.assertCountEqual(
                [p.name for p in Path(info["local_dir"]).iterdir()], serve_builds.REQUIRED_FILES
            )

    def test_failed_package_preserves_previous_release(self) -> None:
        for failure in ("copy", "index", "publish"):
            with self.subTest(failure=failure), tempfile.TemporaryDirectory() as tmp:
                win, share = Path(tmp) / "win", Path(tmp) / "share"
                self._create_fake_windows_dir(win, "first")
                first = serve_builds.package_build(win, share)
                builds = share / serve_builds.BUILDS_SUBDIR
                index = builds / serve_builds.INDEX_FILENAME
                previous = index.read_bytes()
                replace = serve_builds.os.replace

                def fail_publish(src, dst):
                    if Path(dst).suffix == ".zip":
                        raise PermissionError("publish")
                    return replace(src, dst)

                patches = {
                    "copy": mock.patch.object(shutil, "copy2", side_effect=OSError("copy")),
                    "index": mock.patch.object(serve_builds, "_save_index", side_effect=OSError("index")),
                    "publish": mock.patch.object(serve_builds.os, "replace", side_effect=fail_publish),
                }
                with patches[failure], self.assertRaises(OSError):
                    serve_builds.package_build(win, share, max_builds=1)
                self.assertEqual(index.read_bytes(), previous)
                self.assertEqual(serve_builds.ensure_local_build(share, "latest"), Path(first["local_exe"]))
                self.assertCountEqual([p.name for p in builds.iterdir()], [first["filename"], index.name])
                self.assertEqual(serve_builds.package_build(win, share)["version"], 2)

    def test_locked_download_retries_pruning_on_next_package(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            win, share = Path(tmp) / "win", Path(tmp) / "share"
            self._create_fake_windows_dir(win, "old")
            old = serve_builds.package_build(win, share, max_builds=1)
            unlink = Path.unlink

            def busy(path, *args, **kwargs):
                if path == Path(old["path"]):
                    raise PermissionError("download active")
                return unlink(path, *args, **kwargs)

            with mock.patch.object(Path, "unlink", busy), contextlib.redirect_stderr(io.StringIO()) as log:
                new = serve_builds.package_build(win, share, max_builds=1)
            self.assertIn(old["filename"], log.getvalue())
            self.assertEqual(new["remaining_count"], 2)
            self.assertEqual([b["sha256"] for b in serve_builds.list_builds(share)],
                             [new["sha256"], old["sha256"]])
            self.assertTrue(Path(old["local_exe"]).is_file())
            latest = serve_builds.package_build(win, share, max_builds=1)
            self.assertEqual(latest["remaining_count"], 1)
            self.assertFalse(Path(old["local_dir"]).exists())
            self.assertFalse(Path(old["path"]).exists())

    def test_locked_local_cleanup_retried_after_close(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            win, share = Path(tmp) / "win", Path(tmp) / "share"
            self._create_fake_windows_dir(win, "first")
            first = serve_builds.package_build(win, share)
            locked = Path(first["local_dir"])
            remove = shutil.rmtree

            def busy(path, *args, **kwargs):
                if Path(path) == locked:
                    raise PermissionError("game running")
                return remove(path, *args, **kwargs)

            with mock.patch.object(shutil, "rmtree", busy), contextlib.redirect_stderr(io.StringIO()):
                serve_builds.package_build(win, share, max_builds=1)
            self.assertTrue(locked.is_dir())
            serve_builds.package_build(win, share, max_builds=1)
            self.assertFalse(locked.exists())

    def test_real_windows_file_lock_during_concurrent_download_and_packaging(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            win, share = Path(tmp) / "win", Path(tmp) / "share"
            local_dir = Path(tmp) / "local_builds"
            win.mkdir(parents=True, exist_ok=True)
            # Incompressible >1 MiB payload ensures HTTP streaming holds the file open mid-transfer.
            rng = random.Random(12345)
            v1_exe = rng.randbytes(1_500_000)
            v1_dll = b"FAKE-TERRAIN-DLL-v1"
            (win / "Conquestlands.exe").write_bytes(v1_exe)
            (win / "libterrain.windows.release.x86_64.dll").write_bytes(v1_dll)
            v1 = serve_builds.package_build(win, share, max_builds=5, local_dir=local_dir)
            v1_zip_bytes = Path(v1["path"]).read_bytes()

            for i in range(2, 6):
                self._create_fake_windows_dir(win, f"concurrent-{i}")
                serve_builds.package_build(win, share, max_builds=5, local_dir=local_dir)

            server = serve_builds.make_server(share, bind="127.0.0.1", port=0)
            port = server.server_address[1]
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            base_url = f"http://127.0.0.1:{port}"
            try:
                # Hold a real OS file handle open on v001.zip via an in-flight HTTP download.
                with urllib.request.urlopen(
                    f"{base_url}/conquestlands_builds/{v1['filename']}", timeout=5
                ) as resp:
                    self.assertEqual(resp.status, 200)
                    first_chunk = resp.read(65536)
                    self.assertEqual(len(first_chunk), 65536)

                    # Package v006 while v001.zip is actively being streamed.
                    self._create_fake_windows_dir(win, "concurrent-6")
                    with contextlib.redirect_stderr(io.StringIO()):
                        v6 = serve_builds.package_build(
                            win, share, max_builds=5, local_dir=local_dir
                        )
                    self.assertEqual(v6["version"], 6)
                    self.assertTrue(Path(v6["local_exe"]).is_file())
                    listed = serve_builds.list_builds(share, local_dir=local_dir)
                    self.assertEqual(listed[0]["version"], 6)
                    self.assertEqual(listed[0]["sha256"], v6["sha256"])

                    if sys.platform == "win32":
                        self.assertEqual(v6["remaining_count"], 6)
                        self.assertTrue(Path(v1["path"]).is_file())
                        self.assertTrue(Path(v1["local_exe"]).is_file())
                        v1_listed = next(b for b in listed if b["version"] == 1)
                        self.assertEqual(v1_listed["sha256"], v1["sha256"])
                        for b in listed:
                            self.assertEqual(
                                hashlib.sha256(Path(b["path"]).read_bytes()).hexdigest(),
                                b["sha256"],
                            )

                    remaining = resp.read()
                    self.assertEqual(first_chunk + remaining, v1_zip_bytes)

                # Once the download finishes and releases the OS lock, v007 prunes both v001 and v002.
                self._create_fake_windows_dir(win, "concurrent-7")
                v7 = serve_builds.package_build(win, share, max_builds=5, local_dir=local_dir)
                self.assertEqual(v7["version"], 7)
                self.assertEqual(v7["remaining_count"], 5)
                self.assertFalse(Path(v1["path"]).exists())
                self.assertFalse(Path(v1["local_dir"]).exists())
                self.assertFalse(
                    (share / serve_builds.BUILDS_SUBDIR / "conquestlandsv002.zip").exists()
                )
                self.assertFalse((local_dir / "conquestlandsv002").exists())
            finally:
                server.shutdown()
                server.server_close()
                thread.join(timeout=5)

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
                redir_ctx.exception.close()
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
                    err_ctx.exception.close()

                post_req = urllib.request.Request(
                    f"{base_url}/conquestlands_builds/",
                    data=b"nope",
                    method="POST",
                )
                with self.assertRaises(urllib.error.HTTPError) as post_ctx:
                    urllib.request.urlopen(post_req, timeout=5)
                self.assertEqual(post_ctx.exception.code, 405)
                post_ctx.exception.close()
            finally:
                server.shutdown()
                server.server_close()
                thread.join(timeout=5)


if __name__ == "__main__":
    unittest.main()
