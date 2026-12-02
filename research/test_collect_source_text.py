"""Regression tests for the PMC source-text collector."""
import hashlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import collect_source_text as collector


class CollectSourceTextTests(unittest.TestCase):
    def test_note_link_labels_can_span_lines_or_contain_brackets(self):
        bucket = "2020-2024"
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            period = root / bucket
            period.mkdir()
            (period / "Food-and-Nutrition.md").write_text(
                "[Trial [pilot] report](https://pmc.ncbi.nlm.nih.gov/articles/PMC123/)\n"
                "[Trial\nreport](https://pmc.ncbi.nlm.nih.gov/articles/PMC456/)",
                encoding="utf-8",
            )
            targets = collector.annotated_targets(root, [{"bucket": bucket}], ({}, {}, {}))

        self.assertEqual(targets, {"PMC123": bucket, "PMC456": bucket})

    def test_annotated_targets_include_observations_and_angle_wrapped_links(self):
        coverage = [{"bucket": "2020-2024"}, {"bucket": "2025-2029"}]
        indexes = ({"PMC8334977": "1980-1984"}, {"6410704": "PMC8334977"}, {})
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            period = root / "2020-2024"
            period.mkdir()
            observations = root / "2025-2029" / "Observations"
            observations.mkdir(parents=True)
            (period / "Food-and-Nutrition.md").write_text(
                "[Original](<https://pmc.ncbi.nlm.nih.gov/articles/PMC8827412/>)", encoding="utf-8"
            )
            (observations / "README.md").write_text(
                "[1983 study](https://pubmed.ncbi.nlm.nih.gov/6410704/)\n"
                "[Unindexed 2022 CC BY article](https://pmc.ncbi.nlm.nih.gov/articles/PMC9392516/)",
                encoding="utf-8",
            )
            (period / "README.md").write_text(
                "[Navigation](https://pmc.ncbi.nlm.nih.gov/articles/PMC333/)", encoding="utf-8"
            )

            targets = collector.annotated_targets(root, coverage, indexes)

        self.assertEqual(targets, {"PMC8827412": "2020-2024", "PMC8334977": "1980-1984"})

    @patch.object(collector, "get_object")
    @patch.object(collector, "select_version")
    def test_resumes_saved_article_with_empty_optional_headers(self, select_version, get_object):
        pmcid = "PMC12345"
        bucket = "2020-2024"
        body = b"Example article text.\n"
        object_path = f"/{pmcid}.2/{pmcid}.2.txt"
        checksum = hashlib.md5(body).hexdigest()
        get_object.return_value = body
        select_version.return_value = {
            "pmcid": pmcid,
            "version": 2,
            "title": "Example article",
            "license_code": "CC BY",
            "text_url": f"s3://pmc-oa-opendata{object_path}?md5={checksum}",
        }
        expected = (pmcid, "text_available", "CC BY", "2")

        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            self.assertEqual(collector.download(root, pmcid, bucket), expected)
            self.assertEqual(collector.download(root, pmcid, bucket), expected)
        select_version.assert_called_once_with(pmcid)
        get_object.assert_called_once_with(object_path)


if __name__ == "__main__":
    unittest.main()
