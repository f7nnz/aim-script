--!strict
--[[
	CameraLockGuiBuilder (ModuleScript) - ReplicatedStorage.CameraLockGuiBuilder
	Builds the CameraLockGui ScreenGui hierarchy in code, so the camera-lock interface
	can be added to any place without copying instances by hand.

	Usage (runtime):
		local CameraLockGuiBuilder = require(ReplicatedStorage.CameraLockGuiBuilder)
		local gui = CameraLockGuiBuilder.build(playerGui) -- ScreenGui named "CameraLockGui"

	Usage (Studio, to author the hierarchy in StarterGui):
		require(game.ReplicatedStorage.CameraLockGuiBuilder).build(game.StarterGui)

	loadstring.lua (repo) wires the GUI client and controller to the built ScreenGui
	automatically. For a hand-made Studio setup, add a LocalScript named "CameraLockGuiClient"
	(as a child of the ScreenGui) containing CameraLockGuiClient.luau.

	The look is "liquid glass": translucent panes with a soft top sheen and a light rim.
	The GUI client puts a Glass pane in the workspace behind InjectorPanel and LockButton
	through ReplicatedStorage.CameraLockLiquidGlass; the gradients here keep the panel
	readable when the glass is off (GlassEnabled = false or low graphics quality).
]]

export type CameraLockGuiBuilder = {
	build: (parent: Instance) -> ScreenGui,
	destroyExisting: (parent: Instance) -> (),
}

local CameraLockGuiBuilder = {}

-- Palette tokens (kept in sync with CameraLockGuiClient).
local COLOR_PRIMARY = Color3.fromRGB(245, 248, 255)
local COLOR_SOFT = Color3.fromRGB(198, 208, 224)
local COLOR_MUTED = Color3.fromRGB(168, 180, 200)
local COLOR_ACCENT = Color3.fromRGB(255, 190, 80)
local COLOR_DARK_TEXT = Color3.fromRGB(20, 22, 26)
local COLOR_CHIP = Color3.fromRGB(255, 255, 255)
local COLOR_INSET = Color3.fromRGB(8, 12, 22)
local COLOR_PANEL_BASE = Color3.fromRGB(18, 24, 40)
local COLOR_GLOW = Color3.fromRGB(214, 226, 255)
local COLOR_BUTTON = Color3.fromRGB(22, 28, 44)
local COLOR_SUBTITLE = Color3.fromRGB(212, 221, 236)
local COLOR_LOCK_TEXT = Color3.fromRGB(255, 208, 110)

local function create(className: string, parent: Instance, name: string): any
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = parent
	return instance
end

local function addCorner(parent: Instance, radius: UDim)
	local corner = create("UICorner", parent, "UICorner")
	corner.CornerRadius = radius
end

local function addStroke(
	parent: Instance,
	color: Color3,
	thickness: number,
	transparency: number,
	applyMode: Enum.ApplyStrokeMode
)
	local stroke = create("UIStroke", parent, "UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency
	stroke.ApplyStrokeMode = applyMode
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Enabled = true
	return stroke
end

-- Light rim: bright at the top-left, fading toward the bottom-right.
local function addRim(parent: Instance, thickness: number, bright: number, dim: number)
	local stroke = addStroke(parent, COLOR_CHIP, thickness, 0, Enum.ApplyStrokeMode.Border)
	local gradient = create("UIGradient", stroke, "RimGradient")
	gradient.Rotation = 45
	gradient.Color = ColorSequence.new(COLOR_CHIP)
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, bright),
		NumberSequenceKeypoint.new(0.55, (bright + dim) * 0.5),
		NumberSequenceKeypoint.new(1, dim),
	})
	return stroke
end

-- Glossy pane: white sheen at the top fading into a dark translucent base.
local function addSheen(
	parent: Instance,
	sheenAlpha: number,
	midAlpha: number,
	baseAlpha: number,
	sheenStop: number
)
	local gradient = create("UIGradient", parent, "GlassSheen")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLOR_CHIP),
		ColorSequenceKeypoint.new(sheenStop * 0.5, COLOR_GLOW),
		ColorSequenceKeypoint.new(sheenStop, COLOR_PANEL_BASE),
		ColorSequenceKeypoint.new(1, COLOR_PANEL_BASE),
	})
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sheenAlpha),
		NumberSequenceKeypoint.new(sheenStop * 0.5, midAlpha),
		NumberSequenceKeypoint.new(sheenStop, baseAlpha),
		NumberSequenceKeypoint.new(1, baseAlpha + 0.04),
	})
	return gradient
end

local function makeLabel(parent: Instance, name: string, text: string): TextLabel
	local label = create("TextLabel", parent, name)
	label.AnchorPoint = Vector2.new(0, 0)
	label.Position = UDim2.new(0, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.None
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 1
	label.Visible = true
	label.ZIndex = 1
	label.Text = text
	label.Font = Enum.Font.Gotham
	label.TextTransparency = 0
	label.TextScaled = false
	label.TextWrapped = false
	label.TextTruncate = Enum.TextTruncate.None
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.TextStrokeTransparency = 1
	label.RichText = false
	label.LineHeight = 1
	return label
end

local function makeButton(parent: Instance, name: string, text: string): TextButton
	local button = create("TextButton", parent, name)
	button.AnchorPoint = Vector2.new(0, 0)
	button.Position = UDim2.new(0, 0, 0, 0)
	button.AutomaticSize = Enum.AutomaticSize.None
	button.BackgroundTransparency = 0
	button.BorderSizePixel = 0
	button.Visible = true
	button.ZIndex = 1
	button.Active = true
	button.AutoButtonColor = true
	button.Selectable = true
	button.Text = text
	button.Font = Enum.Font.GothamBold
	button.TextTransparency = 0
	button.TextXAlignment = Enum.TextXAlignment.Center
	button.TextYAlignment = Enum.TextYAlignment.Center
	button.TextScaled = false
	button.TextWrapped = false
	button.TextTruncate = Enum.TextTruncate.None
	button.RichText = false
	return button
end

function CameraLockGuiBuilder.build(parent: Instance): ScreenGui
	-- Rebuilding replaces any earlier copy, so a ScreenGui is never duplicated.
	CameraLockGuiBuilder.destroyExisting(parent)

	local gui = Instance.new("ScreenGui")
	gui.Name = "CameraLockGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 10
	gui.Enabled = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.FullscreenExtension
	gui.ClipToDeviceSafeArea = true

	-- Panel (glass shell) ------------------------------------------------------
	local panel = create("Frame", gui, "InjectorPanel")
	panel.AnchorPoint = Vector2.new(0, 0)
	panel.Position = UDim2.new(0, 16, 0, 16)
	panel.Size = UDim2.new(0, 300, 0, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = COLOR_CHIP
	panel.BackgroundTransparency = 0
	panel.BorderSizePixel = 0
	panel.ClipsDescendants = false
	panel.Visible = true
	panel.ZIndex = 1
	panel.LayoutOrder = 0
	panel.Active = false
	panel.Style = Enum.FrameStyle.Custom
	addCorner(panel, UDim.new(0, 18))
	addSheen(panel, 0.84, 0.95, 0.58, 0.14)
	addRim(panel, 1, 0.3, 0.8)
	local panelPadding = create("UIPadding", panel, "UIPadding")
	panelPadding.PaddingLeft = UDim.new(0, 16)
	panelPadding.PaddingRight = UDim.new(0, 16)
	panelPadding.PaddingTop = UDim.new(0, 14)
	panelPadding.PaddingBottom = UDim.new(0, 14)
	local panelLayout = create("UIListLayout", panel, "UIListLayout")
	panelLayout.Padding = UDim.new(0, 8)
	panelLayout.FillDirection = Enum.FillDirection.Vertical
	panelLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	panelLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	panelLayout.SortOrder = Enum.SortOrder.LayoutOrder
	panelLayout.Wraps = false

	-- Header (drag handle) ---------------------------------------------------
	local header = create("Frame", panel, "Header")
	header.AnchorPoint = Vector2.new(0, 0)
	header.Position = UDim2.new(0, 0, 0, 0)
	header.Size = UDim2.new(1, 0, 0, 26)
	header.AutomaticSize = Enum.AutomaticSize.None
	header.BackgroundTransparency = 1
	header.BorderSizePixel = 0
	header.ClipsDescendants = false
	header.Visible = true
	header.ZIndex = 1
	header.LayoutOrder = 0
	header.Active = true
	header.Style = Enum.FrameStyle.Custom

	local title = makeLabel(header, "Title", "CAMERA LOCK")
	title.Size = UDim2.new(1, -34, 1, 0)
	title.LayoutOrder = 0
	title.Font = Enum.Font.GothamBold
	title.TextSize = 15
	title.TextColor3 = COLOR_PRIMARY
	title.TextStrokeTransparency = 0.7
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextYAlignment = Enum.TextYAlignment.Center

	local collapseButton = makeButton(header, "CollapseButton", "-")
	collapseButton.AnchorPoint = Vector2.new(1, 0.5)
	collapseButton.Position = UDim2.new(1, 0, 0.5, 0)
	collapseButton.Size = UDim2.new(0, 28, 0, 24)
	collapseButton.LayoutOrder = 0
	collapseButton.BackgroundColor3 = COLOR_CHIP
	collapseButton.BackgroundTransparency = 0.86
	collapseButton.Font = Enum.Font.GothamBold
	collapseButton.TextSize = 15
	collapseButton.TextColor3 = COLOR_PRIMARY
	addCorner(collapseButton, UDim.new(0, 8))
	addRim(collapseButton, 1, 0.55, 0.82)

	-- Subtitle ---------------------------------------------------------------
	local subtitle = makeLabel(panel, "Subtitle", "Drag the title bar to move")
	subtitle.Size = UDim2.new(1, 0, 0, 15)
	subtitle.LayoutOrder = 1
	subtitle.TextSize = 12
	subtitle.TextColor3 = COLOR_SUBTITLE
	subtitle.TextStrokeTransparency = 0.6
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextYAlignment = Enum.TextYAlignment.Center

	-- Inject button (primary action) -----------------------------------------
	local injectButton = makeButton(panel, "InjectButton", "Inject Script")
	injectButton.Size = UDim2.new(1, 0, 0, 34)
	injectButton.LayoutOrder = 2
	injectButton.BackgroundColor3 = COLOR_ACCENT
	injectButton.Font = Enum.Font.GothamBold
	injectButton.TextSize = 14
	injectButton.TextColor3 = COLOR_DARK_TEXT
	addCorner(injectButton, UDim.new(0, 11))
	addRim(injectButton, 1, 0.5, 0.78)

	-- Key row ----------------------------------------------------------------
	local keyRow = create("Frame", panel, "KeyRow")
	keyRow.AnchorPoint = Vector2.new(0, 0)
	keyRow.Position = UDim2.new(0, 0, 0, 0)
	keyRow.Size = UDim2.new(1, 0, 0, 30)
	keyRow.AutomaticSize = Enum.AutomaticSize.None
	keyRow.BackgroundTransparency = 1
	keyRow.BorderSizePixel = 0
	keyRow.ClipsDescendants = false
	keyRow.Visible = true
	keyRow.ZIndex = 1
	keyRow.LayoutOrder = 3
	keyRow.Active = false
	keyRow.Style = Enum.FrameStyle.Custom

	local keyCaption = makeLabel(keyRow, "KeyCaption", "Toggle key")
	keyCaption.Size = UDim2.new(1, -100, 1, 0)
	keyCaption.LayoutOrder = 0
	keyCaption.TextSize = 13
	keyCaption.TextColor3 = COLOR_PRIMARY
	keyCaption.TextStrokeTransparency = 0.6
	keyCaption.TextXAlignment = Enum.TextXAlignment.Left
	keyCaption.TextYAlignment = Enum.TextYAlignment.Center

	local keybindButton = makeButton(keyRow, "KeybindButton", "Q")
	keybindButton.AnchorPoint = Vector2.new(1, 0.5)
	keybindButton.Position = UDim2.new(1, 0, 0.5, 0)
	keybindButton.Size = UDim2.new(0, 96, 0, 28)
	keybindButton.LayoutOrder = 0
	keybindButton.BackgroundColor3 = COLOR_CHIP
	keybindButton.BackgroundTransparency = 0.84
	keybindButton.Font = Enum.Font.GothamBold
	keybindButton.TextSize = 13
	keybindButton.TextColor3 = COLOR_PRIMARY
	addCorner(keybindButton, UDim.new(0, 9))
	addRim(keybindButton, 1, 0.55, 0.82)

	-- Avoid-teammates toggle row ---------------------------------------------
	local teamRow = create("Frame", panel, "TeamRow")
	teamRow.AnchorPoint = Vector2.new(0, 0)
	teamRow.Position = UDim2.new(0, 0, 0, 0)
	teamRow.Size = UDim2.new(1, 0, 0, 30)
	teamRow.AutomaticSize = Enum.AutomaticSize.None
	teamRow.BackgroundTransparency = 1
	teamRow.BorderSizePixel = 0
	teamRow.ClipsDescendants = false
	teamRow.Visible = true
	teamRow.ZIndex = 1
	teamRow.LayoutOrder = 4
	teamRow.Active = false
	teamRow.Style = Enum.FrameStyle.Custom

	local teamCaption = makeLabel(teamRow, "TeamCaption", "Avoid teammates")
	teamCaption.Size = UDim2.new(1, -100, 1, 0)
	teamCaption.LayoutOrder = 0
	teamCaption.TextSize = 13
	teamCaption.TextColor3 = COLOR_PRIMARY
	teamCaption.TextStrokeTransparency = 0.6
	teamCaption.TextXAlignment = Enum.TextXAlignment.Left
	teamCaption.TextYAlignment = Enum.TextYAlignment.Center

	local teamToggleButton = makeButton(teamRow, "TeamToggleButton", "ON")
	teamToggleButton.AnchorPoint = Vector2.new(1, 0.5)
	teamToggleButton.Position = UDim2.new(1, 0, 0.5, 0)
	teamToggleButton.Size = UDim2.new(0, 96, 0, 28)
	teamToggleButton.LayoutOrder = 0
	teamToggleButton.BackgroundColor3 = COLOR_ACCENT
	teamToggleButton.BackgroundTransparency = 0.12
	teamToggleButton.Font = Enum.Font.GothamBold
	teamToggleButton.TextSize = 13
	teamToggleButton.TextColor3 = COLOR_DARK_TEXT
	addCorner(teamToggleButton, UDim.new(0, 9))
	addRim(teamToggleButton, 1, 0.5, 0.78)

	-- Auto-switch toggle row -------------------------------------------------
	local autoRow = create("Frame", panel, "AutoRow")
	autoRow.AnchorPoint = Vector2.new(0, 0)
	autoRow.Position = UDim2.new(0, 0, 0, 0)
	autoRow.Size = UDim2.new(1, 0, 0, 30)
	autoRow.AutomaticSize = Enum.AutomaticSize.None
	autoRow.BackgroundTransparency = 1
	autoRow.BorderSizePixel = 0
	autoRow.ClipsDescendants = false
	autoRow.Visible = true
	autoRow.ZIndex = 1
	autoRow.LayoutOrder = 5
	autoRow.Active = false
	autoRow.Style = Enum.FrameStyle.Custom

	local autoCaption = makeLabel(autoRow, "AutoCaption", "Auto-switch")
	autoCaption.Size = UDim2.new(1, -100, 1, 0)
	autoCaption.LayoutOrder = 0
	autoCaption.TextSize = 13
	autoCaption.TextColor3 = COLOR_PRIMARY
	autoCaption.TextStrokeTransparency = 0.6
	autoCaption.TextXAlignment = Enum.TextXAlignment.Left
	autoCaption.TextYAlignment = Enum.TextYAlignment.Center

	local autoToggleButton = makeButton(autoRow, "AutoToggleButton", "OFF")
	autoToggleButton.AnchorPoint = Vector2.new(1, 0.5)
	autoToggleButton.Position = UDim2.new(1, 0, 0.5, 0)
	autoToggleButton.Size = UDim2.new(0, 96, 0, 28)
	autoToggleButton.LayoutOrder = 0
	autoToggleButton.BackgroundColor3 = COLOR_BUTTON
	autoToggleButton.BackgroundTransparency = 0.12
	autoToggleButton.Font = Enum.Font.GothamBold
	autoToggleButton.TextSize = 13
	autoToggleButton.TextColor3 = COLOR_PRIMARY
	addCorner(autoToggleButton, UDim.new(0, 9))
	addRim(autoToggleButton, 1, 0.5, 0.78)

	-- Auto-click toggle row --------------------------------------------------
	local clickRow = create("Frame", panel, "AutoClickRow")
	clickRow.AnchorPoint = Vector2.new(0, 0)
	clickRow.Position = UDim2.new(0, 0, 0, 0)
	clickRow.Size = UDim2.new(1, 0, 0, 30)
	clickRow.AutomaticSize = Enum.AutomaticSize.None
	clickRow.BackgroundTransparency = 1
	clickRow.BorderSizePixel = 0
	clickRow.ClipsDescendants = false
	clickRow.Visible = true
	clickRow.ZIndex = 1
	clickRow.LayoutOrder = 6
	clickRow.Active = false
	clickRow.Style = Enum.FrameStyle.Custom

	local clickCaption = makeLabel(clickRow, "ClickCaption", "Auto-click")
	clickCaption.Size = UDim2.new(1, -100, 1, 0)
	clickCaption.LayoutOrder = 0
	clickCaption.TextSize = 13
	clickCaption.TextColor3 = COLOR_PRIMARY
	clickCaption.TextStrokeTransparency = 0.6
	clickCaption.TextXAlignment = Enum.TextXAlignment.Left
	clickCaption.TextYAlignment = Enum.TextYAlignment.Center

	local clickToggleButton = makeButton(clickRow, "AutoClickToggleButton", "OFF")
	clickToggleButton.AnchorPoint = Vector2.new(1, 0.5)
	clickToggleButton.Position = UDim2.new(1, 0, 0.5, 0)
	clickToggleButton.Size = UDim2.new(0, 96, 0, 28)
	clickToggleButton.LayoutOrder = 0
	clickToggleButton.BackgroundColor3 = COLOR_BUTTON
	clickToggleButton.BackgroundTransparency = 0.12
	clickToggleButton.Font = Enum.Font.GothamBold
	clickToggleButton.TextSize = 13
	clickToggleButton.TextColor3 = COLOR_PRIMARY
	addCorner(clickToggleButton, UDim.new(0, 9))
	addRim(clickToggleButton, 1, 0.5, 0.78)

	-- Status -----------------------------------------------------------------
	local statusLabel = makeLabel(panel, "StatusLabel", "Not injected. Press Inject Script.")
	statusLabel.Size = UDim2.new(1, 0, 0, 16)
	statusLabel.LayoutOrder = 7
	statusLabel.TextSize = 12
	statusLabel.TextColor3 = COLOR_MUTED
	statusLabel.TextStrokeTransparency = 0.72
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.TextYAlignment = Enum.TextYAlignment.Center
	statusLabel.TextTruncate = Enum.TextTruncate.AtEnd

	-- Lobby list -------------------------------------------------------------
	local lobbySection = create("Frame", panel, "LobbySection")
	lobbySection.AnchorPoint = Vector2.new(0, 0)
	lobbySection.Position = UDim2.new(0, 0, 0, 0)
	lobbySection.Size = UDim2.new(1, 0, 0, 148)
	lobbySection.AutomaticSize = Enum.AutomaticSize.None
	lobbySection.BackgroundColor3 = COLOR_INSET
	lobbySection.BackgroundTransparency = 0.58
	lobbySection.BorderSizePixel = 0
	lobbySection.ClipsDescendants = false
	lobbySection.Visible = true
	lobbySection.ZIndex = 1
	lobbySection.LayoutOrder = 8
	lobbySection.Active = false
	lobbySection.Style = Enum.FrameStyle.Custom
	addCorner(lobbySection, UDim.new(0, 12))
	addRim(lobbySection, 1, 0.78, 0.92)
	local lobbyPadding = create("UIPadding", lobbySection, "UIPadding")
	lobbyPadding.PaddingLeft = UDim.new(0, 8)
	lobbyPadding.PaddingRight = UDim.new(0, 8)
	lobbyPadding.PaddingTop = UDim.new(0, 8)
	lobbyPadding.PaddingBottom = UDim.new(0, 8)

	local lobbyTitle = makeLabel(lobbySection, "LobbyTitle", "LOBBY - CLICK TO LOCK")
	lobbyTitle.Size = UDim2.new(1, 0, 0, 14)
	lobbyTitle.LayoutOrder = 0
	lobbyTitle.Font = Enum.Font.GothamBold
	lobbyTitle.TextSize = 11
	lobbyTitle.TextColor3 = COLOR_SOFT
	lobbyTitle.TextXAlignment = Enum.TextXAlignment.Left
	lobbyTitle.TextYAlignment = Enum.TextYAlignment.Center

	local lobbyHint = makeLabel(lobbySection, "LobbyHint", "Hold to avoid")
	lobbyHint.AnchorPoint = Vector2.new(1, 0)
	lobbyHint.Position = UDim2.new(1, 0, 0, 0)
	lobbyHint.Size = UDim2.new(0, 150, 0, 14)
	lobbyHint.TextSize = 10
	lobbyHint.TextColor3 = COLOR_MUTED
	lobbyHint.TextXAlignment = Enum.TextXAlignment.Right
	lobbyHint.TextYAlignment = Enum.TextYAlignment.Center

	local playerList = create("ScrollingFrame", lobbySection, "PlayerList")
	playerList.AnchorPoint = Vector2.new(0, 0)
	playerList.Position = UDim2.new(0, 0, 0, 20)
	playerList.Size = UDim2.new(1, 0, 0, 112)
	playerList.AutomaticSize = Enum.AutomaticSize.None
	playerList.BackgroundTransparency = 1
	playerList.BorderSizePixel = 0
	playerList.ClipsDescendants = true
	playerList.Visible = true
	playerList.ZIndex = 1
	playerList.LayoutOrder = 0
	playerList.Active = false
	playerList.CanvasSize = UDim2.new(0, 0, 0, 0)
	playerList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	playerList.ScrollingDirection = Enum.ScrollingDirection.Y
	playerList.ScrollBarThickness = 3
	playerList.ScrollBarImageColor3 = COLOR_CHIP
	playerList.ScrollBarImageTransparency = 0.55
	playerList.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	playerList.ScrollingEnabled = true

	local listLayout = create("UIListLayout", playerList, "UIListLayout")
	listLayout.Padding = UDim.new(0, 4)
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	listLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Wraps = false

	-- On-screen lock button (glass pill) --------------------------------------
	local lockButton = makeButton(gui, "LockButton", "LOCK ON")
	lockButton.AnchorPoint = Vector2.new(1, 0.5)
	lockButton.Position = UDim2.new(1, -18, 0.5, 0)
	lockButton.Size = UDim2.new(0, 132, 0, 46)
	-- No UIGradient on the button itself: a UIGradient would also tint the button text.
	lockButton.BackgroundColor3 = COLOR_BUTTON
	lockButton.BackgroundTransparency = 0.7
	lockButton.Visible = false
	lockButton.Font = Enum.Font.GothamBold
	lockButton.TextSize = 14
	lockButton.TextColor3 = COLOR_LOCK_TEXT
	lockButton.TextStrokeTransparency = 1
	addCorner(lockButton, UDim.new(0, 23))
	addRim(lockButton, 1, 0.3, 0.78)

	-- Locked target (read by the GUI client for the row highlight) ------------
	local lockedTarget = create("ObjectValue", gui, "LockedTarget")

	-- Default attribute values (the scripts overwrite these at runtime) -------
	gui:SetAttribute("Injected", false)
	gui:SetAttribute("InjectRequested", false)
	gui:SetAttribute("Locked", false)
	gui:SetAttribute("CapturingKey", false)
	gui:SetAttribute("ToggleKey", "Q")
	gui:SetAttribute("ExcludeTeammates", true)
	gui:SetAttribute("AutoSwitch", false)
	gui:SetAttribute("AutoClick", false)
	gui:SetAttribute("TargetName", "")
	gui:SetAttribute("TargetDistance", 0)
	gui:SetAttribute("Notice", "")

	-- Keep references used only for clarity/order; silence unused warnings.
	local _ = lockedTarget

	gui.Parent = parent
	return gui
end

function CameraLockGuiBuilder.destroyExisting(parent: Instance)
	local existing = parent:FindFirstChild("CameraLockGui")
	if existing ~= nil then
		existing:Destroy()
	end
end

return CameraLockGuiBuilder
