# Roblox Studio Test Checklist

Complete this checklist in a private test place before enabling the system in a live experience.

## Setup
- [ ] All server ModuleScripts are in ServerScriptService.
- [ ] Server Scripts are in ServerScriptService.
- [ ] LocalScripts are in StarterPlayer > StarterPlayerScripts.
- [ ] Admin UserIds are correct and limited to trusted accounts.
- [ ] No duplicate AntiCheatRemotes folder or remote instances exist.
- [ ] Output window has no syntax, require, or infinite-yield errors.

## Access control
- [ ] A non-admin cannot read violation snapshots.
- [ ] A non-admin cannot clear violation records.
- [ ] Admin dashboard works after respawn.
- [ ] Admin dashboard fails closed if the server remote is unavailable.

## Remote validation
- [ ] Valid requests are accepted.
- [ ] Wrong argument counts are rejected.
- [ ] Wrong argument types are rejected.
- [ ] NaN and infinite numeric/vector values are rejected by the relevant handler.
- [ ] Repeated requests are rate-limited.
- [ ] Every server handler independently validates permissions and game state.

## Movement observations
- [ ] Normal walking and jumping do not create repeated flags.
- [ ] Respawning resets movement samples.
- [ ] Legitimate server-authorized teleports use a short exemption.
- [ ] Ladders, swimming, vehicles, knockback, and approved movement abilities are tested.
- [ ] High latency does not create repeated false positives.
- [ ] Map edges, stairs, slopes, moving platforms, and narrow passages are tested.

## Visibility presentation
- [ ] A target hidden by the server is visually hidden on a normal client.
- [ ] A target made visible again is restored.
- [ ] Character respawns preserve the current visibility state.
- [ ] Player departure clears local state.
- [ ] Team and spectator rules match the actual game design.
- [ ] The team understands this feature does not prevent modified clients from inspecting replicated data.

## Operations
- [ ] Observation records are reviewed before taking action.
- [ ] No automatic kick, ban, or teleport is enabled.
- [ ] Server restart behavior for in-memory records is understood.
- [ ] A rollback copy of the previous version is available.
- [ ] Test results are recorded before production deployment.

## Release gate

Do not publish until all applicable checks pass in a multi-client Studio test. This checklist is not a substitute for reviewing and integrating each game-specific system.
