--!strict
--[[
	CameraLockConfig (ModuleScript) - ReplicatedStorage.CameraLockConfig
	All tunable settings for the lock-on camera. Shared by the GUI and the controller.
]]

export type CameraLockConfig = {
	-- Target selection
	TargetTag: string,
	IncludeTaggedTargets: boolean,
	ExcludeTeammates: boolean,
	AutoSwitch: boolean,
	AutoClick: boolean,
	NoticeDuration: number,

	-- Input
	DefaultToggleKey: Enum.KeyCode,
	GamepadToggleKey: Enum.KeyCode,
	InputSuppressSeconds: number,
	AvoidHoldSeconds: number,

	-- Auto-click
	AutoClickInterval: number,

	-- Camera framing
	PivotHeight: number,
	TargetFocusHeight: number,
	ShoulderOffset: number,
	CameraLift: number,
	MinBoom: number,
	BaseBoom: number,
	BoomPerStud: number,
	MaxBoom: number,

	-- First person
	FirstPersonDetectDistance: number,

	-- Liquid glass
	GlassEnabled: boolean,
	GlassDepth: number,
	GlassTint: Color3,
	GlassFillTransparency: number,
	GlassTransparency: number,

	-- Target marker
	MarkerColor: Color3,
}

local CameraLockConfig: CameraLockConfig = table.freeze({
	-- Target selection -------------------------------------------------------
	TargetTag = "CameraLockTarget", -- CollectionService tag for player-like NPC targets (optional)
	IncludeTaggedTargets = true,    -- also treat tagged NPC models as targets next to real players
	ExcludeTeammates = true,        -- start state of the panel's "Avoid teammates" toggle
	AutoSwitch = false,             -- start state of the panel's "Auto-switch" toggle (switch to the next closest target when the locked one dies or is lost)
	AutoClick = false,              -- start state of the panel's "Auto-click" toggle (left-click automatically while the locked target is visible)
	NoticeDuration = 3,             -- seconds a status notice stays before it clears

	-- Input ------------------------------------------------------------------
	DefaultToggleKey = Enum.KeyCode.Q,
	GamepadToggleKey = Enum.KeyCode.ButtonR3,
	InputSuppressSeconds = 0.2,     -- ignore toggle briefly after a keybind capture
	AvoidHoldSeconds = 0.5,         -- seconds to hold a lobby row (touch, mouse, or gamepad A) to toggle avoid

	-- Auto-click -------------------------------------------------------------
	AutoClickInterval = 0.5,        -- seconds between left clicks after the first (0.5 = two clicks per second)

	-- Camera framing ---------------------------------------------------------
	PivotHeight = 1.7,              -- studs above the player's HumanoidRootPart
	TargetFocusHeight = 1.2,        -- fallback head height above the target root (used only when no Head part exists)
	ShoulderOffset = 2.2,           -- studs to the player's right
	CameraLift = 0.6,               -- extra studs above the pivot
	MinBoom = 9.0,                  -- closest framing distance behind the player
	BaseBoom = 9.5,                 -- framing distance at zero separation
	BoomPerStud = 0.09,             -- extra boom per stud of player-target distance
	MaxBoom = 16.0,                 -- furthest framing distance behind the player

	-- First person -------------------------------------------------------------
	FirstPersonDetectDistance = 0.8, -- camera-to-eye distance (studs) that counts as first person when locking

	-- Liquid glass -------------------------------------------------------------
	GlassEnabled = true,            -- glass panes behind the panel and lock button (high graphics only)
	GlassDepth = 2,                 -- studs in front of the camera where the glass panes sit
	GlassTint = Color3.fromRGB(10, 14, 24), -- Highlight tint of the glass
	GlassFillTransparency = 0.66,   -- Highlight fill transparency (lower = darker tint, 1 = no tint)
	GlassTransparency = 2.0,        -- Glass material transparency; values above 1 bend light (refraction)

	-- Target marker ----------------------------------------------------------
	MarkerColor = Color3.fromRGB(255, 196, 84),
})

return CameraLockConfig
