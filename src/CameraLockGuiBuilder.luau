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
]]

export type CameraLockGuiBuilder = {
	build: (parent: Instance) -> ScreenGui,
	destroyExisting: (parent: Instance) -> (),
}

local CameraLockGuiBuilder = {}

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

	-- Panel ------------------------------------------------------------------
	local panel = create("Frame", gui, "InjectorPanel")
	panel.AnchorPoint = Vector2.new(0, 0)
	panel.Position = UDim2.new(0, 16, 0, 16)
	panel.Size = UDim2.new(0, 300, 0, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = Color3.fromRGB(18, 21, 27)
	panel.BackgroundTransparency = 0.06
	panel.BorderSizePixel = 0
	panel.ClipsDescendants = false
	panel.Visible = true
	panel.ZIndex = 1
	panel.LayoutOrder = 0
	panel.Active = false
	panel.Style = Enum.FrameStyle.Custom
	addCorner(panel, UDim.new(0, 12))
	addStroke(panel, Color3.fromRGB(58, 66, 82), 1, 0.35, Enum.ApplyStrokeMode.Contextual)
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
	title.TextColor3 = Color3.fromRGB(240, 243, 248)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextYAlignment = Enum.TextYAlignment.Center

	local collapseButton = makeButton(header, "CollapseButton", "-")
	collapseButton.AnchorPoint = Vector2.new(1, 0.5)
	collapseButton.Position = UDim2.new(1, 0, 0.5, 0)
	collapseButton.Size = UDim2.new(0, 28, 0, 24)
	collapseButton.LayoutOrder = 0
	collapseButton.BackgroundColor3 = Color3.fromRGB(44, 51, 64)
	collapseButton.Font = Enum.Font.GothamBold
	collapseButton.TextSize = 15
	collapseButton.TextColor3 = Color3.fromRGB(240, 243, 248)
	addCorner(collapseButton, UDim.new(0, 6))
	addStroke(collapseButton, Color3.fromRGB(96, 108, 132), 1, 0.25, Enum.ApplyStrokeMode.Contextual)

	-- Subtitle ---------------------------------------------------------------
	local subtitle = makeLabel(panel, "Subtitle", "Drag the title bar to move")
	subtitle.Size = UDim2.new(1, 0, 0, 15)
	subtitle.LayoutOrder = 1
	subtitle.TextSize = 12
	subtitle.TextColor3 = Color3.fromRGB(145, 156, 173)
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextYAlignment = Enum.TextYAlignment.Center

	-- Inject button ----------------------------------------------------------
	local injectButton = makeButton(panel, "InjectButton", "Inject Script")
	injectButton.Size = UDim2.new(1, 0, 0, 34)
	injectButton.LayoutOrder = 2
	injectButton.BackgroundColor3 = Color3.fromRGB(255, 190, 80)
	injectButton.Font = Enum.Font.GothamBold
	injectButton.TextSize = 14
	injectButton.TextColor3 = Color3.fromRGB(20, 22, 26)
	addCorner(injectButton, UDim.new(0, 8))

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
	keyCaption.TextColor3 = Color3.fromRGB(220, 226, 235)
	keyCaption.TextXAlignment = Enum.TextXAlignment.Left
	keyCaption.TextYAlignment = Enum.TextYAlignment.Center

	local keybindButton = makeButton(keyRow, "KeybindButton", "Q")
	keybindButton.AnchorPoint = Vector2.new(1, 0.5)
	keybindButton.Position = UDim2.new(1, 0, 0.5, 0)
	keybindButton.Size = UDim2.new(0, 96, 0, 28)
	keybindButton.LayoutOrder = 0
	keybindButton.BackgroundColor3 = Color3.fromRGB(44, 51, 64)
	keybindButton.Font = Enum.Font.GothamBold
	keybindButton.TextSize = 13
	keybindButton.TextColor3 = Color3.fromRGB(240, 243, 248)
	addCorner(keybindButton, UDim.new(0, 7))
	addStroke(keybindButton, Color3.fromRGB(96, 108, 132), 1, 0.25, Enum.ApplyStrokeMode.Contextual)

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
	teamCaption.TextColor3 = Color3.fromRGB(220, 226, 235)
	teamCaption.TextXAlignment = Enum.TextXAlignment.Left
	teamCaption.TextYAlignment = Enum.TextYAlignment.Center

	local teamToggleButton = makeButton(teamRow, "TeamToggleButton", "ON")
	teamToggleButton.AnchorPoint = Vector2.new(1, 0.5)
	teamToggleButton.Position = UDim2.new(1, 0, 0.5, 0)
	teamToggleButton.Size = UDim2.new(0, 96, 0, 28)
	teamToggleButton.LayoutOrder = 0
	teamToggleButton.BackgroundColor3 = Color3.fromRGB(255, 190, 80)
	teamToggleButton.Font = Enum.Font.GothamBold
	teamToggleButton.TextSize = 13
	teamToggleButton.TextColor3 = Color3.fromRGB(20, 22, 26)
	addCorner(teamToggleButton, UDim.new(0, 7))
	addStroke(teamToggleButton, Color3.fromRGB(96, 108, 132), 1, 0.25, Enum.ApplyStrokeMode.Contextual)

	-- Status -----------------------------------------------------------------
	local statusLabel = makeLabel(panel, "StatusLabel", "Not injected. Press Inject Script.")
	statusLabel.Size = UDim2.new(1, 0, 0, 16)
	statusLabel.LayoutOrder = 5
	statusLabel.TextSize = 12
	statusLabel.TextColor3 = Color3.fromRGB(145, 156, 173)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.TextYAlignment = Enum.TextYAlignment.Center
	statusLabel.TextTruncate = Enum.TextTruncate.AtEnd

	-- Lobby list -------------------------------------------------------------
	local lobbySection = create("Frame", panel, "LobbySection")
	lobbySection.AnchorPoint = Vector2.new(0, 0)
	lobbySection.Position = UDim2.new(0, 0, 0, 0)
	lobbySection.Size = UDim2.new(1, 0, 0, 148)
	lobbySection.AutomaticSize = Enum.AutomaticSize.None
	lobbySection.BackgroundColor3 = Color3.fromRGB(27, 32, 42)
	lobbySection.BackgroundTransparency = 0
	lobbySection.BorderSizePixel = 0
	lobbySection.ClipsDescendants = false
	lobbySection.Visible = true
	lobbySection.ZIndex = 1
	lobbySection.LayoutOrder = 6
	lobbySection.Active = false
	lobbySection.Style = Enum.FrameStyle.Custom
	addCorner(lobbySection, UDim.new(0, 8))
	addStroke(lobbySection, Color3.fromRGB(58, 66, 82), 1, 0.45, Enum.ApplyStrokeMode.Border)
	local lobbyPadding = create("UIPadding", lobbySection, "UIPadding")
	lobbyPadding.PaddingLeft = UDim.new(0, 8)
	lobbyPadding.PaddingRight = UDim.new(0, 8)
	lobbyPadding.PaddingTop = UDim.new(0, 8)
	lobbyPadding.PaddingBottom = UDim.new(0, 8)

	local lobbyTitle = makeLabel(lobbySection, "LobbyTitle", "LOBBY - CLICK A NAME TO LOCK ON")
	lobbyTitle.Size = UDim2.new(1, 0, 0, 14)
	lobbyTitle.LayoutOrder = 0
	lobbyTitle.Font = Enum.Font.GothamBold
	lobbyTitle.TextSize = 11
	lobbyTitle.TextColor3 = Color3.fromRGB(145, 156, 173)
	lobbyTitle.TextXAlignment = Enum.TextXAlignment.Left
	lobbyTitle.TextYAlignment = Enum.TextYAlignment.Center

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
	playerList.ScrollBarImageColor3 = Color3.fromRGB(96, 108, 132)
	playerList.ScrollBarImageTransparency = 0
	playerList.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	playerList.ScrollingEnabled = true

	local listLayout = create("UIListLayout", playerList, "UIListLayout")
	listLayout.Padding = UDim.new(0, 4)
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	listLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Wraps = false

	-- On-screen lock button --------------------------------------------------
	local lockButton = makeButton(gui, "LockButton", "LOCK ON")
	lockButton.AnchorPoint = Vector2.new(1, 0.5)
	lockButton.Position = UDim2.new(1, -18, 0.5, 0)
	lockButton.Size = UDim2.new(0, 128, 0, 46)
	lockButton.BackgroundColor3 = Color3.fromRGB(255, 190, 80)
	lockButton.Visible = false
	lockButton.Font = Enum.Font.GothamBold
	lockButton.TextSize = 14
	lockButton.TextColor3 = Color3.fromRGB(20, 22, 26)
	addCorner(lockButton, UDim.new(0, 10))
	addStroke(lockButton, Color3.fromRGB(18, 21, 27), 1, 0.55, Enum.ApplyStrokeMode.Contextual)

	-- Locked target (read by the GUI client for the row highlight) ------------
	local lockedTarget = create("ObjectValue", gui, "LockedTarget")

	-- Default attribute values (the scripts overwrite these at runtime) -------
	gui:SetAttribute("Injected", false)
	gui:SetAttribute("InjectRequested", false)
	gui:SetAttribute("Locked", false)
	gui:SetAttribute("CapturingKey", false)
	gui:SetAttribute("ToggleKey", "Q")
	gui:SetAttribute("ExcludeTeammates", true)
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
