#!/usr/bin/env python3
"""Pin one version in the ephemeral private TestFlight XcodeGen manifest."""
from __future__ import annotations

import argparse
from datetime import datetime
import json
from pathlib import Path
import re
import subprocess


def validate_version(version: str) -> None:
    if not re.fullmatch(r"\d{8}\.\d{2}\.\d{2}", version):
        raise ValueError("Expected UTC build number YYYYMMDD.HH.MM")
    datetime.strptime(version, "%Y%m%d.%H.%M")


def pin_manifest(text: str, resolved: dict, version: str) -> str:
    validate_version(version)
    # Only the generated root manifest is writable. Fail closed if its shape changed.
    if re.search(r"^    preBuildScripts(?::REPLACE)?:", text, re.MULTILINE):
        raise ValueError("Unexpected root preBuildScripts: review generated manifest")
    if re.search(r"^        CFBundleVersion:", text, re.MULTILINE):
        raise ValueError("Unexpected root CFBundleVersion: review generated manifest")
    scripts = resolved["targets"]["App"].get("preBuildScripts", []) or []
    kept = []
    for entry in scripts:
        if entry.get("name") != "Versioning":
            kept.append(entry)
        elif entry.get("script", "").strip() not in ('${PROJECT_DIR}/scripts/version', '"${PROJECT_DIR}/scripts/version"'):
            raise ValueError("Unexpected Versioning script: review before replacing")
    # The legacy App-only versioning script updates all plists too late for the widget.
    # Remove just that script while preserving any other included build phases.
    app_header = "  App:\n"
    if text.count(app_header) != 1:
        raise ValueError("Expected one root App target")
    text = text.replace(app_header, app_header + "    preBuildScripts:REPLACE: " +
                        json.dumps(kept, ensure_ascii=False) + "\n")
    text, count = re.subn(
        r"^(        CFBundleDisplayName: [^\n]+)$",
        lambda m: m.group(1) + "\n        CFBundleVersion: " + json.dumps(version),
        text, flags=re.MULTILINE
    )
    if count != 2:
        raise ValueError("Expected App and Widget display names")
    return text


def verify_pair(main: dict, widget: dict, version: str) -> None:
    validate_version(version)
    for label, info in (("App", main), ("OBAWidget", widget)):
        if info.get("CFBundleVersion") != version:
            raise ValueError(f"{label} build version does not equal the pinned version")
    marketing = main.get("CFBundleShortVersionString")
    if not marketing or widget.get("CFBundleShortVersionString") != marketing:
        raise ValueError("App and Widget marketing versions do not match")


def verify_resolved(before: dict, after: dict, version: str) -> None:
    targets = after["targets"]
    for name in ("App", "OBAWidget"):
        if targets[name]["info"]["properties"].get("CFBundleVersion") != version:
            raise ValueError(f"{name} XcodeGen build version was not pinned")
    old = before["targets"]["App"].get("preBuildScripts", []) or []
    expected = [s for s in old if s.get("name") != "Versioning"]
    if (targets["App"].get("preBuildScripts", []) or []) != expected:
        raise ValueError("App preBuildScripts did not retain the intended phases")


def dump_spec(manifest: Path) -> dict:
    return json.loads(subprocess.check_output(
        ["xcodegen", "dump", "--spec", manifest.name, "--type", "json"],
        cwd=manifest.parent, text=True, timeout=60
    ))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, default=Path("project.yml"))
    parser.add_argument("--version", required=True)
    args = parser.parse_args()
    manifest = args.manifest.resolve()
    original = manifest.read_text(encoding="utf-8")
    before = dump_spec(manifest)
    updated = pin_manifest(original, before, args.version)
    manifest.write_text(updated, encoding="utf-8")
    try:
        verify_resolved(before, dump_spec(manifest), args.version)
    except Exception:
        manifest.write_text(original, encoding="utf-8")
        raise
    print("Private generated App + Widget pinned build version:", args.version)


if __name__ == "__main__":
    main()
