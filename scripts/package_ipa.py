#!/usr/bin/env python3
"""Embed Python.xcframework + stdlib + yt-dlp + certifi into OffTube.app and zip OffTube.ipa."""
import hashlib
import os
import plistlib
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VENDOR = ROOT / "Vendor"
SUPPORT = VENDOR / "support"
XCFRAMEWORK = SUPPORT / "Python.xcframework"
DEVICE = XCFRAMEWORK / "ios-arm64"
DEPS = VENDOR / "deps"
YTDLP = Path(os.environ.get("YTDLP", VENDOR / "yt-dlp"))
PY_SRC = ROOT / "python"
OUT = ROOT / "Build"
BUNDLE_ID = "dev.mateo.offtube"


def find_built_app() -> Path:
    if len(sys.argv) > 1:
        app = Path(sys.argv[1]).resolve()
        if not app.is_dir():
            raise SystemExit(f"App bundle not found: {app}")
        return app
    candidates = list((OUT / "DerivedData").rglob("OffTube.app"))
    if not candidates:
        raise SystemExit("Pass the path to OffTube.app or build into Build/DerivedData.")
    return candidates[0]


def embed_runtime(app: Path) -> None:
    frameworks = app / "Frameworks"
    frameworks.mkdir(parents=True, exist_ok=True)

    py_fw = frameworks / "Python.framework"
    if py_fw.exists():
        shutil.rmtree(py_fw)
    shutil.copytree(
        DEVICE / "Python.framework",
        py_fw,
        ignore=shutil.ignore_patterns("Headers", "_CodeSignature"),
    )

    py_home = app / "python"
    if py_home.exists():
        shutil.rmtree(py_home)
    lib = py_home / "lib" / "python3.13"
    shutil.copytree(
        XCFRAMEWORK / "lib" / "python3.13",
        lib,
        ignore=shutil.ignore_patterns("test", "idlelib", "ensurepip", "turtledemo", "__pycache__"),
    )
    shutil.copytree(
        DEVICE / "lib-arm64" / "python3.13",
        lib,
        dirs_exist_ok=True,
        ignore=shutil.ignore_patterns("_test*", "xx*", "_ctypes_test*", "_xxtest*", "libpython*.dylib"),
    )

    # Convert CPython dynamic extension modules (.so) into signed iOS .framework bundles.
    dynload = lib / "lib-dynload"
    for so in sorted(dynload.glob("*.so")):
        mod = so.name.split(".")[0]
        dest = frameworks / f"{mod}.framework"
        if dest.exists():
            shutil.rmtree(dest)
        dest.mkdir(parents=True)
        binary = dest / mod
        so.rename(binary)
        binary.chmod(0o755)
        plist = {
            "CFBundleExecutable": mod,
            "CFBundleIdentifier": f"{BUNDLE_ID}.py{mod.replace('_', '-')}",
            "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleName": mod,
            "CFBundlePackageType": "FMWK",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
            "MinimumOSVersion": "13.0",
            "CFBundleSupportedPlatforms": ["iPhoneOS"],
        }
        (dest / "Info.plist").write_bytes(plistlib.dumps(plist))
        marker = so.with_suffix(".fwork")
        marker.write_text(str(binary.relative_to(app)) + "\n")
        (dest / f"{mod}.origin").write_text(str(marker.relative_to(app)) + "\n")

    app_py = app / "app"
    if app_py.exists():
        shutil.rmtree(app_py)
    app_py.mkdir(parents=True)
    for src in sorted(PY_SRC.glob("*.py")):
        shutil.copyfile(src, app_py / src.name)

    with zipfile.ZipFile(YTDLP) as archive:
        for name in archive.namelist():
            if name.startswith(("yt_dlp/", "yt_dlp_ejs/")) and ".." not in Path(name).parts:
                archive.extract(name, app_py)
    if not (app_py / "yt_dlp" / "YoutubeDL.py").exists():
        raise RuntimeError(f"yt_dlp/YoutubeDL.py missing from {YTDLP}")

    shutil.copytree(DEPS / "certifi", app_py / "certifi", ignore=shutil.ignore_patterns("__pycache__"))
    license_candidates = list(DEPS.glob("certifi-*.dist-info/**/LICENSE")) + list(DEPS.glob("certifi-*.dist-info/LICENSE"))
    if license_candidates:
        shutil.copyfile(license_candidates[0], app_py / "certifi" / "LICENSE")

    notice = ROOT / "NOTICE.md"
    if notice.is_file():
        shutil.copyfile(notice, app / "NOTICE.md")


def adhoc_sign(app: Path) -> None:
    if sys.platform != "darwin":
        raise RuntimeError("Run codesign on macOS (or install rcodesign on Linux).")
    frameworks = app / "Frameworks"
    if frameworks.is_dir():
        for fw in sorted(frameworks.glob("*.framework")):
            subprocess.run(["codesign", "--force", "--sign", "-", str(fw)], check=True)
    subprocess.run(["codesign", "--force", "--sign", "-", str(app)], check=True)


def package(app_src: Path) -> Path:
    OUT.mkdir(parents=True, exist_ok=True)
    stage = OUT / "ipa-stage"
    if stage.exists():
        shutil.rmtree(stage)
    payload_app = stage / "Payload" / "OffTube.app"
    payload_app.parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(app_src, payload_app, symlinks=True)

    embed_runtime(payload_app)
    adhoc_sign(payload_app)

    ipa_path = OUT / "OffTube.ipa"
    if ipa_path.exists():
        ipa_path.unlink()
    with zipfile.ZipFile(ipa_path, "w", compression=zipfile.ZIP_DEFLATED) as ipa:
        for file in sorted(payload_app.rglob("*")):
            if file.is_file():
                ipa.write(file, file.relative_to(stage))

    # Sanity checks
    with zipfile.ZipFile(ipa_path) as check:
        names = set(check.namelist())
        for required in (
            "Payload/OffTube.app/OffTube",
            "Payload/OffTube.app/Info.plist",
            "Payload/OffTube.app/Frameworks/Python.framework/Python",
            "Payload/OffTube.app/app/vault.py",
            "Payload/OffTube.app/app/media.py",
            "Payload/OffTube.app/app/yt_dlp/YoutubeDL.py",
            "Payload/OffTube.app/app/certifi/cacert.pem",
        ):
            if required not in names:
                raise RuntimeError(f"Missing required IPA entry: {required}")
    digest = hashlib.sha256(ipa_path.read_bytes()).hexdigest()
    print(f"Packaged {ipa_path} ({ipa_path.stat().st_size:,} bytes) sha256={digest}")
    return ipa_path


if __name__ == "__main__":
    package(find_built_app())
