# Aim Script

Client-side **lock-on camera** for Roblox. It frames your character and the target,
aims the camera and turns your character toward the closest living player's head, or
toward the player you click in the lobby list.

Everything is code: the loader builds the panel, lobby list, and on-screen lock button
itself, so you can use it in any game. There are no dummies or map setup in this repo.

## Loadstring (inject anytime)

Copy the contents of [`loadstring.lua`](loadstring.lua) into an executor, or run the
loader from a URL:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/f7nnz/aim-script/main/loadstring.lua"))()
```

`loadstring.lua` downloads the six scripts in [`src/`](src), assembles them into one
bundle in memory, and runs it in the current game.

- Needs an executor that provides `loadstring` and `game:HttpGet`.
- Run it again to reload: the old panel is removed and the fresh copy is used.
- No setup in the game is needed. Targets are the real players in the lobby.
- To change settings, edit `src/CameraLockConfig.luau` (on GitHub or in your fork);
  the next run picks them up.

## What it does

- **No max distance.** Any living target in the game can be locked, no matter how far.
- **Closest target by default, then fixed.** Locking picks the closest living player and
  stays on that player until you release the lock (press the key again or click the lock
  button). The camera does not switch to someone else when you get closer to another
  player.
- **Clickable lobby list.** The panel shows every other player's display name (plus
  tagged NPCs when enabled). Click a name to lock that player instead. While locked, a
  click switches the lock to that player. The pick stays until you release the lock.
  Players who are still loading are shown greyed out and cannot be locked.
- **Avoid teammates toggle.** The panel has an **Avoid teammates** button that switches
  between `ON` (default) and `OFF`. While ON, players on your Team are never picked by the
  lock key, show `Name (team)` greyed out in the list, and clicking their row shows
  "Cannot lock: teammate". Turning it ON while locked on a teammate releases the lock
  ("Lock released: teammate"). While OFF, teammates appear as normal rows and can be
  locked like anyone else. The starting state comes from `ExcludeTeammates` in the config.
- **Works in first and third person.** Locking uses the view you are in. In third person
  the camera uses the shoulder boom framing. In first person (forced first-person camera
  mode, or zoomed all the way in with the classic camera) the camera stays at your eyes
  and aims at the target's head, with no boom, shoulder offset, or lift. Your character is
  hidden like normal first person, except for a held Tool. If the game switches to forced
  first-person camera mode while you are locked, the view switches to first person too;
  when it switches back, the lock returns to the view you locked in. Releasing returns you
  to your normal view.
- **Exact head tracking, no delay.** The camera is updated every render frame straight
  from the current positions and always aims at the target's `Head` part. There is no
  smoothing or turn-speed cap.
- **Character turns vertically too.** The root turns horizontally toward the head; the
  visible body pitches up or down (clamped to ±80°) so it aims at the target's head on
  both planes while movement stays stable. In first person the body is hidden, but it
  still turns toward the target, so walking forward moves toward it.
- **The camera clips through walls.** There are no collision checks or pull-in.
- **No wheel / swipe switching.** The target only changes when you click a name in the list.
- **Movable tab + collapse button.** Drag the `CAMERA LOCK` title bar with mouse or
  touch. The `-` button collapses the panel to just the title row (`+` expands it).
  The panel stays inside the screen.
- **Release and restore.** Releasing (toggle, defeat, respawn, target death/leave, or
  running the script again) restores the camera type/subject, character rotation, and
  character visibility, and removes the target marker.

## Controls

| Action | Input |
|---|---|
| Lock / release | `Q` (default), gamepad `R3`, or the on-screen `LOCK ON` / `RELEASE LOCK` button |
| Pick a target | Click a name in the lobby list (locks that player, or switches the current lock to that player; release to start from the closest again) |
| Avoid teammates | Click the `ON` / `OFF` button next to **Avoid teammates** (`ON` skips players on your Team; default `ON`) |
| Change toggle key | Click the key button (`Q`), then press any key. `Esc`, gamepad `B`, or clicking it again cancels. |
| Move the panel | Drag the title bar |
| Collapse / expand | Click `-` / `+` in the title bar |

Inputs are ignored while a TextBox has focus, while rebinding a key, and briefly after
a rebind. The mouse stays free while locked so you can use the list, drag, and collapse.

## Files

| File | Role |
|---|---|
| `loadstring.lua` | Loader to copy into an executor. Downloads `src/`, assembles the bundle in memory, and runs it. |
| `src/CameraLockConfig.luau` | ModuleScript: all tunable settings. |
| `src/CameraLockShared.luau` | ModuleScript: lobby membership, display-name, and teammate rules shared by the GUI list and the controller. |
| `src/CameraLockCamera.luau` | ModuleScript: camera placement (third-person shoulder boom and first-person eye view) and hiding the local character in first person. |
| `src/CameraLockGuiBuilder.luau` | ModuleScript: builds the `CameraLockGui` ScreenGui hierarchy in code. |
| `src/CameraLockGuiClient.luau` | LocalScript: movable/collapsible panel, lobby list, avoid-teammates toggle, keybind capture, on-screen lock button. |
| `src/CameraLockController.luau` | LocalScript: input binding, target selection, camera, body turn, marker, release/restore. |

## Settings (`src/CameraLockConfig.luau`)

| Setting | Default | Effect |
|---|---|---|
| `TargetTag` | `"CameraLockTarget"` | CollectionService tag used for extra NPC targets |
| `IncludeTaggedTargets` | `true` | Also allow models with `TargetTag` (with a Humanoid) as targets. Set to `false` for players only. |
| `ExcludeTeammates` | `true` | Starting state of the panel's **Avoid teammates** toggle (`ON` skips players on your Team when both players have one) |
| `NoticeDuration` | `3` | Seconds a status notice stays before clearing |
| `DefaultToggleKey` | `Q` | Starting lock key |
| `GamepadToggleKey` | `ButtonR3` | Always-bound gamepad toggle |
| `InputSuppressSeconds` | `0.2` | Ignore toggle right after rebinding |
| `PivotHeight` | `1.7` | Third-person camera pivot height above your root |
| `TargetFocusHeight` | `1.2` | Fallback aim height above target root when there is no `Head` part |
| `ShoulderOffset` | `2.2` | Third-person right-shoulder camera offset (studs) |
| `CameraLift` | `0.6` | Third-person extra camera height (studs) |
| `MinBoom` / `BaseBoom` / `BoomPerStud` / `MaxBoom` | `9` / `9.5` / `0.09` / `16` | Third-person camera distance behind the player: `clamp(BaseBoom + distance * BoomPerStud, MinBoom, MaxBoom)` |
| `FirstPersonDetectDistance` | `0.8` | Locking keeps first person when your camera is this close (studs) to your eyes; first-person camera mode always counts |
| `MarkerColor` | amber | Ring, center dot, and distance label color on the target |

## Using the source files directly in Studio

1. Put `CameraLockConfig`, `CameraLockShared`, `CameraLockCamera`, and
   `CameraLockGuiBuilder` into `ReplicatedStorage` as ModuleScripts.
2. Create two BindableEvents in `ReplicatedStorage`: `CameraLockToggleRequest` and
   `CameraLockTargetRequest`.
3. Put `CameraLockController` into `StarterPlayer.StarterPlayerScripts` as a LocalScript.
4. Build the UI: run `require(game.ReplicatedStorage.CameraLockGuiBuilder).build(game.StarterGui)`
   in the Studio command bar (Edit mode). This creates `StarterGui.CameraLockGui` (and
   replaces an earlier copy if you run it again).
5. Add a LocalScript named `CameraLockGuiClient` as a child of `CameraLockGui` and paste
   `CameraLockGuiClient.luau` into it.
6. Press Play and click **Inject Script**.

## How the loader works

`loadstring.lua`:

1. Downloads the six files in `src/` from `raw.githubusercontent.com`.
2. Normalizes each file (drops the leading `--!strict`, changes `export type` to
   `type`) and points its module lookups and GUI reference at the local wrapper
   instead of `ReplicatedStorage` / `script.Parent`. It fails loudly if an expected
   line in a source file is missing, so a broken download cannot run half-wired.
3. Wraps the files as local functions, compiles the result with `loadstring`, and runs
   it as one chunk.
4. The bundle reuses or creates the two BindableEvents in `ReplicatedStorage`
   (client-side only), removes any previous `PlayerGui.CameraLockGui` (its `Destroying`
   handlers release an active lock and disconnect the old GUI/controller), builds the
   GUI with `CameraLockGuiBuilder`, and starts the GUI client and controller with
   `InjectRequested = true`, so the panel opens as "Script Active" and ready.

## Notes and limits

- Client-side only, with no server code and no data or settings saved.
- The camera intentionally has no collision handling; walls can block the view.
- Body pitch uses the modern R15 `AnimationConstraint` root joint (`Attachment0.CFrame`),
  with a fallback for legacy `Motor6D` rigs (`Transform`). The root stays upright so
  walking stays stable.
- First person is detected when you lock, from your camera mode and the camera's distance
  to your eyes. A game with a custom third-person camera that sits within
  `FirstPersonDetectDistance` (0.8 studs) of your eyes would be treated as first person.
- Not verified with a real second player, team exclusion with real `Teams` members in a
  live server, gamepad hardware, touch drag, phone layout, or legacy `Motor6D` avatars.
  Verified in solo Studio Play: build, inject, closest lock at press time (target stays
  fixed until release), list pick and switch while locked, exact head aim, body pitch,
  walking, walls, drag, collapse/expand, release/restore, the **Avoid teammates** button
  (ON/OFF state and colors, lobby list refresh, lock stays active across toggles while
  locked on a non-teammate), and reloading (old panel replaced, one toggle binding).
  First person was verified in solo Studio Play: locking in forced first-person camera
  mode and in the classic camera zoomed all the way in keeps the camera at the eyes,
  aims at the target's head, hides the character (a held Tool stays visible), and
  restores first person on release; the lock stays first person across a target switch
  and a walk; a third-person lock stays third person at close zoom (2 studs); switching
  camera mode while locked switches the view (forced first person and back) and releases
  cleanly; a non-zero `Humanoid.CameraOffset` is respected; `Q` locks and releases.
  Teammate rules were checked only with mock team objects (`isTeammate`), not real
  players. The loader was run locally against the final sources with a mock in place of
  `game:HttpGet`: the assembled bundle compiled. Those same sources passed the solo
  Studio Play checks. Fetching from GitHub and running through a real executor were not
  tested.
