import copy
import json
import tempfile
from pathlib import Path

import fitz

from tcb_json_feed import validate_result


def make_pdf(path, text="ঢাকা বাজারদর পেঁয়াজ 60 70"):
    doc = fitz.open()
    page = doc.new_page()
    page.insert_text((72, 72), text)
    doc.save(path)
    doc.close()


def result():
    items = []
    for index in range(80):
        items.append({
            "name_bn": f"পণ্য {index}",
            "name_en": f"Item {index}",
            "group": "other",
            "unit": "kg",
            "price_low": 60,
            "price_high": 70,
            "price_avg": 65,
            "prev_week": {"low": 58, "high": 68},
            "prev_month": {"low": 55, "high": 65},
            "prev_year": {"low": 50, "high": 60},
        })
    return {
        "schema_version": 1,
        "report_date": "2026-12-24",
        "source": "TCB Dhaka retail",
        "source_url": "https://example.com/report.pdf",
        "fetched_at": "2026-12-24T10:00:00+00:00",
        "items": items,
    }


def main():
    with tempfile.TemporaryDirectory() as temp:
        pdf_path = Path(temp) / "report.pdf"
        make_pdf(pdf_path)
        valid = validate_result(result(), "2026-12-24", "https://example.com/report.pdf", pdf_path)
        assert len(valid["items"]) >= 80

        corrupt = copy.deepcopy(result())
        corrupt["items"][0]["price_low"] = 0.01
        try:
            validate_result(corrupt, "2026-12-24", "https://example.com/report.pdf", pdf_path)
            raise AssertionError("Corrupt price was accepted")
        except RuntimeError as error:
            assert "absurd" in str(error)

        mismatch = copy.deepcopy(result())
        mismatch["report_date"] = "2026-12-23"
        try:
            validate_result(mismatch, "2026-12-24", "https://example.com/report.pdf", pdf_path)
            raise AssertionError("Date mismatch was accepted")
        except RuntimeError as error:
            assert "date mismatch" in str(error)
    print("TCB validation tests passed")


if __name__ == "__main__":
    main()
