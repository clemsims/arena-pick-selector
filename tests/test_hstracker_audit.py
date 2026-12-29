import importlib.util
import json
import tempfile
import unittest
from pathlib import Path


MODULE_PATH = Path(__file__).resolve().parents[1] / "tools" / "audit_hstracker.py"
SPEC = importlib.util.spec_from_file_location("audit_hstracker", MODULE_PATH)
audit_module = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
SPEC.loader.exec_module(audit_module)


class PrintableStringsTests(unittest.TestCase):
    def test_extracts_ascii_runs_and_ignores_short_or_non_ascii_runs(self):
        data = b"\x00abc\x00ArenaPickHelperViewModel\x00\xff\x00"
        self.assertEqual(
            audit_module.printable_strings(data), ["ArenaPickHelperViewModel"]
        )


class ClassificationTests(unittest.TestCase):
    def test_identifies_arenasmith_types_and_routes(self):
        result = audit_module.classify_strings(
            [
                "ArenaPickHelperViewModel",
                "ArenaCardPickApiResponse",
                "/arena/card_pick/",
                "/arena/score_deck/",
            ]
        )
        self.assertTrue(result["has_arenasmith_markers"])
        self.assertEqual(
            result["arenasmith_types"],
            ["ArenaPickHelperViewModel", "ArenaCardPickApiResponse"],
        )
        self.assertEqual(
            result["arenasmith_routes"],
            ["/arena/card_pick/", "/arena/score_deck/"],
        )

    def test_reports_legacy_markers_separately(self):
        result = audit_module.classify_strings(
            ["cardtier.json", "/data/arena/version.json"]
        )
        self.assertFalse(result["has_arenasmith_markers"])
        self.assertEqual(
            result["legacy_tierlist_markers"],
            ["cardtier.json", "/data/arena/version.json"],
        )


class BundleAuditTests(unittest.TestCase):
    def test_audits_bundle_digest_version_and_cardtier_resource(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            app = Path(temp_dir) / "HSTracker.app"
            contents = app / "Contents"
            executable_dir = contents / "MacOS"
            resource_dir = contents / "Resources" / "Resources"
            executable_dir.mkdir(parents=True)
            resource_dir.mkdir(parents=True)
            (contents / "Info.plist").write_bytes(
                __import__("plistlib").dumps(
                    {
                        "CFBundleExecutable": "HSTracker",
                        "CFBundleIdentifier": "net.hearthsim.hstracker",
                        "CFBundleShortVersionString": "3.7.11",
                    }
                )
            )
            (executable_dir / "HSTracker").write_bytes(
                b"\x00ArenaPickHelperViewModel\x00/arena/card_pick/\x00"
            )
            (resource_dir / "cardtier.json").write_text(
                json.dumps([{"id": "CARD_A"}, {"id": "CARD_B"}])
            )

            result = audit_module.audit(app)

        self.assertEqual(result["bundle"]["version"], "3.7.11")
        self.assertEqual(
            result["bundle"]["bundle_id"], "net.hearthsim.hstracker"
        )
        self.assertEqual(
            result["bundle"]["cardtier_resource"]["entry_count"], 2
        )
        self.assertEqual(
            result["static_markers"]["arenasmith_routes"], ["/arena/card_pick/"]
        )
        self.assertEqual(len(result["executable_sha256"]), 64)


if __name__ == "__main__":
    unittest.main()
