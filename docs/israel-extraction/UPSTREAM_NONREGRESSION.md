# Non-Israel behavior — scoped source review and evidence limits

**Source snapshot:** `aaff0fe72b6354134625ba8ca75e4db552ffdb92` (tree`a51abb228e65e5a6532aba0afa44bb5f9325a230`).
**Purpose:** document actual routing predicates and approved shared changes. This is not a blanket zero-regression, zero-cost or mergeability certificate.

## Regional routing that exists in source

| Seam | Actual predicate / fallback at the snapshot | What the source observation establishes |
|---|---|---|
|`CoreApplication.dataLoader(for:)` →`Application.dataLoader(for:)` →`IsraelProviderBootstrap.dataLoader(for:fallbackLoader:)` |The Core default returns `config.dataLoader`. The Israel bootstrap first requires region972 and then the selected MOT provider; otherwise it returns the supplied fallback. The DEBUG/simulator fixture is opt-in inside that region/provider path. |Non972 requests use the supplied generic loader at this seam. It does not prove every generic app behavior or physical request is unchanged. |
|`WidgetDataProvider.load` |Region972 checks the saved provider and uses `IsraelWidgetArrivalsClient` only for MOT; it does not silently send OBA paths to the972 MOT base URL. Non972 constructs `RESTAPIService.standalone` and `BookmarkArrivalsLoader`. |Explicit generic widget data path remains. Current widget linkage and installed App Group/timeline behavior still need their own gates. |
|`TransitProviderSelectionStore` /resolver |Stored providers are checked against known/enabled configuration. Selection configuration is separate from runtime health; temporary failure does not delete preference, disable selection or auto-switch provider. |Valid native/non-Israel configuration is preserved by the scoped resolution contract. New runtime publisher/out-of-order cases at aaff have not executed. |
|`IsraelProviderBootstrap.isIsraelContext(routeID:stopID:)` |Returns true for a `mot:` route/stop identifier, or for the persisted current-region identifier972; otherwise false. |Direction-title/timeline presentation uses this actual predicate. A non-MOT ID with a non972 persisted context takes the generic fallback; this is not a universal proof against stale context in every lifecycle. |
|MOT-only missing-arrival presentation |`TripActivityPresenter`/`TripLiveActivity` select the MOT unavailable message and accessibility content for the MOT activity path. |Missing trustworthy MOT time is not narrated as zero; pre-A1 source is covered by Presenter17. Physical speech/lifecycle remains unverified. |

`IsraelAppServices.configure` is called at app initialization. It publishes widget selection and configures the lifecycle service proactively. Do not misdescribe the entire initialization hook as executed only inside a972 branch; the data-routing decisions above are the guarded seams.

## Shared changes are explicitly acknowledged

The recovery intentionally changes some shared behavior/model code. These approved changes do not become newly discovered defects merely because they are not region-guarded, and they prevent an honest claim that every non-Israel code path is byte-for-byte or semantically unchanged.

1. `OBAKitCoreiOS/LiveActivities/TripAttributes.swift.upcomingArrivals(now:)` retains arrivals at or after`now-60s`. The old undocumented300-second fallback could select an expired trip and was removed by the integration owner's explicit product decision in`721a4dc5ac366458ffbd16f2289016264a4a5cbf`. The existing-120s assertion was preserved; four boundary/expired/future cases were added. The wire contract and Activity duration were not changed by this correction. A1 ContentState5 passed.
2. `OBAKitCore/Models/REST/StopsForRoute.swift` adds a read-only completeness flag. Empty stopIDs can be a valid empty response; missing or partial references remain unavailable. The flag does not rewrite IDs, compactMap behavior or serialization. Host empty/error presentation and null-camera handling use this truthfulness distinction; they are not limited to a fabricated 'zero stops' fallback.
3. Shared REST alert models add optional `ServiceAlertDataStatus`/metadata to `StopArrivals`, `StopsForRoute` and `ServiceAlert`. The prior omitted/default path remains part of the source contract, but the additions and shared alert presentation need exact new regression evidence. They are not covered by the earlier A1 PASS simply because the API is additive.
4. Host route-picker loading/error/retry ordering and stale-result guards are shared presentation/state corrections. Generic picker behavior still requires the relevant regression assertions; extracted Israel query helpers do not imply the host contains no regional work.
5. The OTPKit fork adds optional fare/alert models and planner UI hooks with preserved default arguments. SDK producer success is separate from consumer target linkage; aaff exposes a real widget link boundary problem that is already assigned for repair.

## What has actually executed

[A1 run49044586925](https://github.com/davidpovarsky/onebusaway-ios/actions/runs/49044586925), source`a1c6ccb7db8452ed872a74156a694ee47395f0bd`, passed277/277 logical units and378/378 invocations in30selected suites. Relevant counts include bootstrap3, registry6, direction6, viewport9, selectedUIKit8, route-stops3, map-search12, route-picker22, ActivityPresenter17, ContentState5, LocalActivity6, BackgroundTracking3 and TripIdentity5. UI was7PASS/2FAIL, and the overall run failed with archive/IPA skipped. These are scoped simulator facts, not full non-Israel or device acceptance.

Historical widget source`cfece88c7283e960f08437ef33c84d5213cabebf` has an actual-decoder fixture/native receipt (272/272, no skips) in [task1219913294621917](https://app.asana.com/0/0/1219913294621917/f) story1221398320275206. A1's three `IsraelArrivalLoadAndCacheTests` cover cache expiry and line truncation, not an equivalent widget client test; the receipts must not be conflated.

[Aaff run49054884834](https://github.com/davidpovarsky/onebusaway-ios/actions/runs/49054884834) ended at02:29:13 on13December2026 with widget linker failure, **zero tests executed**, UI/archive skipped. New runtime/alerts/fares/stronger UI assertions remain **NOT_RUN**. Independent source review is not relabeled as a compile or native PASS.

SDK`1305cbffa250fb36d35c36ed440e74fdeb8cda35` separately passed285/285 producer tests and strict lint. It is not evidence that the widget linked, or that the generic app has no regressions.

## Historical merge result is not a current gate

The previous October27 report recorded `git merge-tree origin/main HEAD` exiting1, with conflicts in `AGENTS.md` and `docs/ai-team/TEAM.md`, and claimed no application-code conflicts in that particular comparison. Its branch was`fix/israel-extraction-and-repair-20261027`; the extraction map listed base`b81d86928295d4510374573868c388b57f78aab5`. The report did not bind both mutable comparison refs to immutable hashes.

That historical output is preserved in Git at the source snapshot. It was **not rerun** in this documentation change and does not establish current mergeability, trivial conflict resolution or any permission to merge. A future integrator must record exact compared SHAs and the actual result for the required gate.

## Remaining acceptance

Keep the full historical upstream/common-base touchpoint inventory, remaining planned extraction, exact final candidate native gates, non-Israel representative behavior, unsigned APNs path and physical iPad/RTL/widget/Activity acceptance open. The intentional gray SwiftUI header chips are outside the graph task's timeline-navigation acceptance and are not added as a product defect. [The22-task audit](2026-12-13-acceptance-audit.md) records each actual remaining requirement and its owner.
