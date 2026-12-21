# onebusaway-ios · מפת קוד וקטלוג מאגר

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`fix/israel-extraction-and-repair-20261027`)

- **מאגר:** `davidpovarsky/onebusaway-ios` · **ענף:** `fix/israel-extraction-and-repair-20261027` · **בסיס מסונכרן:** `818f233f7b0f` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `1,814` · **תיקיות קוד:** `266`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (fix/israel-extraction-and-repair-20261027)

```text
  .agents/  (16)
  .claude/  (2)
  .codex/  (7)
  .gitattributes
  .github/  (5)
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
  ISRAEL_FINAL_REPAIR_ACCEPTANCE.md
  ISRAEL_MAP_ZOOM_CRASH_REPRODUCTION.md
  IsraelMOT/  (81)
  LICENSE
  MAP_ENDPOINT_DECISION.md
  NEXT_PROVIDER_BUS_NEARBY_CONTRACT.md
  OBAKit/  (649)
  OBAKitCore/  (172)
  OBAKitCoreiOS/  (24)
  OBAKitTests/  (511)
  OBAKitUITests/  (6)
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
  scripts/  (18)
  tools/  (1)
```

### התפלגות נתיבים (fix/israel-extraction-and-repair-20261027)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בדיקות | 544 | `IsraelMOT/Tests/DTO/MOTDTODecodingTests.swift` · `IsraelMOT/Tests/DTO/MOTGetRoutesEncodingTests.swift` |
| מימוש | 345 | `Apps/KiedyBus/AppDelegate.h` · `Apps/KiedyBus/AppDelegate.m` |
| מסכים וממשק | 303 | `Apps/KiedyBus/Base.lproj/LaunchScreen.storyboard` · `Apps/OneBusAway/Base.lproj/LaunchScreen.storyboard` |
| משאבים ונכסים | 288 | `.claude/settings.json` · `.claude/skills/.gitkeep` |
| תיעוד | 137 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| מודלים וחוזים | 102 | `IsraelMOT/Contracts/Identifiers.swift` · `IsraelMOT/Contracts/MOTFeatureCapabilities.swift` |
| שירותים וליבה | 65 | `Apps/OneBusAway/gpx_files/capitolhill.gpx` · `Apps/Shared/CommonClient/OBARootInterfaceLauncher.h` |
| בנייה וכלים | 30 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים (`git status --short --branch` ו־`git rev-parse HEAD`).
2. קראו את `AGENTS.md` / `CLAUDE.md` ואת `EVIDENCE_ARCHIVE.md` לפני הוספת קבצים.
3. שמרו על הפרדת Upstream/Downstream; אל תשמרו ראיות, לוגים או `.xcresult` בתוך המאגר (שמרו תחת `/mnt/development/projects/agent-evidence/onebusaway-ios/` או `.reports/`).
4. ודאו שכל קובץ קוד חדש רשום ב־`Package.swift` / `.xcodeproj` / מניפסט הבנייה המתאים.
