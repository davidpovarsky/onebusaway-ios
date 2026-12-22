# Israel extraction — implemented seams and remaining work

**Reviewed source:** `aaff0fe72b6354134625ba8ca75e4db552ffdb92`
**Tree:** `a51abb228e65e5a6532aba0afa44bb5f9325a230`
**Task:** [1219913255014056](https://app.asana.com/0/0/1219913255014056/f)

This replaces the October destination plan as a description of current source. A listed destination is not treated as implemented merely because it was proposed. File existence and the named seams below were checked at the exact source; source review is not native/device acceptance. The map is bounded to the recovery work and does not certify that every historical upstream modification has been extracted.

## Existing implementation

| Area | Existing paths at this source | Retained host responsibility / remaining extraction | Evidence boundary |
|---|---|---|---|
| Provider assembly |`OBAKit/IsraelMOT/Bootstrap/IsraelProviderBootstrap.swift`; `OBAKit/Israel/Bootstrap/IsraelAppServices.swift` |`OBAKit/Orchestration/Application.swift.dataLoader(for:)` delegates with the original loader as fallback. `CoreApplication.dataLoader(for:)` remains the generic seam. |A1 bootstrap3 passed; current runtime additions require a new exact app gate. |
| Provider selection/runtime |`OBAKit/IsraelMOT/Contracts/TransitProvider.swift`; `OBAKit/IsraelMOT/UI/MOTProviderSettingsView.swift`; `OBAKit/IsraelMOT/Core/HTTP/MOTHTTPClient.swift` |Selectable configuration is distinct from planner/scheduler/catalog runtime state. Updates arise from existing requests/catalog reads, not new probing. |7e2 source review; app native cases NOT_RUN at aaff. |
| Catalog state |`OBAKit/IsraelMOT/Core/Storage/IsraelStopCatalogRepository.swift` |Existing query/serialization retained; unknown/failure/real zero are distinguished. Registration does not eagerly read the catalog. |A1 catalog16 covers the earlier implementation, not later runtime publication. |
| Search |`OBAKit/IsraelMOT/Search/IsraelRouteSearchService.swift`; `OBAKit/IsraelMOT/Search/IsraelRouteQueryNormalizer.swift` |`OBAKit/ViewModels/RoutePickerViewModel.swift` still owns host search/loading/error/generation state. Both route-picker UI hosts retain presentation logic. Extraction is partial. |A1 RouteSearch5/RoutePicker22; full query-sequence and physical parity open. |
| Viewport repository |`OBAKit/Israel/Map/IsraelViewportRouteRepository.swift`; `OBAKit/Israel/Map/IsraelViewportSnapshot.swift` |These are in **OBAKit**, not `OBAKit/IsraelMOT/Map`. `OBAKit/Mapping/Layers/IsraelNearbyRoutesMapLayer.swift` remains the UIKit MapKit layer; SwiftUI display/root files retain drawing. |A1 viewport9; physical hysteresis/no-blink/budget gate open. |
| Selected-route feed |`OBAKit/Israel/Routes/IsraelSelectedRouteSession.swift`; `OBAKit/Israel/Routes/IsraelRouteVehicleFeed.swift` |These are in **OBAKit**, not `OBAKit/IsraelMOT/Routes`. `MapSearchDisplayModel`, `MapViewController`, `MapRegionManager` and the ambient layer retain host ownership/presentation hooks. |A1 selectedUIKit8/mapping9; real route progression open. |
| Direction titles |`OBAKit/IsraelMOT/Presentation/IsraelRouteDirectionFormatter.swift`; `OBAKit/Israel/Stops/IsraelRouteDirectionTitleView.swift` |Grouped/chronological/trip cards select the shared title through `isIsraelContext`; generic headsign fallback remains in the host. `OBAKit/Trip/RouteDirectionLabelResolver.swift` remains a host-facing wrapper. |A1 direction6; RTL/VoiceOver/Dynamic Type on device open. |
| Route timeline |`OBAKit/Israel/Routes/IsraelRouteStopsTimelineView.swift` |`RouteStopsSheetView` and `RouteStopsViewController` still own presentation/error state and existing stop navigation. `StopsForRoute.hasCompleteStopReferences` supports completeness without changing compactMap/serialization. |A1 presentation3/map12; new positive UI tap case NOT_RUN. |
| Activity lifecycle |`OBAKit/Israel/LiveActivities/IsraelActivityLifecycleService.swift`; `OBAKit/LiveActivities/IsraelLocalLiveActivityCoordinator.swift`; `OBAKit/Location/IsraelTripBackgroundTrackingCoordinator.swift` |`IsraelAppServices.configure` initializes the lifecycle service. Local/background coordinators remain at the listed paths, not a new separate background-refresh destination. |A1 Local6/Background3, plus Presenter17/ContentState5. Physical lifecycle open. |
| Widget bridge |`OBAKit/IsraelMOT/SharedWidget/IsraelWidgetArrivalsClient.swift` |`OBAWidget/Provider/WidgetDataProvider.swift` uses the MOT client only for972/MOT selection and retains the non972 REST path. Shared-target boundaries still require actual linking. |Historical cfece widget fixture/native acceptance; aaff has a real widget linker failure and0tests. |
| Planner/options/fares |`OBAKit/IsraelMOT/OTPAdapter/MOTTripPlanningAPIService.swift`; `MOTPlannerOptions.swift`; `MOTPlannerOptionsStore.swift`; `MOTPlannerOptionsView.swift`; `MOTFareMapper.swift` |Generic planner host/SDK integration remains; UI/DTO defaults must be preserved outside MOT. Optional SDK fare/alert models are not proof of a particular live response. |A1 earlier planner25/store3; SDK1305 producer285; later app linkage/native gate open. |
| Service alerts |`OBAKit/IsraelMOT/OBAAdapter/MOTServiceAlertMapper.swift`; `MOTCompatibilityDataLoader.swift`; `OBACompatibilityBridge.swift`; scheduler/planner DTOs |Generic REST models and OBAKit alert presentation contain optional metadata/status. The planner aggregate currently crosses an extension link boundary that the source maintainer is repairing separately. |New app tests NOT_RUN; no live-alert acceptance. |
| Weather |`OBAKit/IsraelMOT/Weather/MOTLocationWeatherService.swift`; `OBAKit/ViewModels/MapViewModel/WeatherDisplay.swift`; `OBAKit/Sheet/Root/WeatherDetailPopup.swift` |There is no `IsraelWeatherPresentation.swift` at this snapshot. Existing presentation remains in the host. |A1 MOTLocationWeather2; no new weather/device claim in this audit. |

Paths sharing a prefix in a row are names within that stated directory; see the [touchpoint inventory](../UPSTREAM_TOUCHPOINTS.md) for host paths and scope.

## Proposed destinations that do not exist at the snapshot

| Earlier proposed name | Current fact / unresolved design work |
|---|---|
|`OBAKit/Israel/Search/IsraelRouteFilterBarView.swift` |No file with this name. Route-picker hosts still own their controls. |
|`OBAKit/IsraelMOT/Map/IsraelViewportRetentionPolicy.swift` |No separate file with this name. Retention exists in the OBAKit repository/layer code. |
|`OBAKit/Israel/Map/IsraelMapSwiftUIOverlay.swift` |No file with this name. `MapPanelRootView`/related overlays retain presentation. |
|`OBAKit/Israel/Map/IsraelMapAnnotationViews.swift` |No file with this name. Existing annotations/vehicle views remain in current host files. |
|`IsraelActivityBackgroundRefreshService.swift` |No file with this name. The existing location/background coordinator is still used. |
|`OBAKit/Israel/Weather/IsraelWeatherPresentation.swift` |No file with this name. Weather display/popup hosts remain. |

These are planned destinations, not automatically six missing product features or six authorized refactors. Extract only when the assigned change can preserve the existing contracts and has meaningful review/verification. This documentation commit does not create those classes.

## Acceptance still required for the extraction task

The original task requires a pinned upstream/main/common-base comparison with every modified upstream file, baseline/current ranges, the destination/hook and evidence of non-Israel behavior. The reviewed seams here improve the inventory but do not supply that complete historical delta. Current upstream mergeability was not run. Native build, targeted non-Israel regressions and physical iPad evidence must remain separately attributable to their exact source. The [22-task audit](2026-12-13-acceptance-audit.md) and [non-regression report](UPSTREAM_NONREGRESSION.md) retain those limits.
