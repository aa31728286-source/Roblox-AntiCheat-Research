# Anomaly Detection Catalog

This document describes the signals currently implemented by the general defensive layer. A signal is an observation for review, not proof of misconduct.

## Implemented observations

| Code | Signal | Current behavior | Important limitations |
|---|---|---|---|
| AC-01 | Possible collision-path movement | Samples server-observed character positions and records when the path intersects queryable collidable geometry. | A ray between root positions is only a heuristic. Map geometry, moving platforms, slopes, network ownership, and character physics can cause false positives or missed observations. |
| AC-03 | Suspected abnormal teleportation | Records unusually large server-observed position changes. | Approved teleports, respawns, scripted movement, and server corrections must be accounted for by trusted server-side integration. |
| AC-04 | Suspected abnormal horizontal speed | Records horizontal movement above the configured observation threshold. | Vehicles, knockback, sprinting, physics impulses, and custom movement can produce legitimate high speeds. |
| AC-05 | Sustained airborne state | Records prolonged airborne observations when the ground probe finds no support. | Falling, launch pads, elevators, custom jump systems, and map geometry can produce false positives. |
| AC-REMOTE-SCHEMA | Remote argument shape | Records malformed packed arguments, unexpected argument counts, or schema mismatches when logging is enabled. | Each event handler must still validate the actual game action and its server-owned context. |
| AC-REMOTE-TYPE | Remote argument type | Records values that do not match the configured basic type rules. | Basic type checks do not validate ownership, permissions, distance, or gameplay rules. |
| AC-REMOTE-RATELIMIT | Remote request frequency | Applies a per-player, per-remote token bucket and records requests over the configured limit when logging is enabled. | Limits must be tuned per operation; an overly strict limit can reject legitimate rapid input. |
| AC-REMOTE-CONFIG | Invalid guard configuration | Rejects invalid local rule settings rather than running with malformed limits. | This usually indicates a developer integration/configuration issue, not player misconduct. |

## Not included in the active core

The following are not implemented as active detection features in the core setup:

- Aim-assistance or target-selection analysis.
- Weapon, firing, ammunition, or hit validation.
- Objective or round-action validation.
- Persistent cross-server evidence storage.

These require the experience's own server-authoritative systems and a separate review. Do not treat example or legacy modules as active protection simply because their files exist in the repository.

## How to review an observation

1. Check the player's recent sequence of records, not one isolated event.
2. Compare the timestamp and details with the current map, round, movement abilities, and server conditions.
3. Reproduce the same legitimate movement in a private multi-client Studio test.
4. Record false positives and adjust thresholds only after repeated tests.
5. Keep the response in observation mode until the experience has been tested under normal and high-latency conditions.

The current tracker is in-memory and server-session only. Records expire after five minutes, are bounded per user, and are lost when the server shuts down.

## Evidence record template

For a manual report, capture:

- Observation code:
- Player UserId:
- Server/job and place version:
- Approximate timestamp:
- Map/round context:
- Relevant server log details:
- Screenshot or video reference (if available):
- Reproduction result:
- Reviewer conclusion:

Screenshots can help locate an incident, but a screenshot alone is not conclusive proof. Avoid automatic punishment based on a heuristic signal.
