# bazar_hisab

Flutter app for daily market expense tracking and TCB government market prices.

## TCB JSON feed setup

1. Create a Google AI Studio API key at https://aistudio.google.com/apikey.
2. Create a public GitHub repository and push this project to its `main` branch.
3. In the repository open **Settings > Secrets and variables > Actions** and add `GEMINI_API_KEY`.
4. Open **Settings > Pages**, set Source to **GitHub Actions**, and save.
5. Push a commit. The workflow runs at 1:15 PM, 2:30 PM and 4:30 PM Bangladesh time plus on demand.
6. After the first successful run, open `https://<github-user>.github.io/<repository-name>/latest.json` and confirm it contains a `report_date` and `items`.
7. Run `flutter build apk --release --dart-define=TCB_JSON_FEED_URL=https://<github-user>.github.io/<repository-name>/latest.json`.
8. In the app open Insights > Settings and keep or change **Market data address**.

The Gemini key is only used by GitHub Actions or the optional on-phone fallback. It must not be added to Dart code or committed files.
GitHub Actions can pause schedules on inactive repositories. Push a small commit periodically or use Repository > Actions > enable workflow after inactivity.

## Server files

- `tools/tcb_json_feed.py`: TCB listing discovery, PDF download, Gemini extraction, validation and publishing
- `tools/tcb_gemini_prompt.txt`: extraction prompt
- `tools/tcb_config.json`: model, API base URL and timeout settings
- `tools/tcb_output_schema.json`: Gemini structured-output schema
- `.github/workflows/tcb-market-feed.yml`: schedule and GitHub Pages publishing

## Dry run and tests

```powershell
python tools/test_tcb_validation.py
python tools/tcb_json_feed.py --dry-run --cache-dir .tcb-cache --output-dir .
```

Dry run still requires `GEMINI_API_KEY` because it performs extraction. It does not publish or change `latest.json`, `history.json` or `status.json`.
