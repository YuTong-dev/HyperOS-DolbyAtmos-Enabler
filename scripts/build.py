#!/usr/bin/env python3
"""
HyperOS-DolbyAtmos-Enabler — Module ZIP Builder

Packages the pure open-source Magisk / KernelSU / APatch flashable ZIP
with enforced LF line endings and Unix executable permissions.

Zero external dependencies (Python 3.8+ standard library only).
"""

from __future__ import annotations

import argparse
import hashlib
import pathlib
import sys
import zipfile
from typing import Iterable, Tuple

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
MODULE_DIR = REPO_ROOT / "module"
DEFAULT_DIST = REPO_ROOT / "dist"

TEXT_EXTENSIONS = {".sh", ".awk", ".prop", ".txt", ".md", ".json"}
EXEC_NAMES = {"update-binary", "action.sh", "uninstall.sh"}


def read_module_version() -> str:
    prop_path = MODULE_DIR / "module.prop"
    for line in prop_path.read_text(encoding="utf-8").splitlines():
        if line.startswith("version="):
            return line.split("=", 1)[1].strip()
    return "v0.0.0"


def write_zip_bytes(
    zf: zipfile.ZipFile,
    arcname: str,
    data: bytes,
    executable: bool = False,
    compress: bool = True,
) -> None:
    zi = zipfile.ZipInfo(arcname)
    zi.compress_type = zipfile.ZIP_DEFLATED if compress else zipfile.ZIP_STORED
    mode = 0o100755 if executable else 0o100644
    zi.external_attr = (mode & 0xFFFF) << 16
    zf.writestr(zi, data)


def iter_module_files() -> Iterable[Tuple[pathlib.Path, str]]:
    for path in sorted(MODULE_DIR.rglob("*")):
        if path.is_dir():
            continue
        rel = path.relative_to(MODULE_DIR).as_posix()
        yield path, rel


def sha256_file(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def build_zip(output_path: pathlib.Path) -> pathlib.Path:
    output_path.parent.mkdir(parents=True, exist_ok=True)
    file_count = 0

    with zipfile.ZipFile(output_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as out:
        for src_path, arcname in iter_module_files():
            raw = src_path.read_bytes()
            is_text = src_path.suffix in TEXT_EXTENSIONS or src_path.name in (
                "update-binary",
                "updater-script",
            )
            if is_text:
                raw = raw.replace(b"\r\n", b"\n")
            is_exec = src_path.name in EXEC_NAMES
            write_zip_bytes(out, arcname, raw, executable=is_exec, compress=True)
            file_count += 1

    size_kb = output_path.stat().st_size / 1024
    digest = sha256_file(output_path)
    print(f"[+] Built {output_path} ({file_count} files, {size_kb:.2f} KB)")
    print(f"    SHA256: {digest}")
    return output_path


def main(argv: list[str] | None = None) -> int:
    version = read_module_version()
    default_out = DEFAULT_DIST / f"HyperOS-DolbyAtmos-Enabler-{version}.zip"

    parser = argparse.ArgumentParser(
        description="Build HyperOS-DolbyAtmos-Enabler flashable Magisk/KernelSU/APatch ZIP."
    )
    parser.add_argument(
        "-o",
        "--output",
        type=pathlib.Path,
        default=default_out,
        help=f"Output ZIP path (default: {default_out})",
    )
    args = parser.parse_args(argv)
    build_zip(args.output)
    return 0


if __name__ == "__main__":
    sys.exit(main())
