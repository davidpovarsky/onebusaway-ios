# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `fix/activity-widget-20261211` |
| Parent commit | `cfece88c7283e960f08437ef33c84d5213cabebf` |
| Files offloaded | 23 (1,132,982 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/onebusaway-ios/fix__activity-widget-20261211/evidence-delta.tar.zst` |
| Archive SHA256 | `4e5f25d60de67d5b60f37b1cb0858ef102ad6089f6b79c3887c6ec7bb8e3ae45` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/onebusaway-ios/fix__activity-widget-20261211/MANIFEST.tsv` |

Restore any offloaded file: `git checkout cfece88c7283e960f08437ef33c84d5213cabebf -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/onebusaway-ios/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
