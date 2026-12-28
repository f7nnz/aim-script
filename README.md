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

`loadstring.lua` downloads the seven scripts in [`src/`](src), assembles them into one
bundle in memory, and runs it in the current game.

- Needs an executor that provides `loadstring` and `game:HttpGet`.
- Run it again to reload: the old panel is removed, an active lock is released, the old
  glass panes are cleared, and the fresh copy is used.
- No setup in the game is needed. Targets are the real players in the lobby.
- To change settings, edit `src/CameraLockConfig.luau` (on GitHub or in your fork);
  the next run picks them up.

## What it does

- **No max distance.** Any living target in the game can be locked, no matter how far.
- **Closest target by default, then fixed.** Locking picks the closest living player (or
  tagged NPC) that is not avoided and stays on that target until you release the lock
  (press the key again or click the lock button). The camera does not switch to someone
  else when you get closer to another target.
- **Clickable lobby list.** The panel shows every other player's display name (plus
  tagged NPCs when enabled). Click a name to lock that target instead. While locked, a
  click switches the lock to that target. The pick stays until you release the lock.
  Targets who are still loading are shown greyed out and cannot be locked.
- **Avoid a person (right-click or hold).** Right-click a name in the lobby list, or
  press and hold a row for half a second (touch, mouse, or gamepad `A` on the selected
  row), to toggle a manual avoid for that person. The row shows `Name  (avoided)` with a
  red-tinted style. An avoided target is never picked by the lock key, clicking the row
  shows "Cannot lock: avoided", and avoiding the locked target releases the lock
  ("Lock released: avoided"). This works in addition to the **Avoid teammates** toggle,
  for players and tagged NPCs alike. Do the same again to remove the avoid. The avoid
  list is session-only: it is cleared when the script reloads and when a player leaves.
- **Avoid teammates toggle.** The panel has an **Avoid teammates** button that switches
  between `ON` (default) and `OFF`. While ON, players on your Team are never picked by the
  lock key, show `Name (team)` greyed out in the list, and clicking their row shows
  "Cannot lock: teammate". Turning it ON while locked on a teammate releases the lock
  ("Lock released: teammate"). While OFF, teammates appear as normal rows and can be
  locked like anyone else. The starting state comes from `ExcludeTeammates` in the config.
- **Auto-switch toggle.** The panel has an **Auto-switch** button that switches between
  `OFF` (default) and `ON`. While ON, if the locked target dies, leaves, or its character
  is removed, the lock moves to the closest remaining player (or tagged NPC) instead of
  turning off. The status shows "Auto-switched: Name" for 3 s, and the camera, marker,
  and row highlight follow the new target. When nobody else can be locked, the lock
  releases. Releasing the lock yourself, avoiding the locked target, and the teammate
  rule still release the lock. The starting state comes from `AutoSwitch` in the config.
- **Auto-click toggle.** The panel has an **Auto-click** button that switches between
  `OFF` (default) and `ON`. While ON and a lock is active, the script left-clicks at the
  locked target's head on screen. It clicks only while the target is visible on your
  screen: the head must be inside the viewport in front of the camera, and nothing solid
  may be between the camera and the head (the target's own parts and your character do
  not block it). Clicks pause when the target is behind a wall, off screen, under the
  panel or the lock button, or while you hold the left mouse button. The first click of
  each visible period is immediate; later clicks come every 0.5 s (two clicks per
  second, `AutoClickInterval`). Works in first and third person. The starting state comes
  from `AutoClick` in the config.
- **Liquid glass GUI.** The panel and the on-screen lock button are smoked glass with a
  light top sheen, a soft rim, and rounded corners. Behind each one sits a thin
  camera-facing `Glass` pane that bends the live scene like a lens, tinted by a
  `Highlight`. The glass rebuilds when you collapse, expand, or drag the panel and hides
  when its element is hidden (for example the lock button before injection). When glass
  is turned off in the config or the graphics quality is too low to show it, the GUI
  keeps its translucent dark background and stays readable.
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
- **No wheel / swipe switching.** The target only changes when you click a name in the
  list, or when Auto-switch moves the lock to the next closest target.
- **Movable tab + collapse button.** Drag the `CAMERA LOCK` title bar with mouse or
  touch. The `-` button collapses the panel to just the title row (`+` expands it).
  The panel stays inside the screen.
- **Release and restore.** Releasing (toggle, defeat, respawn, target death/leave when
  Auto-switch is OFF or nobody else is left, target avoided, or running the script again)
  restores the camera type/subject, character rotation, and character visibility, and
  removes the target marker.

## Controls

| Action | Input |
|---|---|
| Lock / release | `Q` (default), gamepad `R3`, or the on-screen `LOCK ON` / `RELEASE LOCK` button |
| Pick a target | Click a name in the lobby list (locks that target, or switches the current lock to it; release to start from the closest again) |
| Avoid / un-avoid a person | Right-click a name in the lobby list, or press and hold a row for half a second (touch, mouse, or gamepad `A` on the selected row) — toggles; the row shows `Name  (avoided)` in red while avoided |
| Avoid teammates | Click the `ON` / `OFF` button next to **Avoid teammates** (`ON` skips players on your Team; default `ON`) |
| Auto-switch | Click the `ON` / `OFF` button next to **Auto-switch** (`ON` moves the lock to the closest remaining target when the locked one dies, leaves, or is removed; default `OFF`) |
| Auto-click | Click the `ON` / `OFF` button next to **Auto-click** (`ON` left-clicks the locked target while it is visible on screen; first click immediate, then two clicks per second; default `OFF`) |
| Change toggle key | Click the key button (`Q`), then press any key. `Esc`, gamepad `B`, or clicking it again cancels. |
| Move the panel | Drag the title bar |
| Collapse / expand | Click `-` / `+` in the title bar |

Inputs are ignored while a TextBox has focus, while rebinding a key, and briefly after
a rebind. The mouse stays free while locked so you can use the list, drag, and collapse.
On a gamepad, move the selection with the D-pad or stick; tap `A` to lock that row and
hold `A` on the selected row to avoid it. The same row stays selected after the list
rebuilds.

## Files

| File | Role |
|---|---|
| `loadstring.lua` | Loader to copy into an executor. Downloads `src/`, assembles the bundle in memory, and runs it. |
| `src/CameraLockConfig.luau` | ModuleScript: all tunable settings, including the liquid glass values. |
| `src/CameraLockShared.luau` | ModuleScript: lobby membership, display-name, teammate rules, and the manual avoid list shared by the GUI list and the controller. |
| `src/CameraLockCamera.luau` | ModuleScript: camera placement (third-person shoulder boom and first-person eye view) and hiding the local character in first person. |
| `src/CameraLockLiquidGlass.luau` | ModuleScript: client-side liquid glass panes (camera-facing `Glass` parts with rounded corners and a `Highlight` tint) placed behind GUI elements. |
| `src/CameraLockGuiBuilder.luau` | ModuleScript: builds the `CameraLockGui` ScreenGui hierarchy in code. |
| `src/CameraLockGuiClient.luau` | LocalScript: movable/collapsible panel, lobby list (click locks; right-click or press-and-hold avoids), avoid-teammates, auto-switch, and auto-click toggles, keybind capture, on-screen lock button, glass attachment. |
| `src/CameraLockController.luau` | LocalScript: input binding, target selection (skips teammates and avoided targets), auto-switch on target loss, camera, body turn, marker, auto-click (clicks the locked target while it is visible on screen), release/restore. |

## Settings (`src/CameraLockConfig.luau`)

| Setting | Default | Effect |
|---|---|---|
| `TargetTag` | `"CameraLockTarget"` | CollectionService tag used for extra NPC targets |
| `IncludeTaggedTargets` | `true` | Also allow models with `TargetTag` (with a Humanoid) as targets. Set to `false` for players only. |
| `ExcludeTeammates` | `true` | Starting state of the panel's **Avoid teammates** toggle (`ON` skips players on your Team when both players have one) |
| `AutoSwitch` | `false` | Starting state of the panel's **Auto-switch** toggle (move the lock to the closest remaining target when the locked one dies, leaves, or is removed) |
| `AutoClick` | `false` | Starting state of the panel's **Auto-click** toggle (left-click the locked target while it is visible on screen) |
| `AutoClickInterval` | `0.5` | Seconds between auto-clicks after the first (0.5 = two clicks per second; the first click of each visible period is immediate; values below 0.05 are treated as 0.05) |
| `NoticeDuration` | `3` | Seconds a status notice stays before clearing |
| `DefaultToggleKey` | `Q` | Starting lock key |
| `GamepadToggleKey` | `ButtonR3` | Always-bound gamepad toggle |
| `InputSuppressSeconds` | `0.2` | Ignore toggle right after rebinding |
| `AvoidHoldSeconds` | `0.5` | Seconds to hold a lobby row (touch, mouse left button, or gamepad `A` on the selected row) to toggle avoid |
| `PivotHeight` | `1.7` | Third-person camera pivot height above your root |
| `TargetFocusHeight` | `1.2` | Fallback aim height above target root when there is no `Head` part |
| `ShoulderOffset` | `2.2` | Third-person right-shoulder camera offset (studs) |
| `CameraLift` | `0.6` | Third-person extra camera height (studs) |
| `MinBoom` / `BaseBoom` / `BoomPerStud` / `MaxBoom` | `9` / `9.5` / `0.09` / `16` | Third-person camera distance behind the player: `clamp(BaseBoom + distance * BoomPerStud, MinBoom, MaxBoom)` |
| `FirstPersonDetectDistance` | `0.8` | Locking keeps first person when your camera is this close (studs) to your eyes; first-person camera mode always counts |
| `GlassEnabled` | `true` | Draw the liquid glass panes behind the panel and the lock button |
| `GlassDepth` | `2` | Studs in front of the camera where the glass panes sit |
| `GlassTint` | `(10, 14, 24)` | `Highlight` tint color of the glass |
| `GlassFillTransparency` | `0.66` | `Highlight` fill transparency: lower is a darker tint, `1` is no tint |
| `GlassTransparency` | `2.0` | `Glass` material transparency; values above 1 bend light (refraction). Lower values (closer to 1) make the panes more solid and less refractive |
| `MarkerColor` | amber | Ring, center dot, and distance label color on the target |

## Using the source files directly in Studio

1. Put `CameraLockConfig`, `CameraLockShared`, `CameraLockCamera`, `CameraLockLiquidGlass`,
   and `CameraLockGuiBuilder` into `ReplicatedStorage` as ModuleScripts.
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

1. Downloads the seven files in `src/` from `raw.githubusercontent.com`.
2. Normalizes each file (drops the leading `--!strict`, changes `export type` to
   `type`) and points its module lookups and GUI reference at the local wrapper
   instead of `ReplicatedStorage` / `script.Parent`. It fails loudly if an expected
   line in a source file is missing, so a broken download cannot run half-wired.
   The controller's `LiquidGlass` lookup is redirected the same way, so each run
   removes only its own glass.
3. Wraps the files as local functions, compiles the result with `loadstring`, and runs
   it as one chunk.
4. The bundle reuses or creates the two BindableEvents in `ReplicatedStorage`
   (client-side only), removes any previous `PlayerGui.CameraLockGui` (the old
   controller's shutdown releases an active lock and removes the glass panes of that
   run, and the old GUI script stops), builds the GUI with `CameraLockGuiBuilder`, and
   starts the GUI client and controller with `InjectRequested = true`, so the panel
   opens as "Script Active" and ready.

## Notes and limits

- Client-side only, with no server code and no data or settings saved. The avoid list is
  kept in memory for the session, with weak keys, so a tagged model that leaves the game
  drops off the list by itself. The **Avoid teammates** and **Auto-switch** toggles and
  the toggle key are session-only too: a reload starts from the config defaults.
- To avoid a person, press and hold a row for half a second, or right-click it with a
  mouse. The hold works with touch, a mouse left button, or gamepad `A` on the selected
  row. Moving the pointer more than a few pixels, or dragging a finger to scroll the
  list, cancels the hold without changing the list. If the list rebuilds while you hold
  a row (for example, a player joins), the hold is dropped.
- **Auto-click** works only while a lock is active and clicks at the locked target's head
  (the screen point the lock camera aims at, normally the viewport center). A click is
  sent only when the target is visible on your screen: `Camera:WorldToViewportPoint(head)`
  must report the head inside the viewport in front of the camera, and a
  `Workspace:Raycast` from the camera to the head must hit nothing before it except the
  target's own parts (your character is ignored). The ray uses `RespectCanCollide = true`,
  so only solid parts (`CanCollide = true`) count as walls; invisible trigger zones and
  non-colliding decorations do not block clicks. Clicks also pause while the target's
  screen point is under the script panel or the lock button and while the left mouse
  button is already held; the first click after a pause, and the first click on a newly
  adopted target (Auto-switch or a lobby re-target), is immediate. The click is a real
  left click — at the target's screen point for the `VirtualInputManager` and
  `CreateVirtualInput` paths, and at the cursor for the `mouse1*` fallback — so the game's
  equipped Tool and click handlers respond to it like a normal click. The starting state
  of the button comes from `AutoClick` in the config; the button and its interval are
  session-only.
- Click methods tried, in order: `VirtualInputManager:SendMouseButtonEvent` (executor
  only; Studio refuses it), `UserInputService:CreateVirtualInput()` (works in Studio
  Play; may be refused on live clients), then the executor's `mouse1click` or
  `mouse1press` + `mouse1release` at the real cursor (skipped while the cursor is over
  the panel or lock button). The working method is remembered until it fails; when none
  works, the panel shows "Auto-click unavailable: no click method" once per lock.
- The liquid glass panes are `Glass` parts placed in the local player's `Workspace`
  2 studs in front of the camera, so only you see them. They need a high graphics
  quality level to render with refraction (Studio Play and high-quality clients);
  on low graphics the GUI falls back to its translucent dark background. Roblox briefly
  broke and then restored the `Glass` refraction technique in November 2026.
- Glass follows each element's rectangle, rounded corners, size, and visibility every
  frame. Rotated GUI elements are not supported. A hidden element's pane is detached
  from the workspace until it is shown again. When the ScreenGui is destroyed, the
  controller script removes the glass panes of that run; a reload builds fresh panes and
  removes any panes left in the workspace by an earlier run.
- The camera intentionally has no collision handling; walls can block the view.
- Body pitch uses the modern R15 `AnimationConstraint` root joint (`Attachment0.CFrame`),
  with a fallback for legacy `Motor6D` rigs (`Transform`). The root stays upright so
  walking stays stable.
- First person is detected when you lock, from your camera mode and the camera's distance
  to your eyes. A game with a custom third-person camera that sits within
  `FirstPersonDetectDistance` (0.8 studs) of your eyes would be treated as first person.
- **Liquid glass credit:** the pane technique (a `Glass` material part with
  `Transparency > 1` and a `Highlight` tint behind the UI) is inspired by
  ["Liquid Glass - UI Blur Is A Thing Of The Past"](https://devforum.roblox.com/t/4416219)
  by @7eoeb and @UNIVERSECORNUCOPIA on the Roblox Developer Forum. The implementation in
  `CameraLockLiquidGlass.luau` is original (plain Block parts; no meshes or code from the
  thread's asset, which is "all rights reserved").
- Not verified with a real second player, team exclusion with real `Teams` members in a
  live server, gamepad hardware, touch input, phone layout, legacy `Motor6D` avatars,
  a low-graphics client, or a live game's topbar and camera (solo Studio Play only).

### Verified (solo Studio Play, final revision, place version 47)

- **Liquid glass look (place version 33; the glass shape code is unchanged since):** the
  panel and the lock button each get a 31-part glass model in
  `Workspace.CameraLockGlass` (a `Highlight` with `FillTransparency = 0.66` and the dark
  tint; `Glass` parts at `Transparency = 2.0`). The refraction visibly bent the baseplate
  decal and characters behind the panel, the glass followed the panel when it was
  dragged from (16, 16) to (197, 30), rebuilt to the collapsed 300 × 54 tab and back to
  300 × 375 (the expanded height before the Auto-switch row; now 300 × 413), and was absent for the hidden lock button before injection. The `LOCK ON`
  and `RELEASE LOCK` labels were readable on the glass pill.
- **Right-click avoid (place version 33):** a real right-click on `DummyPlayer`'s row changed it to
  `DummyPlayer  (avoided)` (red text, red-tinted background, red stroke). Pressing `Q`
  then locked `DummyPlayer2`, the other target, even though `DummyPlayer` was closer
  (14 vs 16 studs in that run). Right-clicking the locked row released the lock with
  the notice "Lock released: avoided" and the status line showing the same text until
  it cleared after 3 s. Right-clicking rows again removed the suffix and restored the
  normal row style. Left-clicking an avoided row showed "Cannot lock: avoided"; pressing
  `Q` or clicking the lock button with every target avoided showed "No targets in the
  lobby". After un-avoiding both, `Q` locked the closer target again (`DummyPlayer2` at
  18.10 studs vs `DummyPlayer` 18.15 studs). A fresh Play session started with no
  avoided rows.
- **Locks and HUD (place version 33):** clicking **Inject Script** switched to "Script Active" and showed
  the lock button; `Q` locked and the on-screen button released; the **Avoid teammates**
  button toggled `ON → OFF → ON` and rebuilt the list; the locked row was bold white on
  amber; the status line read "Locked: DummyPlayer2 - 18 studs"; the marker ring, name,
  and distance sat on the target.
- **Cleanup (place version 43):** with the Studio script setup the panel glass starts with 1 model (the lock button is hidden) and has 2 after Inject. Locking
  `DummyPlayer2` set the camera to `Scriptable`; destroying the ScreenGui brought the
  camera back to `Custom` and removed the `CameraLockGlass` folder from `Workspace`
  within a frame. The console showed no script errors. Collapse, expand, and drag kept
  the glass aligned (place version 33).
- **Bundled script run and reload (place version 43; run before the hold-avoid and
  auto-switch change; the loader wiring is unchanged since):** the loader's
  assembly rules ran against the Studio copies (download replaced by the copies): the
  95,035-byte bundle ran as a real LocalScript in Play. It replaced the Studio GUI with
  its own (one `CameraLockGui`), injected automatically, put 2 glass models in
  `Workspace.CameraLockGlass`, and locked `DummyPlayer2` (`Scriptable` camera). A second
  run while locked released the lock (camera `Custom`), replaced the GUI, recreated the
  2-model glass folder, and the new glass still followed the panel (hidden: 1 model,
  shown: 2). No errors came from the bundle or the glass code. (The Studio controller
  copy in `StarterPlayerScripts` logged one error in that session: it was waiting for the
  Studio GUI's `LockedTarget` when the test bundle replaced that GUI at startup.)
- **Hold to avoid (final revision, place version 46):** in Studio Play with the Studio
  script copies, a real mouse press held for 750 ms on the `DummyPlayer` row changed it
  to `DummyPlayer  (avoided)` (red text). The event log showed `InputBegan` and
  `InputEnded` for that row with no `Activated` and no target request: releasing the
  hold did not lock (`Locked = false`, camera `Custom`). A 750 ms hold on the avoided row
  removed the suffix and kept the current lock on `DummyPlayer2`. A normal click on the
  row then switched the lock to `DummyPlayer` ("Locked: DummyPlayer - 21 studs", camera
  `Scriptable`). The lobby hint reads "Hold to avoid".
- **Auto-switch (final revision, place version 46):** the panel shows **Auto-switch**
  `OFF` by default (attribute `AutoSwitch = false`). A real click switched it to `ON`
  (attribute `true`, amber button with dark text). With `Auto-switch` `OFF`, killing the
  locked `DummyPlayer` on the server released the lock ("Lock released: target
  defeated", camera `Custom`). With it `ON` and two more tagged dummies cloned on the
  server (`DummyPlayer3` at 34.18 studs, `DummyPlayer4` at 34.93 studs; `DummyPlayer`
  18.76, `DummyPlayer2` 20.24), locking `DummyPlayer` and killing it on the server
  switched the lock to `DummyPlayer2` (notice and status "Auto-switched: DummyPlayer2",
  camera stayed `Scriptable`, row highlight and marker moved, distance 20 studs); killing
  `DummyPlayer2` switched to `DummyPlayer3` (the closer of the two left, 34 studs) with
  the marker only on `DummyPlayer3`. After a real click set `Auto-switch` back to `OFF`,
  killing `DummyPlayer3` released the lock ("Lock released: target defeated") while
  `DummyPlayer4` was still alive. With the last target killed while `Auto-switch` was
  `ON`, the lock released with the same notice and the marker was removed. The console
  showed no script errors.
- **Panel layout (final revision, place version 46):** the expanded panel was 300 × 413
  px with rows in order: title, subtitle, Inject, Toggle key, Avoid teammates,
  Auto-switch, status, lobby section. **Avoid teammates** `ON` and **Auto-switch** `ON`
  both showed the amber button; `OFF` showed the dark button. The LOCK ON / RELEASE LOCK
  button toggled the lock on and off (`Scriptable` ↔ `Custom`, marker on and off).
- **Hold-avoid and gamepad-focus follow-up (final revision, place version 47):** with
  the Studio script copy, `GuiService.SelectedObject` was set to the `DummyPlayer` row
  (as gamepad navigation does). A real click on the **Avoid teammates** toggle rebuilt
  the list (the row marked before the rebuild was replaced) and `SelectedObject` was the
  new `DummyPlayer` row. A real mouse hold of 0.95 s on that row toggled it to
  `DummyPlayer  (avoided)` (red text (255, 172, 172)) without locking (`Locked = false`),
  and `SelectedObject` was the rebuilt `DummyPlayer` row again. After Inject, a click on
  the avoided row showed "Cannot lock: avoided", and a click on `DummyPlayer2` locked it
  ("Locked: DummyPlayer2 - 15 studs", marker and amber row). The console showed no
  script errors (only the three pre-existing content lines).
- **Local checks:** all seven `src/*.luau` files and `loadstring.lua` compile with
  `luau-compile`. The Studio copies (place version 47) hash-match the staged sources
  byte for byte (Config 3,528 B, Shared 5,660 B, Camera 4,723 B, LiquidGlass 11,099 B,
  GuiBuilder 19,130 B, GuiClient 25,236 B, Controller 29,112 B). The loader was mirrored
  locally with a mock `game:HttpGet` reading the staged files: the assembled bundle
  (103,842 bytes, 2,983 lines) compiled with `loadstring`. The bundle was not run again
  in Play in this revision; the Studio script setup was run, and the loader's bundle
  wiring was exercised in place version 43 (see above) and did not change.
- **Screenshots reviewed:** Studio Play views (place version 33) of the panel before and
  after injection, avoided and locked rows, collapsed tab, dragged panel with refraction,
  and the lock button in both states; a close-up after the bundle reload (place version
  43) showed the horizon bending through the glass pane with the baseplate decal and a
  dummy behind it; Studio Play views from place version 46 showed the panel with the
  Auto-switch row (OFF and ON), the avoided row, locked rows for `DummyPlayer`,
  `DummyPlayer2`, and `DummyPlayer4`, the 35-stud lock on `DummyPlayer4`, and the marker
  ring on the target.
- **Not verified:** the loader fetching from GitHub and running in a real executor (the
  mirrored bundle compiled locally; the Studio script setup ran in Studio Play); the
  bundle reload with this revision's code (a reload was tested in Studio Play in place
  version 43, before the hold-avoid and auto-switch change); touch input and gamepad
  hardware for hold-to-avoid (the hold ran with a mouse, which uses the same hold code
  path as touch; the gamepad branch was not run live, and the gamepad selection
  re-select was exercised with a `GuiService.SelectedObject` row and a mouse hold, not
  with a controller); hold-to-avoid on a real second
  player's row; a real second player, real `Teams` membership, right-click on a real
  player's row, R6 / `Motor6D` avatars, and low-graphics appearance.

### Auto-click (solo Studio Play, place version 52; main checks on version 51)

- **Panel and switch (version 51):** the expanded panel is 300 × 451 px with rows in order: title,
  subtitle, Inject, Toggle key, Avoid teammates, Auto-switch, Auto-click, status, lobby
  section. **Auto-click** starts `OFF` (`AutoClick = false`); clicking it set it `ON`
  (attribute `true`, amber button, text "ON") and a later click set it `OFF` (dark button,
  text "OFF") while the lock stayed active; no clicks were sent while it was `OFF`
  (0 in 0.9 s).
- **Click cadence (version 51):** with `DummyPlayer` locked, clicking **Auto-click** `ON`
  sent the first click 17 ms after the toggle click (UIS_DOWN at 2693.686 after the
  toggle's 2693.669) and the next 0.501 s later, and the status stayed "Locked: DummyPlayer
  - 16 studs". Automatic clicks continued every 0.496–0.521 s for the rest of the
  session without missed or doubled clicks. In an earlier version 51 session with a
  client-created probe Tool equipped (logging `Tool.Activated`, `Mouse.Button1Down/Up`,
  and `UserInputService.InputBegan/Ended` for mouse button 1; status "Locked: DummyPlayer
  - 17 studs"), the probe logged `Tool.Activated`, `TOOL_MOUSE_DOWN/UP`, and
  `UIS_DOWN/UP` at (567, 267) GUI pixels (the target head at viewport (567, 324.5) minus
  the 58 px top inset) with `gameProcessed = false`.
- **Wall (occlusion, version 51):** a server-created anchored, colliding wall (16 × 12 × 1 at
  (0, 8, -10); created at 2701.706, destroyed at 2703.015) between the camera and
  `DummyPlayer`'s head stopped the clicks completely (last click 2701.287, none while the
  wall existed) while the target stayed on screen (viewport (567, 324.5),
  `onScreen = true`). The first click came 0.055 s after the wall was destroyed
  (2703.070), followed by the 0.5 s cadence (0.501–0.517 s). The lock and status did not
  change.
- **Off screen (version 51):** in first person (`CameraMode = LockFirstPerson`, character hidden) the
  server anchored the local root and moved the anchored `DummyPlayer` so its head sat at
  the camera position (distance 0.00005 studs). `WorldToViewportPoint` returned
  (1370, 1460, 0.00002) with `onScreen = false`, and 0 clicks were sent for 1.2 s (probe
  lines 1039 → 1039) while the lock stayed active. After the server restored the dummy to
  (0, 3, -20) at 2496.675, the first click came 0.08 s later (2496.754), then every
  0.496–0.517 s.
- **Left mouse held (version 51):** with auto-click running, a `CreateVirtualInput` left-button hold at
  viewport (700, 500) for 1.217 s (2365.830 → 2367.047) paused the automatic clicks (none
  during the hold), showed no "Auto-click unavailable" notice, kept the status line, and
  the first automatic click came 0.016 s after the release (2367.063), then the 0.5 s
  cadence.
- **Panel over the target (version 51):** a VirtualInput mouse drag moved the panel from (16, 16) to
  (516, 124), putting the target's screen point (567, 266.5 GUI) under the panel: 0
  automatic clicks were sent in 0.6 s after the drag was released. Dragging the panel
  back to (16, 16) resumed at once: the first click came 0.033 s after the release
  (2729.653 after 2729.620), the next 0.517 s later, with no notice.
- **Lock toggle while ON (version 51):** pressing `Q` (VirtualInput key) released the lock
  (`Locked = false`, camera `Custom`) and stopped the clicks (0 in 1.1 s); pressing `Q`
  again locked `DummyPlayer2` ("Locked: DummyPlayer2 - 16 studs", camera `Scriptable`) and
  sent the first click 0.031 s after the key press, the next 0.502 s later.
- **Audit fix (version 52):** the audit found that a newly adopted target (Auto-switch or a
  lobby re-target) kept the old click cooldown, so its first click could wait up to
  0.5 s. `adoptTarget` now calls a new `resetAutoClickCadence()` helper (also used by
  `stopLock`, the early exits in `updateAutoClick`, `startInjected`, and the `AutoClick`
  attribute listener), and the executor cursor fallback tries `mouse1click` before
  `mouse1press` + `mouse1release`. Controller 37,958 B (DJB2 3285587042), saved as place
  version 52.
- **Cadence check (version 52):** with `DummyPlayer` locked, clicking **Auto-click** `ON`
  (UIS_DOWN 4114.381) sent the first click 14 ms later (UIS_UP 4114.395) and the next
  0.517 s later (4114.912); status "Locked: DummyPlayer - 22 studs".
- **Lobby re-target while auto-clicking (version 52):** with **Auto-switch** and
  **Auto-click** ON and the lock on `DummyPlayer`, clicking the `DummyPlayer2` row at
  4134.129 switched the lock ("Locked: DummyPlayer2 - 21 studs") and the first click came
  15 ms after the row click (4134.161), the next 0.499 s later. In a second re-target back
  to `DummyPlayer`, made 0.030 s after a click (previous click 4152.980, row press
  4153.012), the first click came 0.016 s after the row release (4153.028) and the next
  0.518 s later (4153.546), with no notice.
- **Auto-switch while auto-clicking (version 52):** killing the locked `DummyPlayer` on the
  server at 4198.359 moved the lock to `DummyPlayer2` (status "Locked: DummyPlayer2 -
  21 studs", camera `Scriptable`, `AutoClick = true`) and the first click came 0.068 s
  after the kill (4198.427; previous click 4198.330), then 0.518 s, 0.519 s, and 0.498 s
  apart. Killing `DummyPlayer2` (the last target) at 4215.491 released the lock
  (`Locked = false`, camera `Custom`, status "Ready. Press Q to lock on.") and stopped the
  clicks (last click 4215.228; 0 clicks after the kill through the read 11 s later).
- **Console (versions 51 and 52):** no script errors (the three pre-existing
  `ContentId: rbxassetid://203785492` lines and one Roblox Studio assistant MCP-tool
  notice about resetting the camera type after `execute_luau`).
- **Sources (version 52):** the cloud-saved place (version 52) holds byte-identical
  Studio copies of all seven staged sources (DJB2 hash match on Source: Config 3,926 B,
  Shared 5,660 B, Camera 4,723 B, LiquidGlass 11,099 B, GuiBuilder 20,679 B, GuiClient
  26,099 B, Controller 37,958 B / 3285587042). All seven `src/*.luau` files and
  `loadstring.lua` compile with `luau-compile`; the local mirror of the loader assembled
  a 115,802-byte, 3,311-line bundle that compiled (not run in Play in this revision;
  `loadstring.lua`, Shared, Camera, and LiquidGlass are unchanged; the version 51
  sessions ran with Controller 37,881 B, before the audit fix). The GitHub repo was
  updated after the version 52 checks.
- **Screenshot reviewed (version 51):** a Studio Play view (place version 51) of the panel with the
  **Auto-click** row `ON`, "Locked: DummyPlayer2 - 16 studs", the highlighted lobby row,
  the marker ring, and **RELEASE LOCK**.
- **Not verified:** the executor-only click paths (`VirtualInputManager:SendMouseButtonEvent`,
  `mouse1click`, and `mouse1press`/`mouse1release`; Studio Play refuses them, so only the
  `CreateVirtualInput` path ran live), the "Auto-click unavailable" notice, auto-click in a
  live game with a real second player and real game tools (the probe Tool was
  client-created), a non-colliding decorative part between the camera and the target
  (the solid wall ray hit was observed), and the loader bundle running this revision in
  Play.
