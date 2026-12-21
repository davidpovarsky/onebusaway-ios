# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Offload date | 2026-12-15 |
| Branch | `development/hila-v5-native-sequence-20261214` |
| Last commit that still contained the offloaded files | `b3844271b77fd421e84688d951456a897f8043cf` |
| Files offloaded | 25 (1,689,187 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261215/onebusaway-ios/development__hila-v5-native-sequence-20261214/evidence.tar.zst` |
| Archive SHA256 | `3f6072b88820d17b5ae3917343ddb7ae808d2bc59eb4c5f1b60b3cfaa1d412b1` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261215/onebusaway-ios/development__hila-v5-native-sequence-20261214/MANIFEST.tsv` |

Restore a file: `git checkout b3844271b77fd421e84688d951456a897f8043cf -- <path>` (history is unchanged), or extract the archive.

Files that are referenced by code, scripts, CI workflows, Xcode/SPM manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project were kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/<repo>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` enforce this.

`CODE_ATLAS.md` maps describe their recorded reference versions; offloaded evidence paths listed there
are available at the commit above.

<!-- hygiene-guard-v2-20261221 -->
Guard upgraded on `2026-12-21`: `.github/workflows/evidence-hygiene-guard.yml` now enforces cleanliness on both `pull_request` and `push` (blocking new evidence/logs, `* (2).*` duplicates, and new top-level case collisions).
