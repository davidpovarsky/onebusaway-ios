# onebusaway-ios · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`feature/israel-local-catalog-smart-map-provider-architecture`)

- **מאגר:** `davidpovarsky/onebusaway-ios` · **ענף:** `feature/israel-local-catalog-smart-map-provider-architecture` · **בסיס מסונכרן:** `0c64625eebd8` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `1,769` · **תיקיות קוד:** `253`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (feature/israel-local-catalog-smart-map-provider-architecture)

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
  Apps/  (117)
  CLAUDE.md
  EVIDENCE_ARCHIVE.md
  GEMINI.md
  Gemfile
  Gemfile.lock
  IMPLEMENTATION_EXECUTION_LOG.md
  IsraelMOT/  (62)
  LICENSE
  MAP_ENDPOINT_DECISION.md
  NEXT_PROVIDER_BUS_NEARBY_CONTRACT.md
  OBAKit/  (634)
  OBAKitCore/  (172)
  OBAKitCoreiOS/  (24)
  OBAKitTests/  (507)
  OBAKitUITests/  (4)
  OBAKitWatch/  (30)
  OBAWidget/  (30)
  PROVIDER_CAPABILITY_MATRIX.csv
  README.markdown
  RELEASE_READINESS.md
  ROUTE_PARITY_AFTER.md
  STOP_CATALOG_SOURCE_DECISION.md
  TEST_EVIDENCE.md
  UPSTREAM_TOUCHPOINTS.md
  WatchApp/  (15)
  WebResources/  (1)
  docs/  (94)
  fastlane/  (2)
  reports/  (8)
  scripts/  (16)
  tools/  (1)
```

### התפלגות נתיבים (feature/israel-local-catalog-smart-map-provider-architecture)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בדיקות | 529 | `IsraelMOT/Tests/DTO/MOTDTODecodingTests.swift` · `IsraelMOT/Tests/DTO/MOTGetRoutesEncodingTests.swift` |
| מימוש | 329 | `Apps/KiedyBus/AppDelegate.h` · `Apps/KiedyBus/AppDelegate.m` |
| מסכים וממשק | 299 | `Apps/KiedyBus/Base.lproj/LaunchScreen.storyboard` · `Apps/OneBusAway/Base.lproj/LaunchScreen.storyboard` |
| משאבים ונכסים | 287 | `.claude/settings.json` · `.claude/skills/.gitkeep` |
| תיעוד | 135 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| מודלים וחוזים | 101 | `IsraelMOT/Contracts/Identifiers.swift` · `IsraelMOT/Contracts/MOTFeatureCapabilities.swift` |
| שירותים וליבה | 60 | `Apps/OneBusAway/gpx_files/capitolhill.gpx` · `Apps/Shared/CommonClient/OBARootInterfaceLauncher.h` |
| בנייה וכלים | 29 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/onebusaway-ios/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
