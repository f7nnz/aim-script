--!strict
--[[
	CameraLockGuiBuilder (ModuleScript) - ReplicatedStorage.CameraLockGuiBuilder
	Builds the CameraLockGui ScreenGui hierarchy in code, so the camera-lock interface
	can be recreated in any game without copying instances by hand.

	Returns the CameraLockGui ScreenGui (parented to the given parent, normally
	the LocalPlayer's PlayerGui or StarterGui). The screen still needs its logic
	LocalScript named CameraLockGuiClient as a child of CameraLockGui.
]]

local CameraLockGuiBuilder = {}

local function make(className: string, properties: { [string]: any }, children: { Instance }?): Instance
	local instance = Instance.new(className)
	for key, value in properties do
		if key ~= "Parent" then
			(instance :: any)[key] = value
		end
	end
	if children ~= nil then
		for _, child in children do
			child.Parent = instance
		end
	end
	local parent = properties.Parent
	if parent ~= nil then
		instance.Parent = parent
	end
	return instance
end

local function corner(radius: number, parent: Instance): Instance
	return make("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent }, {})
end

local function outline(color: Color3, transparency: number, parent: Instance): Instance
	return make("UIStroke", { Color = color, Transparency = transparency, Thickness = 1, Parent = parent }, {})
end

local function padding(parent: Instance, top: number, right: number, bottom: number, left: number): Instance
	return make("UIPadding", {
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, right),
		PaddingBottom = UDim.new(0, bottom),
		PaddingLeft = UDim.new(0, left),
		Parent = parent,
	}, {})
end

function CameraLockGuiBuilder.build(parent: Instance): ScreenGui
	local gui = make("ScreenGui", {
		Name = "CameraLockGui",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true,
		DisplayOrder = 10,
		Parent = parent,
	}, {}) :: ScreenGui

	gui:SetAttribute("LobbyTargets", "")
	gui:SetAttribute("LobbyReady", "")
	gui:SetAttribute("LobbyTeammates", "")
	gui:SetAttribute("InjectRequested", false)
	gui:SetAttribute("Locked", false)
	gui:SetAttribute("LockedCharacterName", "")
	gui:SetAttribute("LockedTargetLabel", "")
	gui:SetAttribute("LockedTargetIsPlayer", false)
	gui:SetAttribute("LockedKeyName", "Q")
	gui:SetAttribute("Rebinding", false)
	gui:SetAttribute("StatusText", "")
	gui:SetAttribute("NoticeText", "")

	local panel = make("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(26, 26, 30),
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Active = true,
		Parent = gui,
	}, {})
	corner(10, panel)
	outline(Color3.fromRGB(255, 196, 84), 0.55, panel)
	padding(panel, 16, 16, 14, 14)

	local layout = make("UIListLayout", {
		Name = "Layout",
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		Padding = UDim.new(0, 8),
		Parent = panel,
	}, {})
	layout:SetAttribute("PanelDragHandle", false)

	make("TextLabel", {
		Name = "Title",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = "CAMERA LOCK",
		TextSize = 13,
		TextColor3 = Color3.fromRGB(255, 196, 84),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = panel,
	}, {})

	make("TextLabel", {
		Name = "Status",
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 16),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Text = "Wait for the script to inject.",
		TextSize = 13,
		TextColor3 = Color3.fromRGB(232, 232, 236),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = panel,
	}, {})

	local targetRow = make("Frame", {
		Name = "TargetRow",
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {})

	make("Frame", {
		Name = "Swatch",
		Position = UDim2.fromOffset(0, 6),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Color3.fromRGB(255, 196, 84),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Parent = targetRow,
	}, {})

	make("TextLabel", {
		Name = "TargetName",
		Position = UDim2.fromOffset(20, 0),
		Size = UDim2.new(1, -20, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Text = "Target",
		TextSize = 13,
		TextColor3 = Color3.fromRGB(232, 232, 236),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = targetRow,
	}, {})

	local keyRow = make("Frame", {
		Name = "KeyRow",
		LayoutOrder = 4,
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {})

	make("TextLabel", {
		Name = "KeyLabel",
		Size = UDim2.new(1, -64, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Text = "Lock key",
		TextSize = 13,
		TextColor3 = Color3.fromRGB(150, 150, 158),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = keyRow,
	}, {})

	local keyButton = make("TextButton", {
		Name = "KeyButton",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(64, 24),
		BackgroundColor3 = Color3.fromRGB(44, 44, 50),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		Text = "Q",
		TextSize = 12,
		TextColor3 = Color3.fromRGB(232, 232, 236),
		TextWrapped = true,
		AutoButtonColor = true,
		Parent = keyRow,
	}, {})
	corner(6, keyButton)
	keyButton:SetAttribute("LockKeyButton", true)

	local lockButton = make("TextButton", {
		Name = "LockButton",
		LayoutOrder = 5,
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = Color3.fromRGB(255, 196, 84),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		Text = "LOCK ON",
		TextSize = 14,
		TextColor3 = Color3.fromRGB(24, 24, 28),
		AutoButtonColor = true,
		Parent = panel,
	}, {})
	corner(8, lockButton)
	lockButton:SetAttribute("CameraLockToggleButton", true)

	make("TextLabel", {
		Name = "Notice",
		LayoutOrder = 6,
		Size = UDim2.new(1, 0, 0, 16),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Text = "",
		TextSize = 12,
		TextColor3 = Color3.fromRGB(255, 196, 84),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = panel,
	}, {})

	local lobbyList = make("ScrollingFrame", {
		Name = "PlayerList",
		LayoutOrder = 7,
		Size = UDim2.new(1, 0, 0, 112),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Color3.fromRGB(255, 196, 84),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
		ClipsDescendants = true,
		Parent = panel,
	}, {})

	make("UIListLayout", {
		Name = "ListLayout",
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		Padding = UDim.new(0, 4),
		Parent = lobbyList,
	}, {})

	local lockedTarget = make("Frame", {
		Name = "LockedTarget",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	}, {})

	local lockedRing = make("Frame", {
		Name = "Ring",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(58, 58),
		BackgroundTransparency = 1,
		Parent = lockedTarget,
	}, {})
	make("UICorner", { CornerRadius = UDim.new(1, 0), Parent = lockedRing }, {})
	outline(Color3.fromRGB(255, 196, 84), 0.25, lockedRing)

	local lockedDot = make("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = Color3.fromRGB(255, 196, 84),
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Parent = lockedTarget,
	}, {})
	make("UICorner", { CornerRadius = UDim.new(1, 0), Parent = lockedDot }, {})

	make("TextLabel", {
		Name = "Distance",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 40),
		Size = UDim2.fromOffset(72, 16),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = "",
		TextSize = 12,
		TextColor3 = Color3.fromRGB(255, 196, 84),
		TextStrokeTransparency = 0.35,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = lockedTarget,
	}, {})

	return gui
end

return CameraLockGuiBuilder
