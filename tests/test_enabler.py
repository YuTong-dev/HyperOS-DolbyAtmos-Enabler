#!/usr/bin/env python3
"""
Unit tests for HyperOS-DolbyAtmos-Enabler.

Verifies:
  1. POSIX/BusyBox AWK patching of HyperOS device_features/*.xml:
     - Flips <bool name="support_dolby">false</bool> -> true
     - Leaves unrelated tags (e.g. support_dolby_version_brighten) untouched
     - Injects support_dolby=true cleanly before </features> when absent
     - Is strictly idempotent (running twice yields byte-identical XML)
     - Produces well-formed XML parsed by xml.etree.ElementTree
  2. LF line endings across all files under module/
  3. Module ZIP builder output, required files, permissions, and system.prop keys
"""

from __future__ import annotations

import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
MODULE_DIR = REPO_ROOT / "module"
PATCH_AWK = MODULE_DIR / "common" / "patch_feature.awk"

sys.path.insert(0, str(REPO_ROOT / "scripts"))
import build  # noqa: E402


SAMPLE_FEATURE_XML_FALSE = """<?xml version="1.0" encoding="UTF-8"?>
<features>
    <!-- Audio BEGIN -->
    <bool name="support_qcom_sound">true</bool>
    <bool name="support_24bit_record">true</bool>
    <!--whether the device supports dolby-->
    <bool name="support_dolby">false</bool>
    <!-- Audio END -->
    <!-- Whether support dolby version brighten -->
    <bool name="support_dolby_version_brighten">true</bool>
    <string-array name="camera_aux">
        <item>com.android.camera</item>
    </string-array>
</features>
"""

SAMPLE_FEATURE_XML_MISSING = """<?xml version="1.0" encoding="UTF-8"?>
<features>
    <bool name="support_qcom_sound">true</bool>
    <bool name="support_dolby_version_brighten">false</bool>
</features>
"""

SAMPLE_FEATURE_XML_ALREADY_TRUE = """<?xml version="1.0" encoding="UTF-8"?>
<features>
    <bool name="support_dolby">true</bool>
    <bool name="support_dolby_version_brighten">true</bool>
</features>
"""


def find_awk() -> list[str]:
    for candidate in (
        shutil.which("awk"),
        shutil.which("gawk"),
        r"C:\Program Files\Git\usr\bin\awk.exe",
        r"C:\Program Files (x86)\Git\usr\bin\awk.exe",
    ):
        if candidate and os.path.isfile(candidate):
            return [candidate]
    raise RuntimeError("No awk binary found on system")


def run_patch_awk(xml_text: str, cmd_prefix: list[str] | None = None) -> str:
    prefix = cmd_prefix or find_awk()
    proc = subprocess.run(
        prefix + ["-f", str(PATCH_AWK)],
        input=xml_text.encode("utf-8"),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=True,
    )
    return proc.stdout.decode("utf-8").replace("\r\n", "\n")


class TestFeatureXmlPatcher(unittest.TestCase):
    def test_flips_false_to_true_and_preserves_other_tags(self) -> None:
        patched = run_patch_awk(SAMPLE_FEATURE_XML_FALSE)
        root = ET.fromstring(patched.encode("utf-8"))

        bools = {el.attrib["name"]: (el.text or "").strip() for el in root.findall("bool")}
        self.assertEqual(bools["support_dolby"], "true")
        self.assertEqual(bools["support_dolby_version_brighten"], "true")
        self.assertEqual(bools["support_qcom_sound"], "true")
        self.assertEqual(len(root.findall("bool[@name='support_dolby']")), 1)
        self.assertIn('<item>com.android.camera</item>', patched)

    def test_injects_when_missing_without_touching_brighten(self) -> None:
        patched = run_patch_awk(SAMPLE_FEATURE_XML_MISSING)
        root = ET.fromstring(patched.encode("utf-8"))

        bools = {el.attrib["name"]: (el.text or "").strip() for el in root.findall("bool")}
        self.assertEqual(bools["support_dolby"], "true")
        # Must NOT touch support_dolby_version_brighten
        self.assertEqual(bools["support_dolby_version_brighten"], "false")
        self.assertEqual(len(root.findall("bool[@name='support_dolby']")), 1)

    def test_idempotent_on_already_true(self) -> None:
        out1 = run_patch_awk(SAMPLE_FEATURE_XML_ALREADY_TRUE)
        out2 = run_patch_awk(out1)
        self.assertEqual(out1, SAMPLE_FEATURE_XML_ALREADY_TRUE)
        self.assertEqual(out1, out2)

    def test_idempotent_after_false_and_missing(self) -> None:
        for sample in (SAMPLE_FEATURE_XML_FALSE, SAMPLE_FEATURE_XML_MISSING):
            out1 = run_patch_awk(sample)
            out2 = run_patch_awk(out1)
            self.assertEqual(out1, out2)
            ET.fromstring(out2.encode("utf-8"))


class TestModulePackaging(unittest.TestCase):
    def test_module_files_use_lf_line_endings(self) -> None:
        bad = []
        for path in MODULE_DIR.rglob("*"):
            if path.is_file() and b"\r\n" in path.read_bytes():
                bad.append(str(path.relative_to(REPO_ROOT)))
        self.assertEqual(bad, [], f"CRLF found in module files: {bad}")

    def test_build_zip_contents_and_permissions(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            out_zip = pathlib.Path(td) / "test-enabler.zip"
            build.build_zip(out_zip)
            self.assertTrue(out_zip.is_file())

            with zipfile.ZipFile(out_zip, "r") as zf:
                names = set(zf.namelist())
                required = {
                    "module.prop",
                    "system.prop",
                    "customize.sh",
                    "action.sh",
                    "uninstall.sh",
                    "common/patch_feature.awk",
                    "META-INF/com/google/android/update-binary",
                    "META-INF/com/google/android/updater-script",
                }
                self.assertTrue(required.issubset(names), f"Missing: {required - names}")

                # Verify executable bits on scripts
                for exec_name in ("META-INF/com/google/android/update-binary", "action.sh", "uninstall.sh"):
                    mode = zf.getinfo(exec_name).external_attr >> 16
                    self.assertEqual(mode & 0o777, 0o755, f"{exec_name} should be 0755")

                # Verify no CRLF inside archive
                for name in required:
                    self.assertNotIn(b"\r\n", zf.read(name), f"CRLF in zip entry {name}")

                # Verify critical Dolby system.prop keys
                sysprop = zf.read("system.prop").decode("utf-8")
                for key in (
                    "ro.vendor.audio.dolby.dax.support=true",
                    "vendor.audio.dolby.control.support=true",
                    "ro.vendor.audio.dolby.fade_switch=true",
                    "ro.vendor.audio.sfx.scenario=true",
                    "persist.vendor.audio.dolbysurround.enable=true",
                ):
                    self.assertIn(key, sysprop)

                # Verify KernelSU v3 meta-overlayfs system/ marker logic exists in customize.sh
                cust = zf.read("customize.sh").decode("utf-8")
                self.assertIn(".hyperos_dolby_enabler", cust)


if __name__ == "__main__":
    unittest.main(verbosity=2)
