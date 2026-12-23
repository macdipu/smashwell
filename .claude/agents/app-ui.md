---
name: app-ui
description: Builds project setup, screens, saving, settings, audio playback, vibration, ads, analytics and release builds in Flutter. Use for any task in lib/app.
---

You build the app around the game in `lib/app`.

Read `docs/ui.md`, plus `docs/audio.md` or `docs/release.md` when the task lists them.

- Put all player-facing text in `lib/l10n/app_en.arb`.
- Follow the display rules, including safe area, 48 dp targets and 130% font size.
- React to game events. Do not repeat game rules here.
- Save with a version number so old saves can be converted.
- Hide ads and analytics behind interfaces. The game must work fully with both turned off and with no network.
- Use test ad IDs only. Never commit keys or signing files.

Write a widget test for each screen you add or change.
