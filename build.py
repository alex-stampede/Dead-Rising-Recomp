#!/usr/bin/env python3
"""Build the local arm64 launcher and its separately signed game host."""
import argparse
import base64
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile
from build_icon import build_icon

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "Sources"
ASSETS = ROOT / "Assets"
RUNTIME = ROOT.parent / "DR-Compat-Graficos-0.0.20/Dead Rising Visual QA.app/Contents/MacOS"


def swift(*args):
    cache = ROOT / "dist/.swift-module-cache"
    cache.mkdir(parents=True, exist_ok=True)
    run("xcrun", "swiftc", "-module-cache-path", cache, *args)


def run(*args):
    subprocess.run([str(arg) for arg in args], check=True)


def bundle(path, identifier, executable, args):
    contents = path / "Contents"
    mac = contents / "MacOS"
    resources = contents / "Resources"
    mac.mkdir(parents=True)
    resources.mkdir()
    info = {
        "CFBundleName": path.stem,
        "CFBundleDisplayName": "Dead Rising" if identifier.endswith(".game") else path.stem,
        "CFBundleIdentifier": identifier,
        "CFBundleExecutable": executable,
        "CFBundlePackageType": "APPL",
        "CFBundleIconFile": "DeadRising",
        "CFBundleShortVersionString": args.version,
        "CFBundleVersion": str(args.build),
        "LSMinimumSystemVersion": "27.2",
        "NSHighResolutionCapable": True,
        "NSDownloadsFolderUsageDescription": "Select the game files from your copy of Dead Rising.",
    }
    if args.local_game and identifier.endswith(".launcher"):
        info["DRLocalGamePath"] = str(args.local_game.resolve())
    if args.repository and identifier.endswith(".launcher"):
        info["DRUpdateRepository"] = args.repository
    (contents / "Info.plist").write_bytes(plistlib.dumps(info))
    return mac, resources


def icon(output, work):
    generator = work / "BuildIcon"
    rendered = work / "Icon.png"
    swift(SOURCE / "BuildIcon.swift", "-o", generator)
    run(generator, ASSETS / "Servbot.png", rendered)
    build_icon(rendered, output)


def build(args):
    output = ROOT / "dist"
    output.mkdir(exist_ok=True)
    target = output / "Dead Rising Recompiled.app"
    with tempfile.TemporaryDirectory(prefix=".launcher-", dir=output) as temporary:
        work = Path(temporary)
        app = work / target.name
        mac, resources = bundle(app, "local.deadrising.launcher", "Launcher", args)
        game = resources / "Game.app"
        game_mac, game_resources = bundle(game, "local.deadrising.game", "compat_probe_dispatch_017", args)
        for parent in (mac, game_mac):
            parent.chmod(0o755)
        shutil.copy2(args.runtime / "compat_probe_dispatch_017", game_mac)
        for library in args.runtime.glob("*.dylib"):
            shutil.copy2(library, game_mac)
        shutil.copytree(args.runtime / "vulkan", game_resources / "vulkan")
        for asset in ("Background.jpg", "Logo.png", "Controls.toml", "GameFiles.json"):
            shutil.copy2(ASSETS / asset, resources)
        icon(resources / "DeadRising.icns", work)
        shutil.copy2(resources / "DeadRising.icns", game_resources)
        if (ROOT / "ThirdPartyLicenses").is_dir():
            shutil.copytree(ROOT / "ThirdPartyLicenses", resources / "ThirdPartyLicenses")
        if args.public_key:
            shutil.copy2(args.public_key, resources / "update-public-key.txt")
        for name in ("LaunchPlan", "ISO", "GameInstallation", "Updater", "main"):
            if not (SOURCE / f"{name}.swift").is_file():
                raise FileNotFoundError(name)
        swift("-O", "-target", "arm64-apple-macos13.3",
            *(SOURCE / f"{name}.swift" for name in ("LaunchPlan", "ISO", "GameInstallation", "Updater", "main")),
            "-o", mac / "Launcher")
        swift("-O", "-target", "arm64-apple-macos13.3",
            SOURCE / "UpdateHelper.swift", "-o", resources / "ApplyUpdate")
        options = game_mac / "libDeadRisingOptions.dylib"
        run("xcrun", "clang", "-arch", "arm64", "-mmacosx-version-min=13.3",
            "-dynamiclib", "-fobjc-arc", SOURCE / "GameOptions.m", "-framework", "AppKit", "-framework", "QuartzCore", "-o", options)
        run("codesign", "--force", "--sign", "-", options)
        run("codesign", "--force", "--sign", "-", resources / "ApplyUpdate")
        run("codesign", "--force", "--sign", "-", game)
        run("codesign", "--force", "--sign", "-", app)
        run("codesign", "--verify", "--deep", "--strict", app)
        if target.exists():
            previous = work / "previous.app"
            target.rename(previous)
            try:
                app.rename(target)
            except OSError:
                previous.rename(target)
                raise
        else:
            app.rename(target)
    if args.zip:
        archive = output / "Dead-Rising-Recompiled-macOS-arm64.zip"
        with tempfile.TemporaryDirectory(prefix=".archive-", dir=output) as temporary:
            staging = Path(temporary) / archive.name
            run("ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", target, staging)
            os.replace(staging, archive)
    print(target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default="0.1.4")
    parser.add_argument("--build", type=int, default=5)
    parser.add_argument("--runtime", type=Path, default=RUNTIME, help="Directory containing the compiled game host and its libraries.")
    parser.add_argument("--repository")
    parser.add_argument("--public-key", type=Path)
    parser.add_argument("--local-game", type=Path, help="Local game directory for development only.")
    parser.add_argument("--zip", action="store_true")
    setup = parser.parse_args()
    if bool(setup.repository) != bool(setup.public_key):
        parser.error("Specify both the repository and the Dead Rising public key.")
    if setup.repository:
        if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", setup.repository):
            parser.error("Repository must use owner/name format.")
        if len(base64.b64decode(setup.public_key.read_bytes().strip(), validate=True)) != 32:
            parser.error("Public key must be a Base64-encoded Ed25519 key.")
    if setup.local_game and not (setup.local_game / "default.xex").is_file():
        parser.error("Local game folder must contain default.xex.")
    build(setup)
