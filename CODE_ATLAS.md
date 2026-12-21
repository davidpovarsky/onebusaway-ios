# onebusaway-ios · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`feature/israel-mot-adapter`)

- **מאגר:** `davidpovarsky/onebusaway-ios` · **ענף:** `feature/israel-mot-adapter` · **בסיס מסונכרן:** `01f97c3dbc5a` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `1,709` · **תיקיות קוד:** `252`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (feature/israel-mot-adapter)

```text
  .claude/  (2)
  .gitattributes
  .github/  (4)
  .gitignore
  .ruby-gemset
  .ruby-version
  .swiftlint.yml
  .swiftpm/  (1)
  AGENTS.md
  Apps/  (117)
  CLAUDE.md
  EVIDENCE_ARCHIVE.md
  Gemfile
  Gemfile.lock
  IsraelMOT/  (51)
  LICENSE
  OBAKit/  (634)
  OBAKitCore/  (172)
  OBAKitCoreiOS/  (24)
  OBAKitTests/  (507)
  OBAKitUITests/  (4)
  OBAKitWatch/  (30)
  OBAWidget/  (30)
  README.markdown
  WatchApp/  (15)
  WebResources/  (1)
  docs/  (87)
  fastlane/  (2)
  scripts/  (16)
```

### התפלגות נתיבים (feature/israel-mot-adapter)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בדיקות | 525 | `IsraelMOT/Tests/DTO/MOTDTODecodingTests.swift` · `IsraelMOT/Tests/DTO/MOTGetRoutesEncodingTests.swift` |
| מימוש | 328 | `Apps/KiedyBus/AppDelegate.h` · `Apps/KiedyBus/AppDelegate.m` |
| מסכים וממשק | 299 | `Apps/KiedyBus/Base.lproj/LaunchScreen.storyboard` · `Apps/OneBusAway/Base.lproj/LaunchScreen.storyboard` |
| משאבים ונכסים | 284 | `.claude/settings.json` · `.claude/skills/.gitkeep` |
| מודלים וחוזים | 98 | `IsraelMOT/Contracts/Identifiers.swift` · `IsraelMOT/Contracts/MOTFeatureCapabilities.swift` |
| תיעוד | 96 | `AGENTS.md` · `Apps/OneBusAway/gpx_files/README.markdown` |
| שירותים וליבה | 57 | `Apps/OneBusAway/gpx_files/capitolhill.gpx` · `Apps/Shared/CommonClient/OBARootInterfaceLauncher.h` |
| בנייה וכלים | 22 | `.github/workflows/evidence-hygiene-guard.yml` · `.github/workflows/israel-ios-ci.yml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/onebusaway-ios/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
