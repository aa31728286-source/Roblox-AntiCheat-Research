# Roblox Studio Test Checklist

Complete this checklist in a private test place before enabling the system in a live experience.

## Setup
- [ ] All server ModuleScripts are in ServerScriptService.
- [ ] The movement Script is in ServerScriptService.
- [ ] The dashboard LocalScript is in StarterPlayer > StarterPlayerScripts.
- [ ] Admin UserIds are correct and limited to trusted accounts.
- [ ] No duplicate AntiCheatRemotes folder or remote instances exist.
- [ ] Output window has no syntax, require, or infinite-yield errors.

## Access control
- [ ] A non-admin cannot read violation snapshots.
- [ ] A non-admin cannot clear violation records.
- [ ] Admin dashboard works after respawn.
- [ ] Admin dashboard fails closed if the server remote is unavailable.

## Remote validation
- [ ] Valid packed requests are accepted.
- [ ] Unpacked argument tables are rejected.
- [ ] Wrong argument counts are rejected.
- [ ] Wrong argument types are rejected.
- [ ] Unsupported configured argument type names are rejected as configuration errors.
- [ ] Both `finiteNumber` and the backward-compatible `number` rule reject NaN and infinite values.
- [ ] NaN and infinite components inside Vector3 and CFrame values are rejected.
- [ ] Oversized strings and tables are rejected.
- [ ] Repeated requests are rate-limited.
- [ ] Every server handler independently validates permissions and game state.

## Movement observations
- [ ] Normal walking and jumping do not create repeated flags.
- [ ] Respawning resets movement samples and does not compare old/new character positions.
- [ ] Legitimate server-authorized teleports use a short exemption.
- [ ] Ladders, swimming, vehicles, knockback, and approved movement abilities are tested.
- [ ] Long frame or scheduling gaps do not create false movement flags.
- [ ] High latency does not create repeated false positives.
- [ ] Map edges, stairs, slopes, moving platforms, and narrow passages are tested.

## Anomaly catalog review
- [ ] AC-01 observations are compared against actual map geometry and ordinary movement.
- [ ] AC-03 approved server-authorized teleports are not treated as suspicious after integration.
- [ ] AC-04 legitimate sprinting, vehicles, knockback, and physics impulses are tested.
- [ ] AC-05 falling, launch pads, elevators, swimming, and custom movement are tested.
- [ ] Remote schema/type/rate-limit records are enabled only on the intended server handlers.
- [ ] Reviewers understand that aim, weapon, objective, and persistent cross-server detection are not part of the active core.

## Observation records
- [ ] A player's recent records remain visible after that player leaves.
- [ ] Records expire after the configured retention window.
- [ ] Clearing records works only for an allowlisted admin.
- [ ] Server shutdown loss of in-memory records is understood.

## Operations
- [ ] Observation records are reviewed before taking action.
- [ ] No automatic kick, ban, or teleport is enabled.
- [ ] A rollback copy of the previous version is available.
- [ ] Test results are recorded before production deployment.

## Release gate

Do not publish until all applicable checks pass in a multi-client Studio test. This checklist is not a substitute for reviewing and integrating each game-specific system.
