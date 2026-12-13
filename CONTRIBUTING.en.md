# Contributing to yusea-GO

yusea-GO is a fork of ccch1mneyyy/dsh-Go. Issues and pull requests are welcome.

## Issues

- Bugs: include device model, Android version, yusea-GO version, and reproduction steps; attach logs when possible (make sure in-app diagnostic exports are redacted first).
- Feature requests: describe the use case and the expected behavior.

## Pull requests

1. Open an issue (or comment on an existing one) describing what you plan to change, to avoid collisions.
2. Keep changes small and focused; prefer new modules over core edits so upstream merges stay easy.
3. Run the relevant checks below before submitting, and state your on-device verification status (say "not verified" when you did not test on a device).
4. Copy changes go in both languages (`app/lib/l10n/parts/*_zh.arb` and `*_en.arb`), then run `python3 app/tool/l10n_merge.py`; guide changes go in `docs/guide/`, then run `python3 app/tool/guide_sync.py`. Never hand-edit generated files (e.g. `app/lib/l10n/gen/`).
5. Never commit secrets, tokens, keystores, or personal data.

## Local checks

| Area | Command |
|---|---|
| Flutter | `(cd app && flutter analyze && flutter test)` |
| Dart packages | `(cd packages/<name> && dart analyze && dart test)` |
| Runtime patches | `python3 -I runtime/tests/test_patch_dsh.py` |
| Plugin SDK | `(cd sdk/plugin-kit && npm test)` |
| Copy/guide generation | `python3 app/tool/l10n_merge.py --check && python3 app/tool/guide_sync.py --check` |

See the README "Build" section for build steps. Phone control, runtime startup, and self-update changes require on-device verification; green CI does not prove device behavior.

## License

By contributing you agree your work is licensed under AGPL-3.0. See [ASSETS.md](ASSETS.md) for asset terms.
