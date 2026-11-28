# DEV maintenance — 28 November 2026

Completed the owner-requested cleanup after the [DEV10112 house-selection
release](dev10112-house-selection.md). Removed approximately **45.64 GB**;
the final free-space readback is **56.58 GB**. These figures exclude the
approximately 2 GB of duplicate build copies removed earlier for release preflight.

Removed 112 obsolete targets: historical native build/test trees, old deployment
worktrees/client staging, rebuildable dependency caches/downloads and full DEV
client ZIPs older than 10111. October directories using Claude/Rookhaven names
were included, not just Codex directories. Server worktree commits were checked
against origin refs before their worktrees were removed; tracked differences, if
any, were preserved privately. Two stale worktree registrations were pruned.

Preserved:
- Running server, updater, runtime configuration/pins, deployment engine and PROD.
- All deployment database backups and their accompanying recovery data.
- Current DEV10112 and previous DEV10111 client archives and deployment stages.
- Current client source/build cache under `C:/CodexManagementHousing-10105-20261118/client`.
- Python under `C:/CodexShopClient-20261026/python`, current installed client
  dependencies/encoder/compiler sources under `C:/CodexShopRelease-10100-20261027`,
  server vcpkg libraries, Visual Studio and MariaDB tools. Dated folder names do
  not imply that these remaining tools are obsolete.

Before deletion, 3,492 configuration/key/SQL/JSON file copies were archived and
hash-verified under `C:/ProgramData/RookhavenMaintenance/cleanup-20261128*`.
The archive directories are restricted to Administrators and SYSTEM. Live secrets
and player data are not stored in Git; these archives were not added to Git.
Symbolic links in a retired zstd test tree were unlinked only after confirming
that both links and targets stayed inside that retired cache.

Post-checks: server PID remained 4796 throughout cleanup, runtime Git was clean,
server EXE/config/engine/PROD hashes unchanged, both native ports healthy and six
DEV release artifacts verified. Current Python SSL/ZIP/hashlib imports and the
retained LuaJIT compiler work. Public updater bytes match DEV10112. No additional
server restart was performed for the cleanup.

Evidence: `out/dev-cleanup-20261128/summary.json`, per-phase private receipts,
archive/hash/ACL inventories and `out/house-selection-dev-20261128/` release checks.
This was a one-time cleanup; no automatic retention job was added.
