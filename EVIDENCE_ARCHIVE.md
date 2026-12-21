# Evidence archive

This repository holds product code, tests and real documentation only.
Agent evidence, validation captures, QA run outputs and logs are stored outside the code repository.

| | |
|---|---|
| Enforcement date | 2026-12-21 |
| Branch | `main` |
| Parent commit | `45eab297f5bff80b34f1ffa60650bf8dbec0aa83` |
| Files offloaded | 2 (17,288 bytes) |
| Server archive | `/mnt/development/projects/agent-evidence/repo-offload-20261221/onebusaway-ios/main/evidence-delta.tar.zst` |
| Archive SHA256 | `eb7b3c06eb60a52a648f8ade80eb92c20ea727fcc3afa984c644df53e1392ba4` |
| Manifest | `/mnt/development/projects/agent-evidence/repo-offload-20261221/onebusaway-ios/main/MANIFEST.tsv` |

Restore any offloaded file: `git checkout 45eab297f5bff80b34f1ffa60650bf8dbec0aa83 -- <path>` (history is unchanged), or extract the archive.

Files referenced by code, scripts, CI workflows, Xcode/SPM/build manifests or agent instructions,
team docs (`ai-team`), license/provenance files, top-level guides and every path that exists in the
upstream project are kept in place.

New evidence and logs: write them to `/mnt/development/projects/agent-evidence/onebusaway-ios/<task>/` or to the
untracked `.reports/` folder of your worktree, and reference them from Asana by path and SHA256.
`.gitignore` and `.github/workflows/evidence-hygiene-guard.yml` (on both `pull_request` and `push`) enforce this.

See [`CODE_ATLAS.md`](CODE_ATLAS.md) and `.github/code-atlas/current/` for the live repository catalog.
