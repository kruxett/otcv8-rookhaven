# Working agreements

For substantial gameplay or client/server system changes, identify existing
systems affected by the diff and verify their behavior as well as the new feature.
Use targeted regressions based on concrete dependencies; report what was actually
run, what failed/fixed, and material cases left untested. Feature screenshots and
successful compilation do not replace existing-system regression checks.

Shared development/test-selection workflow: docs/development-testing.md.
Read docs/passives-regressions.md only for passive changes or a traced shared
dependency. Select affected probes; the complete passive suite is not a default
gate for a build, new item or DEV release.
Keep the user's retro layout requirement for client work.

Record relevant Rookhaven changes and release status in the shared
[changelog](docs/changelog.md) as work progresses. Follow its workflow when
preparing website posts, Discord updates or patch notes.

## Rookhaven project

This is the primary folder of the shared Rookhaven project. Work across its
three separate Git repositories as needed:

- Client: this repository, `otcv8-rookhaven`.
- Game server: `../Rookhaven` (`Windsmoore/Rookhaven`).
- Website and web API: `../RookhavenWeb` (`CroneFacade/RookhavenWeb`).

Read [the project map](docs/rookhaven-project.md) and the affected repository's
own `AGENTS.md` before cross-repository changes. Check status, branch and remote
in each affected checkout; keep commits and releases scoped to each repository.
Trace shared account, character, guild and database contracts across the web API
and game server rather than assuming their implementations are compatible.

## DEV client releases: Windows and web release gate

Every Rookhaven DEV game-client update is a two-target release by default:

- Publish the Windows build through the established DEV updater.
- Publish the same player-facing change to the DEV browser client at https://dev.rookhaven-ot.com/play/.
- Base each package on its currently deployed branch and carry over the same approved client change. Keep platform-specific packaging, server compatibility pins, and existing functionality intact. Do not copy one platform's package onto the other.
- Verify both deployed targets before calling a release complete. For Windows, verify the updater offers the new version, the downloaded bytes match, and login plus the changed player flow works. For web, verify live package identity and cache refresh, login plus the same player flow. If either target cannot be verified, report that target as blocked or not yet verified.
- A Git push alone is not a deployment. Only skip a target if the requester explicitly limits the scope. Do not deploy to production under a DEV request.
