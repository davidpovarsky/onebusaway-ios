# onebusaway-ios · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`tooling/israel-beta-version-20261210`)

- **מאגר:** `davidpovarsky/onebusaway-ios` · **ענף:** `tooling/israel-beta-version-20261210` · **בסיס מסונכרן:** `0863f031bd8d` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `1,676` · **תיקיות קוד:** `233`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (tooling/israel-beta-version-20261210)

```text
  .agents/  (16)
  .claude/  (2)
  .codex/  (7)
  .gitattributes
  .github/  (4)
  .gitignore
  .ruby-gemset
  .ruby-version
  .swiftlint.yml
  .swiftpm/  (1)
  AGENTS.md
  Apps/  (116)
  CLAUDE.md
  EVIDENCE_ARCHIVE.md
  GEMINI.md
  Gemfile
  Gemfile.lock
  LICENSE
  OBAKit/  (630)
  OBAKitCore/  (171)
  OBAKitCoreiOS/  (24)
  OBAKitTests/  (507)
  OBAKitUITests/  (4)
  OBAKitWatch/  (29)
  OBAWidget/  (29)
  README.markdown
  WatchApp/  (14)
  WebResources/  (1)
  docs/  (84)
  fastlane/  (2)
  scripts/  (21)
  tools/  (1)
```

### התפלגות נתיבים (tooling/israel-beta-version-20261210)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בדיקות | 511 | `OBAKitTests/Alerts/TransitAlertHTMLInjectionTests.swift` · `OBAKitTests/Analytics/UmamiAnalyticsTests.swift` |
| מימוש | 313 | `Apps/KiedyBus/AppDelegate.h` · `Apps/KiedyBus/AppDelegate.m` |
| מסכים וממשק | 297 | `Apps/KiedyBus/Base.lproj/LaunchScreen.storyboard` · `Apps/OneBusAway/Base.lproj/LaunchScreen.storyboard` |
| משאבים ונכסים | 276 | `.claude/settings.json` · `.claude/skills/.gitkeep` |
| תיעוד | 110 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| מודלים וחוזים | 86 | `OBAKit/Analytics/AnalyticsModel.swift` · `OBAKit/Donations/DonationModel.swift` |
| שירותים וליבה | 54 | `Apps/OneBusAway/gpx_files/capitolhill.gpx` · `Apps/Shared/CommonClient/OBARootInterfaceLauncher.h` |
| בנייה וכלים | 29 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/onebusaway-ios/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
