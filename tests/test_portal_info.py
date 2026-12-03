import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))

from update_mod_portal_info import API_KEY_ENV, PortalError, build_fields, multipart_body


class PortalInfoTests(unittest.TestCase):
    def setUp(self):
        self.temp_dir = tempfile.TemporaryDirectory()
        self.root = Path(self.temp_dir.name)
        (self.root / "portal").mkdir()
        (self.root / "info.json").write_text(
            json.dumps(
                {
                    "name": "factorio-game-time-display",
                    "title": "Game Time Display",
                    "description": "A movable or docked elapsed-time clock.",
                }
            ),
            encoding="utf-8",
        )
        (self.root / "portal/metadata.json").write_text(
            json.dumps(
                {
                    "category": "utilities",
                    "license": "default_mit",
                    "homepage": "https://github.com/gbjnewman/factorio-game-time-display",
                    "source_url": "https://github.com/gbjnewman/factorio-game-time-display",
                }
            ),
            encoding="utf-8",
        )
        (self.root / "portal/description.md").write_text("# Game Time Display\n\nDocked and floating.", encoding="utf-8")
        (self.root / "portal/faq.md").write_text("**How do I switch modes?**\n\nUse the shortcut.", encoding="utf-8")

    def tearDown(self):
        self.temp_dir.cleanup()

    def test_reuses_existing_upload_secret_for_edit_api(self):
        self.assertEqual(API_KEY_ENV, "FACTORIO_MOD_PORTAL_UPLOAD_API_KEY")

    def test_build_fields_uses_mod_summary_and_listing_files(self):
        fields = build_fields(self.root)
        self.assertIn(("mod", "factorio-game-time-display"), fields)
        self.assertIn(("summary", "A movable or docked elapsed-time clock."), fields)
        self.assertIn(("description", "# Game Time Display\n\nDocked and floating."), fields)
        self.assertIn(("faq", "**How do I switch modes?**\n\nUse the shortcut."), fields)
        self.assertIn(("category", "utilities"), fields)
        self.assertIn(("license", "default_mit"), fields)

    def test_tags_are_encoded_as_repeated_fields(self):
        metadata_path = self.root / "portal/metadata.json"
        metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
        metadata["tags"] = ["gui", "utility"]
        metadata_path.write_text(json.dumps(metadata), encoding="utf-8")
        fields = build_fields(self.root)
        self.assertIn(("tags", "gui"), fields)
        self.assertIn(("tags", "utility"), fields)

    def test_unknown_metadata_field_is_rejected(self):
        metadata_path = self.root / "portal/metadata.json"
        metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
        metadata["extra"] = "not supported"
        metadata_path.write_text(json.dumps(metadata), encoding="utf-8")
        with self.assertRaises(PortalError):
            build_fields(self.root)

    def test_non_https_source_url_is_rejected(self):
        metadata_path = self.root / "portal/metadata.json"
        metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
        metadata["source_url"] = "http://example.com/source"
        metadata_path.write_text(json.dumps(metadata), encoding="utf-8")
        with self.assertRaises(PortalError):
            build_fields(self.root)

    def test_multipart_body_contains_all_fields(self):
        fields = [("mod", "factorio-game-time-display"), ("description", "A clock with docked mode.")]
        boundary, body = multipart_body(fields)
        text = body.decode("utf-8")
        self.assertIn(boundary, text)
        self.assertIn('name="mod"', text)
        self.assertIn("factorio-game-time-display", text)
        self.assertIn("A clock with docked mode.", text)
        self.assertTrue(text.endswith(f"--{boundary}--\r\n"))


if __name__ == "__main__":
    unittest.main()
