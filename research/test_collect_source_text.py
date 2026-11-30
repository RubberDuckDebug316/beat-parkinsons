"""Regression tests for the PMC source-text collector."""
import hashlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import collect_source_text as collector


class CollectSourceTextTests(unittest.TestCase):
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
