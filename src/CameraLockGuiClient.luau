--!strict
--[[
	CameraLockGuiClient (LocalScript) - StarterGui.CameraLockGui.CameraLockGuiClient
	Owns the movable, collapsible glass panel, the lobby target list (click locks;
	right-click or press-and-hold avoids), the avoid-teammates, auto-switch, and auto-click
	toggles, keybind capture, and the on-screen lock button. Controller state is read from ScreenGui
	attributes and the LockedTarget ObjectValue; requests go through ReplicatedStorage
	bindable events.
]]

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("CameraLockConfig"))
local Shared = require(ReplicatedStorage:WaitForChild("CameraLockShared"))
local LiquidGlass = require(ReplicatedStorage:WaitForChild("CameraLockLiquidGlass"))

local function requireBindable(name: string): BindableEvent
	local instance = ReplicatedStorage:WaitForChild(name, 10)
	if not instance or not instance:IsA("BindableEvent") then
		error(string.format("CameraLockGuiClient: ReplicatedStorage.%s must be a BindableEvent", name))
	end
	return instance :: BindableEvent
end

local toggleRequest = requireBindable("CameraLockToggleRequest")
local targetRequest = requireBindable("CameraLockTargetRequest")

local guiInstance = script.Parent
if not guiInstance or not guiInstance:IsA("ScreenGui") then
	error("CameraLockGuiClient must be a child of a ScreenGui")
end
local gui: ScreenGui = guiInstance
local localPlayer = Players.LocalPlayer

local function requireChild(parent: Instance, name: string, className: string): Instance
	local child = parent:WaitForChild(name)
	if child.ClassName ~= className then
		error(string.format("CameraLockGuiClient: %s must be a %s", name, className))
	end
	return child
end

local injectorPanel = requireChild(gui, "InjectorPanel", "Frame") :: Frame
local header = requireChild(injectorPanel, "Header", "Frame") :: Frame
local collapseButton = requireChild(header, "CollapseButton", "TextButton") :: TextButton
local subtitle = requireChild(injectorPanel, "Subtitle", "TextLabel") :: TextLabel
local injectButton = requireChild(injectorPanel, "InjectButton", "TextButton") :: TextButton
local keyRow = requireChild(injectorPanel, "KeyRow", "Frame") :: Frame
local keybindButton = requireChild(keyRow, "KeybindButton", "TextButton") :: TextButton
local teamRow = requireChild(injectorPanel, "TeamRow", "Frame") :: Frame
local teamToggleButton = requireChild(teamRow, "TeamToggleButton", "TextButton") :: TextButton
local autoRow = requireChild(injectorPanel, "AutoRow", "Frame") :: Frame
local autoToggleButton = requireChild(autoRow, "AutoToggleButton", "TextButton") :: TextButton
local autoClickRow = requireChild(injectorPanel, "AutoClickRow", "Frame") :: Frame
local autoClickToggleButton = requireChild(autoClickRow, "AutoClickToggleButton", "TextButton") :: TextButton
local statusLabel = requireChild(injectorPanel, "StatusLabel", "TextLabel") :: TextLabel
local lobbySection = requireChild(injectorPanel, "LobbySection", "Frame") :: Frame
local playerList = requireChild(lobbySection, "PlayerList", "ScrollingFrame") :: ScrollingFrame
local listLayout = playerList:FindFirstChildOfClass("UIListLayout")
local lockButton = requireChild(gui, "LockButton", "TextButton") :: TextButton
local lockedTargetValue = requireChild(gui, "LockedTarget", "ObjectValue") :: ObjectValue

-- Liquid glass panes behind the panel and the lock button (client-side workspace parts).
-- The glass module drops a pane by itself when its element leaves the game.
LiquidGlass.attach(injectorPanel)
LiquidGlass.attach(lockButton)

local bodyParts: { GuiObject } = { subtitle, injectButton, keyRow, teamRow, autoRow, autoClickRow, statusLabel, lobbySection }

-- Palette tokens (kept in sync with CameraLockGuiBuilder and the authored StarterGui).
local COLOR_ACCENT = Color3.fromRGB(255, 190, 80)
local COLOR_LOCK_TEXT = Color3.fromRGB(255, 208, 110)
local COLOR_DANGER = Color3.fromRGB(255, 105, 105)
local COLOR_DARK_TEXT = Color3.fromRGB(20, 22, 26)
local COLOR_PRIMARY = Color3.fromRGB(245, 248, 255)
local COLOR_READY = Color3.fromRGB(198, 208, 224)
local COLOR_MUTED = Color3.fromRGB(168, 180, 200)
local COLOR_WARN = Color3.fromRGB(255, 186, 130)
local COLOR_BUTTON = Color3.fromRGB(22, 28, 42)
local COLOR_ROW = Color3.fromRGB(255, 255, 255)
local COLOR_ROW_LOCKED = Color3.fromRGB(255, 190, 80)
local COLOR_ROW_AVOIDED = Color3.fromRGB(255, 105, 105)
local COLOR_ROW_STROKE = Color3.fromRGB(255, 255, 255)
local COLOR_AVOIDED_TEXT = Color3.fromRGB(255, 172, 172)

type LobbyEntry = {
	button: TextButton,
	label: TextLabel,
	stroke: UIStroke,
	baseTextColor: Color3,
	isAvoided: boolean,
	character: Model?,
	target: Player | Model,
	longPressFired: boolean,
}

type HoldPress = {
	serial: number,
	target: Player | Model,
	entry: LobbyEntry,
	inputObject: InputObject?,
	startPointer: Vector2,
}

local connections: { RBXScriptConnection } = {}
local lobbyConnections: { RBXScriptConnection } = {}
local watchedPlayers: { [Player]: { RBXScriptConnection } } = {}
local lobbyButtons: { [Instance]: LobbyEntry } = {}
local lastCaptureFinishedAt = -math.huge
local collapsed = false
local dragInput: InputObject? = nil
local dragStartPointer = Vector2.new(0, 0)
local dragStartOffset = Vector2.new(0, 0)
local holdSerial = 0
local activeHold: HoldPress? = nil
local HOLD_CANCEL_DISTANCE = 12

local function getStringAttribute(instance: Instance, name: string): string
	local value = instance:GetAttribute(name)
	return if type(value) == "string" then value else ""
end

local function getNumberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function getBooleanAttribute(instance: Instance, name: string): boolean
	return instance:GetAttribute(name) == true
end

local function getExcludeTeammates(): boolean
	local value = gui:GetAttribute("ExcludeTeammates")
	if type(value) == "boolean" then
		return value
	end
	return Config.ExcludeTeammates
end

local function getAutoSwitch(): boolean
	local value = gui:GetAttribute("AutoSwitch")
	if type(value) == "boolean" then
		return value
	end
	return Config.AutoSwitch
end

local function getAutoClick(): boolean
	local value = gui:GetAttribute("AutoClick")
	if type(value) == "boolean" then
		return value
	end
	return Config.AutoClick
end

local function applyRowStyle(entry: LobbyEntry, isLocked: boolean)
	local button = entry.button
	local stroke = entry.stroke
	local label = entry.label
	if isLocked then
		button.BackgroundColor3 = COLOR_ROW_LOCKED
		button.BackgroundTransparency = 0.8
		stroke.Color = COLOR_ROW_LOCKED
		stroke.Transparency = 0.4
		label.TextColor3 = COLOR_PRIMARY
		label.Font = Enum.Font.GothamBold
	elseif entry.isAvoided then
		button.BackgroundColor3 = COLOR_ROW_AVOIDED
		button.BackgroundTransparency = 0.84
		stroke.Color = COLOR_ROW_AVOIDED
		stroke.Transparency = 0.5
		label.TextColor3 = COLOR_AVOIDED_TEXT
		label.Font = Enum.Font.Gotham
	else
		button.BackgroundColor3 = COLOR_ROW
		button.BackgroundTransparency = 0.9
		stroke.Color = COLOR_ROW_STROKE
		stroke.Transparency = 0.86
		label.TextColor3 = entry.baseTextColor
		label.Font = Enum.Font.Gotham
	end
end

local function updateLobbyHighlight()
	local lockedModel = lockedTargetValue.Value
	local locked = getBooleanAttribute(gui, "Locked")
	for _, entry in lobbyButtons do
		local character = entry.character
		local isLocked = locked and character ~= nil and lockedModel == character
		applyRowStyle(entry, isLocked)
	end
end

local function render()
	local injected = getBooleanAttribute(gui, "Injected")
	local locked = getBooleanAttribute(gui, "Locked")
	local capturing = getBooleanAttribute(gui, "CapturingKey")
	local toggleKey = getStringAttribute(gui, "ToggleKey")
	if toggleKey == "" then
		toggleKey = Config.DefaultToggleKey.Name
	end
	local notice = getStringAttribute(gui, "Notice")
	local targetName = getStringAttribute(gui, "TargetName")
	local targetDistance = getNumberAttribute(gui, "TargetDistance")

	for _, part in bodyParts do
		part.Visible = not collapsed
	end
	collapseButton.Text = if collapsed then "+" else "-"

	keybindButton.Text = if capturing then "Press a key..." else toggleKey
	keybindButton.TextColor3 = if capturing then COLOR_ACCENT else COLOR_PRIMARY

	local excludeTeammates = getExcludeTeammates()
	teamToggleButton.Text = if excludeTeammates then "ON" else "OFF"
	teamToggleButton.BackgroundColor3 = if excludeTeammates then COLOR_ACCENT else COLOR_BUTTON
	teamToggleButton.TextColor3 = if excludeTeammates then COLOR_DARK_TEXT else COLOR_PRIMARY

	local autoSwitch = getAutoSwitch()
	autoToggleButton.Text = if autoSwitch then "ON" else "OFF"
	autoToggleButton.BackgroundColor3 = if autoSwitch then COLOR_ACCENT else COLOR_BUTTON
	autoToggleButton.TextColor3 = if autoSwitch then COLOR_DARK_TEXT else COLOR_PRIMARY

	local autoClick = getAutoClick()
	autoClickToggleButton.Text = if autoClick then "ON" else "OFF"
	autoClickToggleButton.BackgroundColor3 = if autoClick then COLOR_ACCENT else COLOR_BUTTON
	autoClickToggleButton.TextColor3 = if autoClick then COLOR_DARK_TEXT else COLOR_PRIMARY

	injectButton.Text = if injected then "Script Active" else "Inject Script"
	injectButton.Active = not injected
	injectButton.Selectable = not injected
	injectButton.AutoButtonColor = not injected
	injectButton.BackgroundColor3 = if injected then COLOR_BUTTON else COLOR_ACCENT
	injectButton.TextColor3 = if injected then COLOR_MUTED else COLOR_DARK_TEXT

	lockButton.Visible = injected
	if locked then
		lockButton.Text = "RELEASE LOCK"
		lockButton.TextColor3 = COLOR_DANGER
	else
		lockButton.Text = "LOCK ON"
		lockButton.TextColor3 = COLOR_LOCK_TEXT
	end

	if capturing then
		statusLabel.Text = "Press any key. Esc or tap again cancels."
		statusLabel.TextColor3 = COLOR_ACCENT
	elseif not injected then
		statusLabel.Text = "Not injected. Press Inject Script."
		statusLabel.TextColor3 = COLOR_MUTED
	elseif notice ~= "" then
		statusLabel.Text = notice
		statusLabel.TextColor3 = COLOR_WARN
	elseif locked then
		local shownName = if targetName ~= "" then targetName else "target"
		statusLabel.Text = string.format("Locked: %s - %d studs", shownName, math.floor(targetDistance + 0.5))
		statusLabel.TextColor3 = COLOR_ACCENT
	else
		statusLabel.Text = string.format("Ready. Press %s to lock on.", toggleKey)
		statusLabel.TextColor3 = COLOR_READY
	end

	updateLobbyHighlight()
end

local refreshLobby: () -> ()

local function isHoldRelease(hold: HoldPress, inputObject: InputObject): boolean
	local pressInput = hold.inputObject
	if pressInput == nil then
		return false
	end
	if pressInput == inputObject then
		return true
	end
	local pressType = pressInput.UserInputType
	if pressType == Enum.UserInputType.MouseButton1 and inputObject.UserInputType == Enum.UserInputType.MouseButton1 then
		return true
	end
	if pressType == Enum.UserInputType.Gamepad1 and inputObject.UserInputType == Enum.UserInputType.Gamepad1
		and inputObject.KeyCode == pressInput.KeyCode then
		return true
	end
	return false
end

local function isHoldMove(hold: HoldPress, inputObject: InputObject): boolean
	local pressInput = hold.inputObject
	if pressInput == nil then
		return false
	end
	local pressType = pressInput.UserInputType
	if pressType == Enum.UserInputType.MouseButton1 then
		return inputObject.UserInputType == Enum.UserInputType.MouseMovement
	end
	if pressType == Enum.UserInputType.Touch then
		return inputObject == pressInput
	end
	return false
end

local function beginHold(target: Player | Model, entry: LobbyEntry, inputObject: InputObject)
	if activeHold ~= nil then
		return
	end
	holdSerial += 1
	local serial = holdSerial
	activeHold = {
		serial = serial,
		target = target,
		entry = entry,
		inputObject = inputObject,
		startPointer = Vector2.new(inputObject.Position.X, inputObject.Position.Y),
	}
	task.delay(Config.AvoidHoldSeconds, function()
		local hold = activeHold
		if hold == nil or hold.serial ~= serial then
			return
		end
		activeHold = nil
		if entry.button.Parent == nil then
			return
		end
		-- The release of this press must not also count as a click (lock request).
		entry.longPressFired = true
		Shared.toggleAvoided(target)
		refreshLobby()
	end)
end

function refreshLobby()
	activeHold = nil
	local selected = GuiService.SelectedObject
	local selectedTarget: Player | Model? = nil
	if selected ~= nil then
		for target, entry in lobbyButtons do
			if entry.button == selected then
				selectedTarget = target
				break
			end
		end
	end
	local savedCanvas = playerList.CanvasPosition
	for _, connection in lobbyConnections do
		connection:Disconnect()
	end
	table.clear(lobbyConnections)
	table.clear(lobbyButtons)
	for _, child in playerList:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local members = Shared.getLobbyMembers(localPlayer, getExcludeTeammates())
	if #members == 0 then
		local emptyLabel = Instance.new("TextLabel")
		emptyLabel.Name = "EmptyLabel"
		emptyLabel.Size = UDim2.new(1, 0, 0, 24)
		emptyLabel.BackgroundTransparency = 1
		emptyLabel.Font = Enum.Font.Gotham
		emptyLabel.TextSize = 11
		emptyLabel.TextColor3 = COLOR_MUTED
		emptyLabel.TextXAlignment = Enum.TextXAlignment.Left
		emptyLabel.Text = "No one else in the lobby"
		emptyLabel.LayoutOrder = 0
		emptyLabel.Parent = playerList
		return
	end

	for index, member in members do
		local suffix = ""
		local baseTextColor = COLOR_PRIMARY
		if member.isAvoided then
			suffix = "  (avoided)"
			baseTextColor = COLOR_AVOIDED_TEXT
		elseif member.isTeammate then
			suffix = "  (team)"
			baseTextColor = COLOR_MUTED
		elseif member.character == nil or member.humanoid == nil then
			-- Loading or respawning: CharacterAdded / CharacterRemoving refresh this row.
			suffix = "  (not ready)"
			baseTextColor = COLOR_MUTED
		end

		local button = Instance.new("TextButton")
		button.Name = "LobbyTarget" .. tostring(index)
		button.LayoutOrder = index
		button.Size = UDim2.new(1, 0, 0, 24)
		button.Text = ""
		button.AutoButtonColor = true
		button.BackgroundColor3 = COLOR_ROW
		button.BorderSizePixel = 0
		button.Active = true
		button.Selectable = true
		button:SetAttribute("TargetName", member.displayName)

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = button

		local stroke = Instance.new("UIStroke")
		stroke.Color = COLOR_ROW_STROKE
		stroke.Thickness = 1
		stroke.Transparency = 0.86
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = button

		local label = Instance.new("TextLabel")
		label.Name = "Name"
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(8, 0)
		label.Size = UDim2.new(1, -16, 1, 0)
		label.Font = Enum.Font.Gotham
		label.TextSize = 12
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.Text = member.displayName .. suffix
		label.TextColor3 = baseTextColor
		label.Parent = button

		local target = member.target
		local entry: LobbyEntry = {
			button = button,
			label = label,
			stroke = stroke,
			baseTextColor = baseTextColor,
			isAvoided = member.isAvoided,
			character = member.character,
			target = target,
			longPressFired = false,
		}
		table.insert(lobbyConnections, button.Activated:Connect(function()
			if entry.longPressFired then
				return
			end
			targetRequest:Fire(target)
		end))
		-- Right-click, or press and hold a row (touch, mouse left button, or gamepad A while
		-- the row is selected), toggles whether this person is on the manual avoid list.
		table.insert(lobbyConnections, button.InputBegan:Connect(function(inputObject: InputObject)
			local inputType = inputObject.UserInputType
			if inputType == Enum.UserInputType.MouseButton2 then
				Shared.toggleAvoided(target)
				task.defer(refreshLobby)
			elseif inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.Touch then
				beginHold(target, entry, inputObject)
			end
		end))

		button.Parent = playerList
		lobbyButtons[target] = entry
	end

	-- Keep gamepad focus in the list: select the rebuilt row for the same target.
	if selectedTarget ~= nil then
		local reapplied = lobbyButtons[selectedTarget]
		if reapplied ~= nil then
			GuiService.SelectedObject = reapplied.button
		end
	end

	updateLobbyHighlight()

	-- Keep the list's scroll position when rows are rebuilt.
	if listLayout ~= nil then
		task.defer(function()
			if playerList.Parent == nil then
				return
			end
			local maxY = math.max(0, listLayout.AbsoluteContentSize.Y - playerList.AbsoluteWindowSize.Y)
			playerList.CanvasPosition = Vector2.new(0, math.min(savedCanvas.Y, maxY))
		end)
	end
end

local function watchPlayer(otherPlayer: Player)
	if otherPlayer == localPlayer or watchedPlayers[otherPlayer] ~= nil then
		return
	end
	local list: { RBXScriptConnection } = {}
	watchedPlayers[otherPlayer] = list
	table.insert(list, otherPlayer:GetPropertyChangedSignal("Team"):Connect(function()
		refreshLobby()
	end))
	table.insert(list, otherPlayer:GetPropertyChangedSignal("DisplayName"):Connect(function()
		refreshLobby()
	end))
	table.insert(list, otherPlayer.CharacterAdded:Connect(function()
		refreshLobby()
	end))
	table.insert(list, otherPlayer.CharacterRemoving:Connect(function()
		refreshLobby()
	end))
end

local function unwatchPlayer(otherPlayer: Player)
	local list = watchedPlayers[otherPlayer]
	if list == nil then
		return
	end
	for _, connection in list do
		connection:Disconnect()
	end
	watchedPlayers[otherPlayer] = nil
end

local function watchAllPlayers()
	for _, otherPlayer in Players:GetPlayers() do
		if otherPlayer ~= localPlayer then
			watchPlayer(otherPlayer)
		end
	end
end

local function setCapturing(capturing: boolean)
	if not capturing then
		lastCaptureFinishedAt = os.clock()
	end
	gui:SetAttribute("CapturingKey", capturing)
	render()
end

local function isPointerOver(guiObject: GuiObject, pointer: Vector2): boolean
	local topLeft = guiObject.AbsolutePosition
	local size = guiObject.AbsoluteSize
	return pointer.X >= topLeft.X and pointer.X <= topLeft.X + size.X
		and pointer.Y >= topLeft.Y and pointer.Y <= topLeft.Y + size.Y
end

local function getCanvasSize(): Vector2
	local size = gui.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		return size
	end
	local camera = Workspace.CurrentCamera
	return if camera ~= nil then camera.ViewportSize else Vector2.new(1280, 720)
end

local function clampPanelPosition(x: number, y: number): Vector2
	local canvas = getCanvasSize()
	local panelSize = injectorPanel.AbsoluteSize
	local maxX = math.max(0, canvas.X - panelSize.X)
	local maxY = math.max(0, canvas.Y - panelSize.Y)
	return Vector2.new(math.clamp(x, 0, maxX), math.clamp(y, 0, maxY))
end

local function applyPanelPosition(x: number, y: number)
	local clamped = clampPanelPosition(x, y)
	injectorPanel.Position = UDim2.fromOffset(math.floor(clamped.X + 0.5), math.floor(clamped.Y + 0.5))
end

local function reclampPanelSoon()
	task.spawn(function()
		RunService.Heartbeat:Wait()
		if injectorPanel.Parent ~= nil then
			applyPanelPosition(injectorPanel.Position.X.Offset, injectorPanel.Position.Y.Offset)
		end
	end)
end

gui:SetAttribute("ToggleKey", Config.DefaultToggleKey.Name)
gui:SetAttribute("ExcludeTeammates", Config.ExcludeTeammates)
gui:SetAttribute("AutoSwitch", Config.AutoSwitch)
gui:SetAttribute("AutoClick", Config.AutoClick)
gui:SetAttribute("CapturingKey", false)
gui:SetAttribute("InjectRequested", false)
gui:SetAttribute("Injected", false)
gui:SetAttribute("Locked", false)
gui:SetAttribute("TargetName", "")
gui:SetAttribute("TargetDistance", 0)
gui:SetAttribute("Notice", "")
lockedTargetValue.Value = nil
Shared.clearAvoided()

for _, attributeName in { "Injected", "Locked", "TargetName", "TargetDistance", "Notice", "CapturingKey", "ToggleKey", "ExcludeTeammates", "AutoSwitch", "AutoClick" } do
	table.insert(connections, gui:GetAttributeChangedSignal(attributeName):Connect(function()
		render()
	end))
end
table.insert(connections, gui:GetAttributeChangedSignal("ExcludeTeammates"):Connect(function()
	refreshLobby()
end))
table.insert(connections, lockedTargetValue:GetPropertyChangedSignal("Value"):Connect(function()
	updateLobbyHighlight()
end))

table.insert(connections, injectButton.Activated:Connect(function()
	if getBooleanAttribute(gui, "Injected") or getBooleanAttribute(gui, "InjectRequested") then
		return
	end
	gui:SetAttribute("InjectRequested", true)
end))

table.insert(connections, teamToggleButton.Activated:Connect(function()
	gui:SetAttribute("ExcludeTeammates", not getExcludeTeammates())
end))

table.insert(connections, autoToggleButton.Activated:Connect(function()
	gui:SetAttribute("AutoSwitch", not getAutoSwitch())
end))

table.insert(connections, autoClickToggleButton.Activated:Connect(function()
	gui:SetAttribute("AutoClick", not getAutoClick())
end))

table.insert(connections, lockButton.Activated:Connect(function()
	if not getBooleanAttribute(gui, "Injected") then
		return
	end
	toggleRequest:Fire()
end))

table.insert(connections, keybindButton.Activated:Connect(function()
	if getBooleanAttribute(gui, "CapturingKey") then
		setCapturing(false)
		return
	end
	if os.clock() - lastCaptureFinishedAt < 0.2 then
		return
	end
	setCapturing(true)
end))

table.insert(connections, UserInputService.InputBegan:Connect(function(inputObject: InputObject, _gameProcessedEvent: boolean)
	if not getBooleanAttribute(gui, "CapturingKey") then
		return
	end
	if inputObject.KeyCode == Enum.KeyCode.Escape or inputObject.KeyCode == Enum.KeyCode.ButtonB then
		setCapturing(false)
		return
	end
	if inputObject.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	if UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	if inputObject.KeyCode == Enum.KeyCode.Unknown then
		return
	end
	gui:SetAttribute("ToggleKey", inputObject.KeyCode.Name)
	setCapturing(false)
end))

-- Gamepad: hold A on the selected lobby row to toggle avoid (a tap still locks).
table.insert(connections, UserInputService.InputBegan:Connect(function(inputObject: InputObject, _gameProcessedEvent: boolean)
	if inputObject.UserInputType ~= Enum.UserInputType.Gamepad1 or inputObject.KeyCode ~= Enum.KeyCode.ButtonA then
		return
	end
	if getBooleanAttribute(gui, "CapturingKey") then
		return
	end
	local selected = GuiService.SelectedObject
	if selected == nil then
		return
	end
	for _, entry in lobbyButtons do
		if entry.button == selected then
			beginHold(entry.target, entry, inputObject)
			return
		end
	end
end))

table.insert(connections, UserInputService.InputEnded:Connect(function(inputObject: InputObject)
	local hold = activeHold
	if hold ~= nil and isHoldRelease(hold, inputObject) then
		activeHold = nil
	end
end))

-- Scrolling or dragging across a row cancels the hold (no avoid, no change).
table.insert(connections, UserInputService.InputChanged:Connect(function(inputObject: InputObject)
	local hold = activeHold
	if hold == nil or not isHoldMove(hold, inputObject) then
		return
	end
	local current = Vector2.new(inputObject.Position.X, inputObject.Position.Y)
	if (current - hold.startPointer).Magnitude > HOLD_CANCEL_DISTANCE then
		activeHold = nil
	end
end))

table.insert(connections, collapseButton.Activated:Connect(function()
	collapsed = not collapsed
	render()
	reclampPanelSoon()
end))

table.insert(connections, header.InputBegan:Connect(function(inputObject: InputObject)
	if inputObject.UserInputType ~= Enum.UserInputType.MouseButton1 and inputObject.UserInputType ~= Enum.UserInputType.Touch then
		return
	end
	local pointer = Vector2.new(inputObject.Position.X, inputObject.Position.Y)
	if isPointerOver(collapseButton, pointer) then
		return
	end
	dragInput = inputObject
	dragStartPointer = pointer
	dragStartOffset = Vector2.new(injectorPanel.Position.X.Offset, injectorPanel.Position.Y.Offset)
end))

table.insert(connections, UserInputService.InputChanged:Connect(function(inputObject: InputObject)
	if dragInput == nil then
		return
	end
	local isMouseDrag = dragInput.UserInputType == Enum.UserInputType.MouseButton1
	if isMouseDrag then
		if inputObject.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
	elseif inputObject ~= dragInput then
		return
	end
	local current = Vector2.new(inputObject.Position.X, inputObject.Position.Y)
	local delta = current - dragStartPointer
	applyPanelPosition(dragStartOffset.X + delta.X, dragStartOffset.Y + delta.Y)
end))

table.insert(connections, UserInputService.InputEnded:Connect(function(inputObject: InputObject)
	if dragInput == nil then
		return
	end
	if inputObject == dragInput or (dragInput.UserInputType == Enum.UserInputType.MouseButton1 and inputObject.UserInputType == Enum.UserInputType.MouseButton1) then
		dragInput = nil
	end
end))

local camera = Workspace.CurrentCamera
if camera ~= nil then
	table.insert(connections, camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		applyPanelPosition(injectorPanel.Position.X.Offset, injectorPanel.Position.Y.Offset)
	end))
end

watchAllPlayers()
table.insert(connections, Players.PlayerAdded:Connect(function(otherPlayer: Player)
	if otherPlayer ~= localPlayer then
		watchPlayer(otherPlayer)
	end
	refreshLobby()
end))
table.insert(connections, Players.PlayerRemoving:Connect(function(otherPlayer: Player)
	unwatchPlayer(otherPlayer)
	Shared.setAvoided(otherPlayer, false)
	refreshLobby()
end))
table.insert(connections, CollectionService:GetInstanceAddedSignal(Config.TargetTag):Connect(function()
	refreshLobby()
end))
table.insert(connections, CollectionService:GetInstanceRemovedSignal(Config.TargetTag):Connect(function()
	refreshLobby()
end))
table.insert(connections, localPlayer:GetPropertyChangedSignal("Team"):Connect(function()
	refreshLobby()
end))

refreshLobby()
render()
reclampPanelSoon()
