# OneBusAway · תחבורה ציבורית

<!-- code-atlas-live-sync-20261221 -->
## קטלוג חי לענף הנוכחי (`development/hila-v5-native-sequence-20261214`)

- **מאגר:** `davidpovarsky/onebusaway-ios` · **ענף:** `development/hila-v5-native-sequence-20261214` · **בסיס מסונכרן:** `0aa81458530d` · **תאריך סנכרון:** `2026-12-21`
- **סה״כ נתיבים במעקב (אחרי ניקיון):** `1,846` · **תיקיות קוד:** `271`
- **קבצי הקטלוג החי:** [תיקיות מימוש](.github/code-atlas/current/MODULES.md) · [עץ מלא](.github/code-atlas/current/TREE.txt) · [מפתח נתיבים](.github/code-atlas/current/paths.tsv) · [הצהרות קוד](.github/code-atlas/current/symbols.tsv)
- **כללי נקיות וראיות:** [`EVIDENCE_ARCHIVE.md`](EVIDENCE_ARCHIVE.md) · [`.github/workflows/evidence-hygiene-guard.yml`](.github/workflows/evidence-hygiene-guard.yml)

### עץ ברמה העליונה (development/hila-v5-native-sequence-20261214)

```text
  .agents/  (16)
  .claude/  (2)
  .codex/  (7)
  .gitattributes
  .github/  (6)
  .gitignore
  .ruby-gemset
  .ruby-version
  .swiftlint.yml
  .swiftpm/  (1)
  AGENTS.md
  Apps/  (117)
  CLAUDE.md
  CODE_ATLAS.md
  EVIDENCE_ARCHIVE.md
  GEMINI.md
  Gemfile
  Gemfile.lock
  IMPLEMENTATION_EXECUTION_LOG.md
  ISRAEL_FINAL_REPAIR_ACCEPTANCE.md
  ISRAEL_MAP_ZOOM_CRASH_REPRODUCTION.md
  IsraelMOT/  (92)
  LICENSE
  MAP_ENDPOINT_DECISION.md
  NEXT_PROVIDER_BUS_NEARBY_CONTRACT.md
  OBAKit/  (654)
  OBAKitCore/  (174)
  OBAKitCoreiOS/  (24)
  OBAKitTests/  (514)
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
  docs/  (98)
  fastlane/  (2)
  reports/  (8)
  scripts/  (23)
  tools/  (1)
```

### התפלגות נתיבים (development/hila-v5-native-sequence-20261214)

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בדיקות | 550 | `IsraelMOT/Tests/DTO/MOTDTODecodingTests.swift` · `IsraelMOT/Tests/DTO/MOTGetRoutesEncodingTests.swift` |
| מימוש | 356 | `Apps/KiedyBus/AppDelegate.h` · `Apps/KiedyBus/AppDelegate.m` |
| מסכים וממשק | 305 | `Apps/KiedyBus/Base.lproj/LaunchScreen.storyboard` · `Apps/OneBusAway/Base.lproj/LaunchScreen.storyboard` |
| משאבים ונכסים | 289 | `.claude/settings.json` · `.claude/skills/.gitkeep` |
| תיעוד | 141 | `.agents/agents/dana.md` · `.agents/agents/eitan.md` |
| מודלים וחוזים | 104 | `IsraelMOT/Contracts/Identifiers.swift` · `IsraelMOT/Contracts/MOTFeatureCapabilities.swift` |
| שירותים וליבה | 70 | `Apps/OneBusAway/gpx_files/capitolhill.gpx` · `Apps/Shared/CommonClient/OBARootInterfaceLauncher.h` |
| בנייה וכלים | 31 | `.codex/agents/dana.toml` · `.codex/agents/eitan.toml` |
<!-- /code-atlas-live-sync-20261221 -->

[תיקיות מימוש](.github/code-atlas/MODULES.md) · [עץ מלא](.github/code-atlas/TREE.txt) · [מפתח נתיבים](.github/code-atlas/paths.tsv) · [הצהרות נבחרות](.github/code-atlas/symbols.tsv)

**בחירת גרסה** · המדריך להלן מתייחס לענף ברירת המחדל `main`. לפני עריכה השוו את ענף העבודה ואת מזהה הגרסה. המפה מתעדת את מבנה הפרויקט ואינה מעניקה הרשאות כתיבה.

**davidpovarsky/onebusaway-ios** · [עץ הגרסה](https://github.com/davidpovarsky/onebusaway-ios/tree/1e6d5e44300ff2efc95edaed23053ca158a789f7/) · 1,674 נתיבים

`main` · `1e6d5e44300ff2efc95edaed23053ca158a789f7`

מקור ההשוואה — [OneBusAway/onebusaway-ios](https://github.com/OneBusAway/onebusaway-ios/tree/9e3246d3a34204dc86fbb830480b460b664bfd58) · 9e3246d3a34204dc86fbb830480b460b664bfd58

## משימה לדוגמה · הצגת פרט נוסף בהגעה לתחנה

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| קליטת נתונים | [`OBAKitCore/Network`](https://github.com/davidpovarsky/onebusaway-ios/tree/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Network) | [`OBAKitCore/Network/URLDataLoader.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Network/URLDataLoader.swift) [URLDataLoader](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Network/URLDataLoader.swift#L12) | זהה למקור |
| מודלים | [`OBAKitCore/Models`](https://github.com/davidpovarsky/onebusaway-ios/tree/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Models) | [`OBAKitCore/Models/Region.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Models/Region.swift) [Region](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Models/Region.swift#L18) | נתיב משותף שהשתנה |
| שורת הגעה | [`OBAKit/Stops/StopArrivalView.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Stops/StopArrivalView.swift) | ↩ [StopArrivalView](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Stops/StopArrivalView.swift#L50) | נתיב משותף שהשתנה |
| מסך תחנה | [`OBAKit/Stops/StopViewController.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Stops/StopViewController.swift) | ↩ [StopViewController](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Stops/StopViewController.swift#L25) | ללא התאמה במקור |
| בדיקות מודלים | [`OBAKitTests/Modeling`](https://github.com/davidpovarsky/onebusaway-ios/tree/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitTests/Modeling) | [`OBAKitTests/Modeling/StopDistanceTests.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitTests/Modeling/StopDistanceTests.swift) [StopDistanceTests](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitTests/Modeling/StopDistanceTests.swift#L16) | נתיב משותף שהשתנה |

בדקו שעת אמת מול לוח מתוכנן ונתון חסר. בקר התחנה מכיל קוד מקור מקורי. את ההתאמה הישראלית בצעו בשכבה המקומית אחרי בירור מקור השורות.

## איפה משלבים שינוי

| תפקיד | מקום בעץ | דוגמה או הצהרה | השוואת הדוגמה |
|---|---|---|---|
| תחנות בסביבה | [`OBAKit/Stops/NearbyStopsViewModel.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Stops/NearbyStopsViewModel.swift) | ↩ [NearbyStopsViewModel](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Stops/NearbyStopsViewModel.swift#L15) | נתיב משותף שהשתנה |
| מפה | [`OBAKit/Mapping`](https://github.com/davidpovarsky/onebusaway-ios/tree/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Mapping) | [`OBAKit/Mapping/MapStatusView.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Mapping/MapStatusView.swift) [MapStatusView](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Mapping/MapStatusView.swift#L18) | נתיב משותף שהשתנה |
| רכיבים | [`OBAKit/Controls`](https://github.com/davidpovarsky/onebusaway-ios/tree/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Controls) | [`OBAKit/Controls/StackedTitleView.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Controls/StackedTitleView.swift) [StackedTitleView](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Controls/StackedTitleView.swift#L13) | זהה למקור |
| ווידג׳ט | [`OBAWidget`](https://github.com/davidpovarsky/onebusaway-ios/tree/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAWidget) | [`OBAWidget/Views/WidgetRowView.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAWidget/Views/WidgetRowView.swift) [WidgetRowView](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAWidget/Views/WidgetRowView.swift#L21) | נתיב משותף שהשתנה |
| מארח | [`Apps/OneBusAway`](https://github.com/davidpovarsky/onebusaway-ios/tree/1e6d5e44300ff2efc95edaed23053ca158a789f7/Apps/OneBusAway) | [`Apps/OneBusAway/AppDelegate.h`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/Apps/OneBusAway/AppDelegate.h)  | ללא התאמה במקור |

הטבלה מתארת סדר בדיקה מומלץ. הדוגמאות בתיקיות הן נקודות עיון. התאימו את השינוי למחלקה או לממשק הקיימים לאחר בדיקת הקריאות והבעלות.

## לפני כתיבה ובדיקות

1. בדקו את הענף ואת השינויים המקומיים. קראו את הוראות המאגר והוראות התיקיות החלות על הקובץ. [`AGENTS.md`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/AGENTS.md)
2. השוו את שורות היעד למקור ולהיסטוריה. שמרו את קוד המקור ואת החוזים הקיימים. הרחבה מקומית שייכת לשכבת הפורק. נתיב חדש או שונה אינו הוכחת בעלות.
3. ודאו שהקובץ נכלל ביעד, בחבילה או ברישום הנכון. אתרו את הוראות הבנייה במאגר ובצרכן.
4. התחילו בבדיקה הקרובה לפעולה, שחזרו את המקרה המקורי והוסיפו מקרה גבול. [`OBAKitTests/Modeling`](https://github.com/davidpovarsky/onebusaway-ios/tree/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitTests/Modeling) · [`OBAKitUITests/MainFlowUITests.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitUITests/MainFlowUITests.swift) · [`OBAKitUITests/OnboardingUITests.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitUITests/OnboardingUITests.swift) · [`OBAKitTests/NearbyTripMatcherTests.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitTests/NearbyTripMatcherTests.swift) · [`OBAKitTests/Tips/TipsTests.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitTests/Tips/TipsTests.swift)
5. ודאו שההפרש כולל רק את השינוי שלכם. תעדו גרסה, קבצים ובדיקות בפועל.

```sh
git status --short --branch
git rev-parse HEAD
git log -5 --oneline -- "OBAKitCore/Network"
git diff --check
```

## עץ ברמה העליונה

```text
  .agents/  (16)
  .claude/  (2)
  .codex/  (7)
  .github/  (3)
  .swiftpm/  (1)
  AGENTS.md
  Apps/  (116)
  OBAKit/  (630)
  OBAKitCore/  (171)
  OBAKitCoreiOS/  (24)
  OBAKitTests/  (507)
  OBAKitUITests/  (4)
  OBAKitWatch/  (29)
  OBAWidget/  (29)
  WatchApp/  (14)
  WebResources/  (1)
  docs/  (86)
  fastlane/  (2)
  scripts/  (19)
  tools/  (1)
```

## אינדקס לפי שמות ונתיבים

| סוג משוער | כמות | דוגמאות |
|---|---:|---|
| בנייה וכלים | 40 | [`Gemfile.lock`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/Gemfile.lock) · [`.swiftlint.yml`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/.swiftlint.yml) |
| בדיקות | 514 | [`OBAKitTests/Modeling/StopDistanceTests.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitTests/Modeling/StopDistanceTests.swift) · [`OBAKitTests/Modeling/TripShapeIDDecodingTests.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitTests/Modeling/TripShapeIDDecodingTests.swift) |
| מימוש נוסף | 245 | [`OBAWidget/OBAWidget-Bridging-Header.h`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAWidget/OBAWidget-Bridging-Header.h) · [`Apps/OneBusAway/AppDelegate.h`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/Apps/OneBusAway/AppDelegate.h) |
| מצב ובקרים | 114 | [`OBAKit/Stops/StopViewController.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Stops/StopViewController.swift) · [`OBAKit/Mapping/MapViewController.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Mapping/MapViewController.swift) |
| מודלים וחוזים | 82 | [`OBAKitCore/Models/Region.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Models/Region.swift) · [`OBAKitCore/Utilities/Types.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Utilities/Types.swift) |
| מסכים ותצוגה | 122 | [`OBAKit/Mapping/MapStatusView.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Mapping/MapStatusView.swift) · [`OBAKit/Stops/StopArrivalView.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Stops/StopArrivalView.swift) |
| ניווט ופעולות | 20 | [`OBAKit/ViewRouting/Router.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/ViewRouting/Router.swift) · [`OBAWidget/Main/OBAAppIntents.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAWidget/Main/OBAAppIntents.swift) |
| רכיבי ממשק | 75 | [`OBAKitCore/Theme/Theme.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Theme/Theme.swift) · [`OBAKit/Surveys/SurveyCell.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKit/Surveys/SurveyCell.swift) |
| אחסון ונתונים | 6 | [`OBAKitCore/Persistence/CachedStop.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Persistence/CachedStop.swift) · [`OBAKitCore/Persistence/StopCacheDatabase.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Persistence/StopCacheDatabase.swift) |
| שירותים וגישור | 39 | [`OBAKitCore/Network/URLDataLoader.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Network/URLDataLoader.swift) · [`OBAKitCore/Network/NetworkHelpers.swift`](https://github.com/davidpovarsky/onebusaway-ios/blob/1e6d5e44300ff2efc95edaed23053ca158a789f7/OBAKitCore/Network/NetworkHelpers.swift) |

העץ משקף את גרסת המקור שלפני הוספת המדריך. הסיווג האוטומטי הוא כלי איתור. סימוני ההצהרות נלקחו מסריקה טקסטואלית של קובצי מפתח לפי מזהה Git. היקף הבדיקות במדריך הוא המלצה בלבד.
