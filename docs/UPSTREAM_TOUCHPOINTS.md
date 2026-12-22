# Upstream touchpoints — bounded recovery inventory

**Pinned source:** `aaff0fe72b6354134625ba8ca75e4db552ffdb92`
**Tree:** `a51abb228e65e5a6532aba0afa44bb5f9325a230`
**Comparison used for recent recovery:** `a1c6ccb7db8452ed872a74156a694ee47395f0bd` → `aaff0fe72b6354134625ba8ca75e4db552ffdb92`. This is not a fresh comparison against a pinned upstream main/common base.

This inventory records existing host/shared seams reviewed during the recovery, and the approved changes that invalidate the old nine-file/12-file 'all upstream modifications' claim. It is intentionally bounded: full historical extraction acceptance remains [task1219913255014056](https://app.asana.com/0/0/1219913255014056/f). The [extraction map](israel-extraction/EXTRACTION_MAP.md) distinguishes implemented destinations from plans; the [acceptance audit](israel-extraction/2026-12-13-acceptance-audit.md) binds every result to its actual source.

## Reviewed host/shared seams

| Path / symbol | Current responsibility and scope | Evidence / remaining gate |
|---|---|---|
|`OBAKitCore/Orchestration/CoreApplication.swift.dataLoader(for:)`, `refreshRESTAPIService()` |Generic overridable loader seam; default returns `config.dataLoader`, refreshed with the active region. No direct MOT type is needed at the Core call site. |Bounded source observation; not a complete upstream semantic-equivalence proof. |
|`OBAKit/Orchestration/Application.swift.dataLoader(for:)` and initialization |Delegates to `IsraelAppServices` with generic fallback; proactively configures Israel composition/lifecycle services. Initialization itself is an app-level hook, while loader routing checks region/provider. |A1 bootstrap3; physical service lifecycle remains open. |
|`Apps/OneBusAway/AppDelegate.swift` /`APNsEntitlement` |Israel remote-push creation is guarded by actual entitlement availability; local notifications are separate. The simulator path returns false. |Unsigned physical runtime not yet accepted. |
|`OBAKitCore/Location/Regions/RegionsService.swift` |Persisted region972 configuration/migration seam. Do not describe this as all original region code being untouched. |A1 bootstrap/registry tests are partial; upgrade-over-old-install gate open. |
|`OBAKit/ViewModels/RoutePickerViewModel.swift` |Generic host retains search/loading/error/retry/generation state and delegates Israel query work to dedicated services. |A1 RoutePicker22; complete live query-sequence/device acceptance open. |
|`OBAKit/Sheet/Content/RoutePicker/RoutePickerView.swift`; `OBAKit/Trip/RoutePickerViewController.swift` |SwiftUI/UIKit route-picker controls and truthful loading/error/empty ordering. Dedicated filter-bar destination is not implemented. |A1 related model/UI evidence; no complete extraction claim. |
|`OBAKit/Mapping/Layers/IsraelNearbyRoutesMapLayer.swift` |Existing UIKit regional layer, with retained viewport repository and suppression when a selected-route session owns the feed. |A1 viewport9/selectedUIKit8; actual pan/zoom/render budgets open. |
|`OBAKit/Mapping/MapViewController.swift`; `MapRegionManager.swift` |UIKit selected-route session/feed ownership, panel switching and geometry guards. These remain in host map files. |A1 selectedUIKit8; physical/iPad gate open. |
|`OBAKit/Sheet/Root/MapSearchDisplayModel.swift`; `MapPanelRootView.swift`; `MapPanelLayersModel.swift` |Selected/ambient display state and SwiftUI rendering remain host responsibilities. Valid-empty/null geometry clears a pending camera target without fabricating coordinates. |A1 MapSearch12; later app gate remains separate. |
|`OBAKit/Sheet/Content/Search/RouteStopsSheetView.swift`; `OBAKit/Routes/RouteStopsViewController.swift` |Loading/unresolved/valid-empty distinctions, alert notice and ordered timeline/standard list selection. Existing stop-details navigation is retained. |A1 presentation3; later alert UI/new positive tap cases NOT_RUN. |
|`OBAKit/Sheet/Content/Stop/Details/StopDetailsSheetView.swift` |Timeline navigation and header chip focus are separate paths. The local disconnected header `StopMapFocus` is intentional per the original plan. |Not a new bug or a graph-task blocker. |
|`OBAKit/Stops/StopPage/Departures/GroupedListView.swift`; `DepartureRowView.swift`; `OBAKit/Trip/TripPage/TripCardView.swift`; `OBAKit/Trip/RouteDirectionLabelResolver.swift` |Use the shared Israeli title/formatter when `isIsraelContext` is true; preserve the explicit generic headsign fallback otherwise. |A1 direction6; device RTL/VoiceOver/Dynamic Type open. |
|`OBAWidget/Provider/WidgetDataProvider.swift`; `OBAWidget/Views/WidgetRowView.swift` |972/MOT uses shared widget adapter, non972 uses standalone OBA REST; unsuccessful bookmark data is distinct from successful empty. |Historical cfece actual-decoder widget fixture; physical widget and current linker gates open. |
|`OBAWidget/Widgets/TripLiveActivity.swift`; `OBAKitCore/iOS/LiveActivities/TripActivityPresenter.swift` |MOT-only missing-arrival text/accessibility remains honest even if route/headsign exists. Generic presentation is separately scoped. |A1 Presenter17; installed Activity/Dynamic Island/VoiceOver open. |
|`OBAKitCore/iOS/LiveActivities/TripAttributes.swift.upcomingArrivals(now:)` |**Shared approved correction:** keep documented60s grace; remove undocumented300s expired fallback. This is not restricted to972. Wire format/activity duration are not changed by that correction. |A1 ContentState5 and preserved existing assertions. Do not label this approved behavior correction as a new defect or claim global semantics are unchanged. |
|`OBAKitCore/Models/REST/StopsForRoute.swift` |Computed unresolved-reference flag plus optional service-alert status. Existing ordered-ID/compactMap/serialization contracts were preserved for the flag; missing references are not zero stops. |Flag covered by earlier presentation cases; later alert status app cases NOT_RUN. |
|`OBAKitCore/Models/REST/StopArrivals.swift`; `OBAKitCore/Models/REST/References/ServiceAlert.swift`; `OBAKitCore/Models/REST/ServiceAlertDataStatus.swift` |Optional alert metadata/status are shared additions. Existing source that omits metadata retains its default path; the additions must still be counted as model changes. |Source review; aaff app native0tests, not a model regression PASS. |
|`OBAKit/ServiceAlerts/ServiceAlertPresentation.swift`; `OBAKit/Stops/StopPage/ServiceAlertsSection.swift` |Shared presentation uses optional MOT alert notices/metadata and preserves unknown/partial versus explicit-empty. |New app cases NOT_RUN; no live-alert acceptance. |
|`OBAKit/Stops/StopPage/Shared/StopDeparturesBuilder.swift`; `StopDeparturesSections.swift` |Carry alert-status context into existing departure presentation. |New source, app gate pending. |
|`OBAKit/ViewModels/MapViewModel/WeatherDisplay.swift`; `OBAKit/Sheet/Root/WeatherDetailPopup.swift` |Current weather host integration remains; the proposed IsraelWeatherPresentation file is absent. |No new extraction/device claim. |
|`OBAKit/Strings/en.lproj/Localizable.strings`; `he.lproj/Localizable.strings` |New provider runtime/options and alert notice copy. Existing core strings also contain the earlier MOT Activity unavailable message. |String presence is not RTL/VoiceOver acceptance. |
|`OBAKitUITests/IsraelTransitRepairUITests.swift` |Three honest fixture cases replace weak smoke labels; existing109options fixes and19other methods preserved. |the independent validator source CLEAR; all new cases NOT_RUN due to the link failure. |

Paths abbreviated after a semicolon are in the preceding stated directory. The [non-regression report](israel-extraction/UPSTREAM_NONREGRESSION.md) defines the actual regional predicates and the shared exceptions.

## Build and dependency seams are also part of the review

`Apps/Shared/app_shared.yml`, `Apps/OneBusAway/Package.resolved`, `Apps/KiedyBus/Package.resolved` and `.github/workflows/israel-ios-ci.yml` changed between A1 and aaff. They carry the tested SDK pin and exact test selectors, not proof that every consuming target links. The source pins SDK`1305cbffa250fb36d35c36ed440e74fdeb8cda35`; its producer tests passed, while aaff's widget link failed. the source maintainer owns the isolated link-boundary repair; the independent validator reviews and validates it. This documentation change edits none of those files.

The runtime provider, HTTP client, catalog status, MOT DTOs, alert/fare mappers and planner options live under `OBAKit/IsraelMOT`; their module membership and host calls remain relevant to extraction even when the files are region-named. No statement here treats a folder name as proof of isolation.

## What this inventory does not certify

The original task still requires a complete pinned upstream/main/common-base delta with baseline/current ranges, final extraction destinations and behavioral evidence. No fresh `merge-tree` or full historical diff was performed here. The October claim of zero code conflicts was tied to an old mutable-ref comparison and cannot be promoted to aaff. All required physical, unsigned-install, live-provider and current release gates remain open.
