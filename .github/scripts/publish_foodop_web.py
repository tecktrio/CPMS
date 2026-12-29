"""Publish only the Flutter web release to the verified Food Op FTPS directory."""
import ftplib
import hashlib
import io
import json
import os
from pathlib import Path
import ssl
import sys
import time
import urllib.parse
import urllib.request

HOST = "ftp.gb.stackcp.com"
DESTINATION = "/Cpms"
PUBLIC_URL = "https://cpms.bigburry.com/"
API_ORIGIN = b"https://api.cpms.bigburry.com"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def read_remote(ftp, name, *, optional=False):
    result = io.BytesIO()
    try:
        ftp.retrbinary("RETR " + name, result.write, blocksize=65536)
    except ftplib.error_perm as error:
        if optional and str(error).startswith("550"):
            return None
        raise
    return result.getvalue()


def ensure_directory(ftp, part):
    if str(part) == ".":
        return
    current = ""
    for component in part.parts:
        if component in ("", ".", ".."):
            raise ValueError("Unsafe relative directory")
        current = (current + "/" if current else "") + component
        try:
            ftp.mkd(current)
        except ftplib.error_perm as error:
            if not str(error).startswith("550"):
                raise
        ftp.cwd(current)
        ftp.cwd(DESTINATION)
    if ftp.pwd() != DESTINATION:
        raise RuntimeError("Unexpected hosting directory")


def stage(ftp, name, data, suffix):
    temporary = name + suffix
    ftp.storbinary("STOR " + temporary, io.BytesIO(data), blocksize=65536)
    if digest(read_remote(ftp, temporary)) != digest(data):
        raise RuntimeError("Staged checksum mismatch: " + name)
    return temporary


def activation_order(name):
    leaf = Path(name).name
    if leaf == "release.json":
        return (4, name)
    if leaf == "index.html":
        return (3, name)
    if leaf in ("main.dart.js", "flutter_bootstrap.js", "flutter_service_worker.js"):
        return (2, name)
    if leaf.startswith("AssetManifest") or leaf.startswith("FontManifest"):
        return (1, name)
    return (0, name)


def verify_public(root, commit):
    paths = ("release.json", "index.html", "main.dart.js", "flutter_bootstrap.js")
    for attempt in range(8):
        try:
            for name in paths:
                url = PUBLIC_URL + urllib.parse.quote(name) + "?release=" + commit
                request = urllib.request.Request(
                    url,
                    headers={"Cache-Control": "no-cache", "Accept-Encoding": "identity"},
                )
                with urllib.request.urlopen(request, timeout=40) as response:
                    actual = response.read()
                if digest(actual) != digest((root / name).read_bytes()):
                    raise RuntimeError("Public checksum mismatch: " + name)
            print("All public web release files verified:", commit, flush=True)
            return
        except (OSError, RuntimeError) as error:
            if attempt == 7:
                raise RuntimeError("Upload completed but public verification failed") from error
            time.sleep(10)


def main():
    root = Path(sys.argv[1]).resolve()
    username = os.environ.get("FTPS_USERNAME")
    password = os.environ.get("FTPS_PASSWORD")
    if not username or not password:
        raise RuntimeError("Set CPMS_FTPS_USERNAME and CPMS_FTPS_PASSWORD in Production environment secrets.")
    for name in ("index.html", "main.dart.js", "flutter_bootstrap.js", "release.json", "env.js"):
        if not (root / name).is_file():
            raise RuntimeError("Missing web build file: " + name)
    commit = json.loads((root / "release.json").read_text())["commit"]
    if commit != os.environ.get("GITHUB_SHA"):
        raise RuntimeError("Artifact does not match the workflow commit.")
    if API_ORIGIN not in (root / "env.js").read_bytes():
        raise RuntimeError("Unexpected build API configuration.")
    files = {}
    for path in root.rglob("*"):
        if path.is_symlink():
            raise RuntimeError("Unexpected symlink in web artifact.")
        if path.is_file():
            name = path.relative_to(root).as_posix()
            if name == "env.js":
                continue  # Preserve hosting runtime configuration.
            files[name] = path.read_bytes()
    suffix = ".foodop-upload-" + commit[:12] + "-" + os.environ.get("GITHUB_RUN_ATTEMPT", "1")
    changed = {}
    staged = {}
    activated = []
    with ftplib.FTP_TLS(context=ssl.create_default_context(), timeout=30) as ftp:
        ftp.connect(HOST, 21)
        ftp.auth()
        ftp.login(username, password)
        ftp.prot_p()
        ftp.cwd(DESTINATION)
        if ftp.pwd() != DESTINATION:
            raise RuntimeError("Wrong FTPS destination.")
        remote_env = read_remote(ftp, "env.js")
        if API_ORIGIN not in remote_env or b"mode: 'remote'" not in remote_env:
            raise RuntimeError("Existing production API configuration is unexpected; stopping.")
        if b"Food Op" not in read_remote(ftp, "index.html"):
            raise RuntimeError("Existing destination is not Food Op; stopping.")
        print("Verified target and preserved API configuration.", flush=True)

        try:
            for name, data in files.items():
                ensure_directory(ftp, Path(name).parent)
                previous = read_remote(ftp, name, optional=True)
                if previous is not None and digest(previous) == digest(data):
                    continue
                changed[name] = previous
                staged[name] = name + suffix
                stage(ftp, name, data, suffix)
                print("Staged and verified:", name, flush=True)
            for name in sorted(staged, key=activation_order):
                ftp.rename(staged[name], name)
                activated.append(name)
                print("Activated:", name, flush=True)
        except Exception:
            # Keep the old release available if activation fails partway through.
            for name in reversed(activated):
                previous = changed[name]
                try:
                    if previous is None:
                        ftp.delete(name)
                    else:
                        backup = stage(ftp, name, previous, suffix + "-rollback")
                        ftp.rename(backup, name)
                except Exception:
                    print("Rollback needs attention:", name, flush=True)
            for temporary in staged.values():
                try:
                    ftp.delete(temporary)
                except ftplib.all_errors:
                    pass
            raise
        print("Activated changed files:", len(activated), flush=True)
    verify_public(root, commit)


if __name__ == "__main__":
    main()
