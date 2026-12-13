# OneBusAway Israel — upstream touchpoint index

**Source snapshot:** `aaff0fe72b6354134625ba8ca75e4db552ffdb92` (tree`a51abb228e65e5a6532aba0afa44bb5f9325a230`). This is a pinned source inventory, not a claim about a later integration HEAD.

The current bounded inventory is [docs/UPSTREAM_TOUCHPOINTS.md](docs/UPSTREAM_TOUCHPOINTS.md). Supporting documents distinguish [implemented and planned extraction](docs/israel-extraction/EXTRACTION_MAP.md), [non-Israel scope and remaining evidence](docs/israel-extraction/UPSTREAM_NONREGRESSION.md), and the [22-task acceptance audit](docs/israel-extraction/2026-12-13-acceptance-audit.md) ([JSON](docs/israel-extraction/2026-12-13-acceptance-audit.json)).

The former October inventory was historical and incomplete for this source. In particular, core REST models now carry optional alert status/metadata and a route-reference completeness flag; shared upcoming-arrival filtering contains an approved60-second grace correction; the widget972 data path and provider runtime registry are implemented. Those changes cannot be described as 'core models never modified' or '100% identical behavior in every non-Israel path'. The detailed report states the actual regional guard or shared scope of each reviewed seam.

The old document remains recoverable in Git at the pinned source. This correction does not certify a full diff against a currently pinned upstream/common base, complete every extraction, execute tests, prove mergeability or close physical/release gates. The incoming main`CODE_ATLAS` has its own explicit snapshot boundary and is unchanged by this six-document update.
