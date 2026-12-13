import unittest
from pin_israel_testflight_version import pin_manifest, verify_pair, verify_resolved, validate_version

VERSION = "20261210.13.40"
ROOT = """targets:
  App:
    info:
      properties:
        CFBundleDisplayName: OneBusAway Israel
  OBAWidget:
    info:
      properties:
        CFBundleDisplayName: OneBusAway Israel
"""
VERSION_SCRIPT = {"name": "Versioning", "script": '"${PROJECT_DIR}/scripts/version"'}
OTHER = {"name": "Preflight", "script": "echo check"}
BEFORE = {"targets": {"App": {"preBuildScripts": [VERSION_SCRIPT, OTHER]}}}


class VersionTests(unittest.TestCase):
    def test_pin_both_targets_and_keep_other_phase(self):
        result = pin_manifest(ROOT, BEFORE, VERSION)
        self.assertEqual(result.count('CFBundleVersion: "' + VERSION + '"'), 2)
        self.assertIn("preBuildScripts:REPLACE:", result)
        self.assertIn("Preflight", result)
        self.assertNotIn("scripts/version", result)

    def test_resolved_xcodegen_unquoted_version_phase(self):
        resolved = {"targets": {"App": {"preBuildScripts": [
            {"name": "Versioning", "script": "${PROJECT_DIR}/scripts/version",
             "runOnlyWhenInstalling": True}, OTHER
        ]}}}
        result = pin_manifest(ROOT, resolved, VERSION)
        self.assertIn("Preflight", result)
        self.assertNotIn("scripts/version", result)

    def test_invalid_time_rejected(self):
        for value in ("", "1", "20261210.25.00", "20261310.00.00"):
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    validate_version(value)

    def test_unexpected_version_script_rejected(self):
        with self.assertRaises(ValueError):
            pin_manifest(ROOT, {"targets": {"App": {"preBuildScripts": [
                {"name": "Versioning", "script": "unexpected"}
            ]}}}, VERSION)

    def test_duplicate_root_version_rejected(self):
        with self.assertRaises(ValueError):
            pin_manifest(ROOT.replace("CFBundleDisplayName", "CFBundleVersion", 1), BEFORE, VERSION)

    def test_matching_versions(self):
        main = {"CFBundleVersion": VERSION, "CFBundleShortVersionString": "26.4.0"}
        verify_pair(main, dict(main), VERSION)

    def test_widget_old_build_rejected(self):
        main = {"CFBundleVersion": VERSION, "CFBundleShortVersionString": "26.4.0"}
        with self.assertRaises(ValueError):
            verify_pair(main, dict(main, CFBundleVersion="1"), VERSION)

    def test_marketing_mismatch_rejected(self):
        main = {"CFBundleVersion": VERSION, "CFBundleShortVersionString": "26.4.0"}
        with self.assertRaises(ValueError):
            verify_pair(main, dict(main, CFBundleShortVersionString="1.0"), VERSION)

    def test_missing_version_rejected(self):
        with self.assertRaises(ValueError):
            verify_pair({}, {}, VERSION)

    def test_resolved_spec_gate(self):
        info = {"info": {"properties": {"CFBundleVersion": VERSION}}}
        after = {"targets": {"App": dict(info, preBuildScripts=[OTHER]), "OBAWidget": info}}
        verify_resolved(BEFORE, after, VERSION)
        after["targets"]["App"]["preBuildScripts"] = [VERSION_SCRIPT]
        with self.assertRaises(ValueError):
            verify_resolved(BEFORE, after, VERSION)


if __name__ == "__main__":
    unittest.main()
