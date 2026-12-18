# Roblox Studio Installation Quickstart

This guide installs the repository's general, server-side observation components in a **private test place**. It does not make the system a complete anti-cheat automatically, and it does not wire game-specific event handlers.

## Scope and safety

This quickstart covers general infrastructure only:
- server-side configuration and violation records;
- movement observation components;
- the optional administrator dashboard;
- Studio verification and rollback.

It intentionally does not integrate combat, weapon, firing, hit, or other attack-operation handlers. Do not treat the presence of `RemoteEventGuard` as proof that every game RemoteEvent is protected. Each applicable non-combat server handler requires its own review and server-side authorization checks.

Keep the configured response in observation / warning mode. Do not enable automatic kicks or bans based only on heuristic flags.

## 1. Prepare a private test copy

1. Open the experience in Roblox Studio.
2. Use **File → Save to File As** to create a backup copy.
3. Test only in a private copy/place until all applicable checks pass.
4. Open **View → Explorer**, **Properties**, and **Output**.

## 2. Create the server-side objects

In **ServerScriptService**, create or import the following objects using the exact object types:

| Name | Roblox object type |
|---|---|
| `AntiCheatConfig` | ModuleScript |
| `ViolationTracker` | ModuleScript |
| `RemoteEventGuard` | ModuleScript |
| `FlightObserver` | ModuleScript |
| `AntiNoclipServer` | Script |

Copy the matching source file contents from this repository into each corresponding object. Keep the names exact because scripts may use `require()` or `WaitForChild()` with those names.

Do not place server-only modules in ReplicatedStorage or StarterPlayer. ServerScriptService is not replicated to clients.

## 3. Add the dashboard client script

Create a **LocalScript** named `AntiCheatDashboard` under:

`StarterPlayer → StarterPlayerScripts`

Copy the contents of `AntiCheatDashboard.client.lua` into it.

The dashboard is only an administrator-facing display. Server-side authorization remains authoritative; hiding a UI on the client is not a permission check.

## 4. Configure administrator access

Open `AntiCheatConfig` and review `AdminUserIds`.

- Use only numeric Roblox UserIds belonging to trusted administrators.
- Do not use display names as identity checks.
- Do not publish private account information in screenshots or logs.
- Keep the list as small as practical.

## 5. Avoid duplicate runtime objects

The movement server script creates its own `ReplicatedStorage.AntiCheatRemotes` folder and related remotes. Do not manually create duplicates with the same names.

Do not install the optional visibility experiment as a security control; it is not started by the core movement script.

## 6. First Studio test

1. Save the private test place.
2. Open **Test** and start a local playtest.
3. Keep **Output** visible.
4. Check for syntax errors, failed `require()` calls, and infinite-yield warnings.
5. Confirm the server scripts start and the dashboard loads for an allowlisted administrator.
6. Confirm a non-administrator cannot retrieve or clear administrator-only records.
7. Test ordinary movement, jumping, respawning, approved movement effects, and high-latency conditions. Review flags manually for false positives.

Use **Test → Server & Clients** for a multi-client simulation after the basic single-client test succeeds.

## 7. Remote validation limitations

`RemoteEventGuard` is a helper module, not an automatic global interceptor. It only runs where a server handler explicitly calls it. It checks configured request frequency and basic argument shape; it does not replace application-specific checks for permission, ownership, distance, player state, or server-owned game state.

This quickstart does not wire it into combat or attack-operation handlers. For other gameplay systems, review each server handler separately and validate every requested action against trusted server-side state.

## 8. Release gate

Do not publish the system as production-ready until:
- all applicable setup checks pass;
- the Output window has no startup errors;
- administrator access checks pass;
- ordinary movement does not produce persistent false positives;
- a multi-client Studio test has been completed;
- a rollback copy is available;
- all game-specific server actions have been independently reviewed.

The violation tracker stores bounded in-memory records for the current server session. Server shutdown clears those records; this is not a persistent evidence archive.

## Related documentation

- [Integration Guide](INTEGRATION-GUIDE.md)
- [Studio Test Checklist](STUDIO-TEST-CHECKLIST.md)
- [Anomaly Catalog](ANOMALY-CATALOG.md)
