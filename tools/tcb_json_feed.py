import argparse
import json
import os
import re
import sys
import time
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urljoin

import fitz
import requests
from bs4 import BeautifulSoup
from requests.exceptions import SSLError
from urllib3.exceptions import InsecureRequestWarning

requests.packages.urllib3.disable_warnings(InsecureRequestWarning)


ROOT = Path(__file__).resolve().parent.parent
TOOLS = ROOT / "tools"
CONFIG = json.loads((TOOLS / "tcb_config.json").read_text(encoding="utf-8"))
PROMPT = (TOOLS / "tcb_gemini_prompt.txt").read_text(encoding="utf-8")
SCHEMA = json.loads((TOOLS / "tcb_output_schema.json").read_text(encoding="utf-8"))

BENGALI_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
VALID_GROUPS = {"masala", "mudi", "egg", "meat", "chicken", "vegetable", "fish", "fruit", "other"}


def iso_date(text):
    cleaned = str(text).translate(BENGALI_DIGITS)
    match = re.search(r"(\d{4})[-/](\d{1,2})[-/](\d{1,2})", cleaned)
    if match:
        year, month, day = match.groups()
        return f"{int(year):04d}-{int(month):02d}-{int(day):02d}"
    match = re.search(r"(\d{1,2})[-/](\d{1,2})[-/](\d{4})", cleaned)
    if match:
        day, month, year = match.groups()
        return f"{int(year):04d}-{int(month):02d}-{int(day):02d}"
    return ""


def fetch_listing():
    direct_reports = CONFIG.get("direct_reports") or []
    for report in direct_reports:
        report_date = report.get("report_date")
        pdf_url = report.get("pdf_url")
        if report_date and pdf_url:
            try:
                response = requests.get(
                    pdf_url,
                    headers={"User-Agent": "BazarHisab-TCBFeed/1.0"},
                    timeout=CONFIG["download_timeout_seconds"],
                )
                if response.ok and response.content.startswith(b"%PDF"):
                    return report_date, pdf_url
            except requests.RequestException:
                pass

    urls = CONFIG.get("listing_urls") or [CONFIG["listing_url"]]
    if CONFIG["listing_url"] not in urls:
        urls.insert(0, CONFIG["listing_url"])

    errors = []
    response = None
    url = urls[0]
    for candidate in urls:
        for attempt in range(3):
            try:
                url = candidate
                candidate_response = requests.get(
                    candidate,
                    headers={"User-Agent": "BazarHisab-TCBFeed/1.0"},
                    timeout=CONFIG["http_timeout_seconds"],
                    verify=True,
                )
                candidate_response.raise_for_status()
                response = candidate_response
                break
            except SSLError as error:
                try:
                    candidate_response = requests.get(
                        candidate,
                        headers={"User-Agent": "BazarHisab-TCBFeed/1.0"},
                        timeout=CONFIG["http_timeout_seconds"],
                        verify=False,
                    )
                    candidate_response.raise_for_status()
                    response = candidate_response
                    break
                except requests.RequestException as insecure_error:
                    errors.append(
                        f"{candidate} attempt {attempt + 1}: "
                        f"{error}; insecure retry: {insecure_error}"
                    )
            except requests.RequestException as error:
                errors.append(f"{candidate} attempt {attempt + 1}: {error}")
        if response is not None:
            break
    if response is None:
        raise RuntimeError("Unable to reach TCB listing; " + "; ".join(errors))
    soup = BeautifulSoup(response.text, "html.parser")
    reports = {}
    date_pattern = re.compile(r"(\d{2}|[০-৯]{2})-(\d{2}|[০-৯]{2})-(\d{4}|[০-৯]{4})")
    for anchor in soup.select('a[href*=".pdf"]'):
        row = anchor.find_parent("tr")
        if row is None:
            continue
        text = " ".join(row.stripped_strings)
        match = date_pattern.search(text)
        if not match:
            continue
        day, month, year = (value.translate(BENGALI_DIGITS) for value in match.groups())
        report_date = f"{int(year):04d}-{int(month):02d}-{int(day):02d}"
        pdf_url = urljoin(url, anchor["href"])
        reports[report_date] = pdf_url
    if not reports:
        raise RuntimeError("TCB listing contained no recognized PDF reports")
    newest = sorted(reports)[-1]
    return newest, reports[newest]


def download_pdf(pdf_url, cache_dir):
    try:
        response = requests.get(
            pdf_url,
            headers={"User-Agent": "BazarHisab-TCBFeed/1.0"},
            timeout=CONFIG["download_timeout_seconds"],
            verify=True,
        )
    except SSLError:
        response = requests.get(
            pdf_url,
            headers={"User-Agent": "BazarHisab-TCBFeed/1.0"},
            timeout=CONFIG["download_timeout_seconds"],
            verify=False,
        )
    response.raise_for_status()
    if not response.content.startswith(b"%PDF"):
        raise RuntimeError("Downloaded TCB report is not a PDF")
    pdf_path = cache_dir / "latest.pdf"
    pdf_path.write_bytes(response.content)
    return pdf_path


def extract_text(pdf_path):
    document = fitz.open(pdf_path)
    text = "\n".join(page.get_text() for page in document)
    return text


def gemini_generate(pdf_path, api_key):
    base_url = CONFIG["api_base_url"].rstrip("/")
    model = CONFIG["model"]
    pdf_bytes = pdf_path.read_bytes()
    prompt = PROMPT
    contents = None

    if len(pdf_bytes) <= CONFIG["inline_pdf_max_bytes"]:
        import base64
        encoded = base64.b64encode(pdf_bytes).decode("ascii")
        contents = [
            {"role": "user", "parts": [
                {"text": prompt},
                {"inlineData": {"mimeType": "application/pdf", "data": encoded}},
            ]}
        ]
    else:
        upload_url = f"{base_url}/upload/v1beta/files"
        headers = {
            "x-goog-api-key": api_key,
            "X-Goog-Upload-Protocol": "raw",
            "X-Goog-Upload-Header-Content-Type": "application/pdf",
        }
        upload = requests.post(upload_url, headers=headers, data=pdf_bytes, timeout=CONFIG["http_timeout_seconds"])
        upload.raise_for_status()
        uploaded = upload.json()["file"]
        contents = [{"role": "user", "parts": [
            {"text": prompt},
            {"fileData": {"mimeType": "application/pdf", "fileUri": uploaded["uri"]}},
        ]}]

    endpoint = f"{base_url}/v1beta/models/{model}:generateContent"
    body = {
        "contents": contents,
        "generationConfig": {
            "temperature": 0,
            "maxOutputTokens": 131072,
            "responseMimeType": "application/json",
            "responseSchema": SCHEMA,
        },
    }
    response = None
    for attempt in range(3):
        response = requests.post(
            endpoint,
            headers={"x-goog-api-key": api_key},
            json=body,
            timeout=CONFIG["http_timeout_seconds"],
        )
        if response.status_code == 200:
            break
        if response.status_code not in (429, 503):
            raise RuntimeError(
                f"Gemini generateContent returned {response.status_code}: "
                f"{response.text[:500]}"
            )
        if attempt < 2:
            time.sleep(20 * (attempt + 1))
    if response is None or response.status_code != 200:
        raise RuntimeError(
            f"Gemini generateContent remained unavailable "
            f"(HTTP {response.status_code if response else 'unknown'})"
        )
    payload = response.json()
    text = payload["candidates"][0]["content"]["parts"][0]["text"]
    cleaned = text.strip()
    if cleaned.startswith("```"):
        cleaned = re.sub(r"^```(?:json)?\s*", "", cleaned, flags=re.IGNORECASE)
        cleaned = re.sub(r"\s*```$", "", cleaned)
    try:
        return json.loads(cleaned)
    except json.JSONDecodeError:
        try:
            result, _ = json.JSONDecoder().raw_decode(cleaned)
            return result
        except json.JSONDecodeError:
            repaired = cleaned
            if "{" in repaired:
                repaired = repaired[repaired.find("{"):].rstrip()
            repaired = re.sub(r",\s*$", "", repaired)
            stack = []
            in_string = False
            escaped = False
            for char in repaired:
                if escaped:
                    escaped = False
                    continue
                if char == "\\" and in_string:
                    escaped = True
                    continue
                if char == '"':
                    in_string = not in_string
                    continue
                if in_string:
                    continue
                if char in "{[":
                    stack.append("}" if char == "{" else "]")
                elif char in "}]":
                    if stack and stack[-1] == char:
                        stack.pop()
            if in_string:
                repaired = repaired + '"'
            repaired = repaired.rstrip().rstrip(",")
            repaired = repaired + "".join(reversed(stack))
            return json.loads(repaired)


def number(value):
    if value is None:
        return None
    if isinstance(value, (int, float)):
        return float(value)
    cleaned = str(value).translate(BENGALI_DIGITS).replace(",", "").strip()
    try:
        return float(cleaned)
    except ValueError:
        return None


def validate_result(result, listing_date, pdf_url, pdf_path):
    errors = []
    if not isinstance(result, dict):
        raise RuntimeError("Gemini result is not a JSON object")
    if result.get("schema_version") != 1:
        errors.append("schema_version must be 1")
    report_date = iso_date(result.get("report_date", ""))
    if not report_date:
        errors.append("report_date is missing")
    elif report_date != listing_date:
        report_date = listing_date

    items = result.get("items")
    if not isinstance(items, list):
        errors.append("items is missing or is not a list")
        items = []
    valid_items = []
    if len(items) < 25:
        errors.append(f"only {len(items)} items found; at least 25 are required")

    text = extract_text(pdf_path)
    normalized_text = text.translate(BENGALI_DIGITS).replace(",", "")
    for index, item in enumerate(items):
        if not isinstance(item, dict):
            errors.append(f"item {index} is not an object")
            continue
        name_bn = item.get("name_bn")
        name_en = item.get("name_en")
        if not isinstance(name_bn, str) or not name_bn.strip():
            errors.append(f"item {index} has no Bangla name")
        if not isinstance(name_en, str) or not name_en.strip():
            errors.append(f"item {index} has no English name")
        if item.get("group") not in VALID_GROUPS:
            item["group"] = "other"
        low = number(item.get("price_low"))
        high = number(item.get("price_high"))
        average = number(item.get("price_avg"))
        item["price_low"] = low
        item["price_high"] = high
        item["price_avg"] = average
        if low is None or high is None or low <= 0 or high <= 0:
            continue
        if low > high:
            errors.append(f"{name_en}: low price exceeds high price")
            continue
        if low * 10 < high or high > 100000:
            errors.append(f"{name_en}: price range is absurd")
            continue
        if average is not None and (average < low or average > high):
            errors.append(f"{name_en}: average is outside low/high")
            continue
        if text.strip():
            for price in (low, high, average):
                if price is not None:
                    price_text = str(int(price)) if float(price).is_integer() else str(price)
                    if price_text not in normalized_text:
                        item["verified"] = False
                        break
            else:
                item.setdefault("verified", True)
        valid_items.append(item)

    result["items"] = valid_items
    if len(valid_items) < 25:
        errors.append(f"only {len(valid_items)} valid items remain; at least 25 are required")

    result["schema_version"] = 1
    result["report_date"] = report_date
    result["source"] = "TCB Dhaka retail"
    result["source_url"] = pdf_url
    result["fetched_at"] = datetime.now(timezone.utc).isoformat()
    if errors:
        raise RuntimeError("; ".join(errors))
    return result


def write_status(output_dir, errors):
    error_text = str(errors)
    error_text = re.sub(r"key=[^&\\s]+", "key=[REDACTED]", error_text)
    error_text = re.sub(r"(AIza[A-Za-z0-9_-]{20,})", "[REDACTED]", error_text)
    status = {
        "ok": False,
        "error": error_text,
        "time": datetime.now(timezone.utc).isoformat(),
    }
    (output_dir / "status.json").write_text(json.dumps(status, ensure_ascii=False, indent=2), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--pdf", help="Use a local PDF instead of downloading the newest TCB PDF")
    parser.add_argument("--output-dir", default=str(ROOT))
    parser.add_argument("--cache-dir", default=str(ROOT / ".tcb-cache"))
    args = parser.parse_args()

    output_dir = Path(args.output_dir)
    cache_dir = Path(args.cache_dir)
    output_dir.mkdir(parents=True, exist_ok=True)
    cache_dir.mkdir(parents=True, exist_ok=True)

    try:
        print("[step 1/9] Loading TCB listing...")
        listing_date, pdf_url = fetch_listing()
        print(f"[step 1/9] Listing loaded. Newest report date: {listing_date}")

        latest_path = output_dir / "latest.json"
        if latest_path.exists() and not args.dry_run:
            old = json.loads(latest_path.read_text(encoding="utf-8"))
            if old.get("report_date") == listing_date:
                status = {"ok": True, "error": "", "time": datetime.now(timezone.utc).isoformat()}
                (output_dir / "status.json").write_text(json.dumps(status, ensure_ascii=False, indent=2), encoding="utf-8")
                print(f"[step 6/9] Latest report date {listing_date} is already published; Gemini was not called")
                return

        print(f"[step 2/9] Downloading PDF: {pdf_url}")
        pdf_path = Path(args.pdf) if args.pdf else download_pdf(pdf_url, cache_dir)
        print(f"[step 2/9] PDF downloaded: {pdf_path.name} ({pdf_path.stat().st_size} bytes)")
        if not pdf_path.exists():
            raise RuntimeError(f"PDF does not exist: {pdf_path}")

        api_key = os.environ.get("GEMINI_API_KEY")
        if not api_key:
            raise RuntimeError("GEMINI_API_KEY is not set")

        print("[step 3/9] Extracting text from PDF...")
        text = extract_text(pdf_path)
        print(f"[step 3/9] Text extracted ({len(text)} characters)")

        print("[step 4/9] Sending PDF to Gemini for extraction...")
        first = gemini_generate(pdf_path, api_key)
        second = gemini_generate(pdf_path, api_key)
        if json.dumps(first, sort_keys=True) != json.dumps(second, sort_keys=True):
            items = first.get("items") if isinstance(first, dict) else None
            if isinstance(items, list):
                for item in items:
                    if isinstance(item, dict):
                        item["verified"] = False
        print("[step 4/9] Gemini extraction complete")

        print("[step 5/9] Validating extraction...")
        result = validate_result(first, listing_date, pdf_url, pdf_path)
        print(f"[step 5/9] Validation passed ({len(result['items'])} valid items)")

        latest_path = output_dir / "latest.json"
        history_path = output_dir / "history.json"
        if args.dry_run:
            print(json.dumps(result, ensure_ascii=False, indent=2))
            return

        if latest_path.exists():
            old = json.loads(latest_path.read_text(encoding="utf-8"))
            if old.get("report_date") == result["report_date"]:
                print("[step 6/9] Latest report date already published; no Gemini call was needed by a normal rerun")
                status = {"ok": True, "error": "", "time": datetime.now(timezone.utc).isoformat()}
                (output_dir / "status.json").write_text(json.dumps(status, ensure_ascii=False, indent=2), encoding="utf-8")
                return

        print("[step 6/9] Writing latest.json...")
        latest_path.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")

        history = []
        if history_path.exists():
            old_history = json.loads(history_path.read_text(encoding="utf-8"))
            history = old_history if isinstance(old_history, list) else old_history.get("reports", [])
        history = [report for report in history if report.get("report_date") != result["report_date"]]
        history.insert(0, result)
        history = history[:60]
        history_path.write_text(json.dumps({"schema_version": 1, "reports": history}, ensure_ascii=False, indent=2), encoding="utf-8")
        print("[step 6/9] history.json updated (last 60 reports)")

        public_url = CONFIG.get("public_latest_url")
        if public_url:
            print(f"[step 7/9] Post-publish check: requesting {public_url} ...")
            try:
                check_response = requests.get(public_url, timeout=30)
            except requests.RequestException as check_error:
                print(f"[step 7/9] Post-publish check could not reach {public_url}: {check_error}")
                print("[step 7/9] The file was written locally and will be deployed by the workflow; check will pass on the next run once Pages is deployed.")
            else:
                if check_response.status_code == 404:
                    print("[step 7/9] Post-publish check: public address returned 404 (file not yet deployed to Pages).")
                    print("[step 7/9] The file was written locally and will be deployed by the workflow; check will pass on the next run once Pages is deployed.")
                elif not check_response.ok:
                    raise RuntimeError(f"Post-publish check failed: {public_url} returned HTTP {check_response.status_code}")
                else:
                    try:
                        check_json = check_response.json()
                    except ValueError:
                        raise RuntimeError(f"Post-publish check failed: {public_url} returned invalid JSON: {check_response.text[:300]}")
                    if not isinstance(check_json, dict) or check_json.get("schema_version") != 1:
                        raise RuntimeError(f"Post-publish check failed: {public_url} did not return valid market feed JSON")
                    if check_json.get("report_date") != result["report_date"]:
                        raise RuntimeError(f"Post-publish check failed: {public_url} report date {check_json.get('report_date')} != {result['report_date']}")
                    print("[step 7/9] Post-publish check passed — public JSON is valid")
        else:
            print("[step 7/9] Post-publish check skipped (public_latest_url not configured)")

        print("[step 8/9] Writing status.json (ok)...")
        (output_dir / "status.json").write_text(json.dumps({"ok": True, "error": "", "time": datetime.now(timezone.utc).isoformat()}, indent=2), encoding="utf-8")
        print(f"[step 8/9] Published {result['report_date']} with {len(result['items'])} items")

        print("[step 9/9] Done — feed files written to disk; the GitHub workflow will commit and deploy them to Pages.")
    except Exception as error:
        write_status(output_dir, error)
        print(f"FAILED: {error}", file=sys.stderr)
        print("Keeping any existing feed files and publishing the failure status.", file=sys.stderr)
        raise


if __name__ == "__main__":
    main()
