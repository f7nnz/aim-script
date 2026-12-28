--!strict
-- CameraLockController (LocalScript) - StarterPlayer.StarterPlayerScripts.CameraLockController
-- Dormant until InjectRequested. Locks the closest target (or a lobby pick) until release.
-- Skips teammates (while Avoid teammates is ON) and manually avoided targets.
-- Auto-click (while ON) left-clicks the locked target when it is visible on screen.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("CameraLockConfig"))
local Shared = require(ReplicatedStorage:WaitForChild("CameraLockShared"))
local CameraRig = require(ReplicatedStorage:WaitForChild("CameraLockCamera"))
local LiquidGlass = require(ReplicatedStorage:WaitForChild("CameraLockLiquidGlass"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local guiInstance = playerGui:WaitForChild("CameraLockGui", 10)
if not guiInstance or not guiInstance:IsA("ScreenGui") then
	error("CameraLockController: PlayerGui.CameraLockGui was not found")
end
local gui: ScreenGui = guiInstance

local function requireBindable(name: string): BindableEvent
	local instance = ReplicatedStorage:WaitForChild(name, 10)
	if not instance or not instance:IsA("BindableEvent") then
		error(string.format("CameraLockController: ReplicatedStorage.%s was not found", name))
	end
	return instance :: BindableEvent
end

local toggleRequest = requireBindable("CameraLockToggleRequest")
local targetRequest = requireBindable("CameraLockTargetRequest")

local lockedTargetValueInstance = gui:WaitForChild("LockedTarget", 10)
if not lockedTargetValueInstance or not lockedTargetValueInstance:IsA("ObjectValue") then
	error("CameraLockController: CameraLockGui.LockedTarget must be an ObjectValue")
end
local lockedTargetValue: ObjectValue = lockedTargetValueInstance

-- Constants
local ACTION_TOGGLE = "CameraLock.Toggle"
local RENDER_BINDING = "CameraLock.Render"
local RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 1
local UPDATE_INTERVAL = 0.1
local EPSILON = 1e-3
local MAX_TURN_PITCH = math.rad(80)
local AUTO_CLICK_INTERVAL = math.max(Config.AutoClickInterval, 0.05)

-- Types
type TargetInfo = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	player: Player?,
	displayName: string,
	worldDistance: number,
}

type BodyTilt = {
	joint: AnimationConstraint | Motor6D,
	attachment: Attachment?,
	baseAttachmentCFrame: CFrame?,
}

type SavedState = {
	cameraType: Enum.CameraType,
	cameraSubject: Instance?,
	autoRotate: boolean,
	humanoid: Humanoid,
	bodyTilt: BodyTilt?,
	firstPerson: boolean,
}

-- State
local lockActive = false
local lockedCharacter: Model? = nil
local lockedHumanoid: Humanoid? = nil
local lockedRoot: BasePart? = nil
local currentTarget: TargetInfo? = nil
local savedState: SavedState? = nil
local lockFirstPerson = false
local sessionConnections: { RBXScriptConnection } = {}
local targetConnections: { RBXScriptConnection } = {}
local injectConnections: { RBXScriptConnection } = {}
local renderBound = false
local markerBillboard: BillboardGui? = nil
local markerDistanceLabel: TextLabel? = nil
local currentWorldDistance = 0
local lastPublishedDistance = -1
local markerUpdateTimer = 0
local suppressUntil = 0
local toggleKeyCode: Enum.KeyCode = Config.DefaultToggleKey
local excludeTeammates: boolean = Config.ExcludeTeammates
local autoSwitch: boolean = Config.AutoSwitch
local autoClick: boolean = Config.AutoClick
local captureWasActive = false
local injected = false
local noticeToken = 0
local autoClickVisible = false
local autoClickCooldown = 0
local autoClickWarned = false
local autoClickRayParams: RaycastParams? = nil
local clickSenderKind: string? = nil
local virtualInputObject: any = nil

local function resetAutoClickCadence()
	autoClickVisible = false
	autoClickCooldown = 0
end

-- Pure helpers
local function parseKeyCode(name: string): Enum.KeyCode?
	local ok, value = pcall(function()
		return (Enum.KeyCode :: any)[name]
	end)
	if ok and typeof(value) == "EnumItem" and (value :: any).EnumType == Enum.KeyCode then
		return value :: Enum.KeyCode
	end
	return nil
end

local function getLocalCharacter(): Model?
	local character = player.Character
	if character ~= nil and character.Parent ~= nil then
		return character
	end
	return nil
end

local function getHumanoid(character: Model): Humanoid?
	return character:FindFirstChildOfClass("Humanoid")
end

local function getRoot(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	local primary = character.PrimaryPart
	if primary ~= nil and primary:IsA("BasePart") then
		return primary
	end
	return nil
end

local function findBodyTilt(character: Model, root: BasePart): BodyTilt?
	for _, descendant in character:GetDescendants() do
		if descendant.Name == "Root" or descendant.Name == "RootJoint" then
			if descendant:IsA("AnimationConstraint") then
				local attachment = descendant.Attachment0
				if attachment ~= nil and attachment.Parent == root then
					return { joint = descendant, attachment = attachment, baseAttachmentCFrame = attachment.CFrame }
				end
			elseif descendant:IsA("Motor6D") and descendant.Part0 == root then
				return { joint = descendant, attachment = nil, baseAttachmentCFrame = nil }
			end
		end
	end
	return nil
end

local function applyBodyTilt(tilt: BodyTilt?, pitch: number)
	if tilt == nil then
		return
	end
	local joint = tilt.joint
	if joint.Parent == nil then
		return
	end
	if joint:IsA("AnimationConstraint") then
		local attachment = tilt.attachment
		local baseFrame = tilt.baseAttachmentCFrame
		if attachment ~= nil and baseFrame ~= nil and attachment.Parent ~= nil then
			attachment.CFrame = baseFrame * CFrame.Angles(pitch, 0, 0)
		end
	else
		joint.Transform = CFrame.Angles(pitch, 0, 0)
	end
end

local function resetBodyTilt(tilt: BodyTilt?)
	if tilt == nil then
		return
	end
	local joint = tilt.joint
	if joint.Parent == nil then
		return
	end
	if joint:IsA("AnimationConstraint") then
		local attachment = tilt.attachment
		local baseFrame = tilt.baseAttachmentCFrame
		if attachment ~= nil and baseFrame ~= nil and attachment.Parent ~= nil then
			attachment.CFrame = baseFrame
		end
	else
		joint.Transform = CFrame.identity
	end
end

local function disconnectAll(connections: { RBXScriptConnection })
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

-- Target selection
local function getTargetHeadPosition(target: TargetInfo): Vector3
	local head = target.character:FindFirstChild("Head")
	if head ~= nil and head:IsA("BasePart") then
		return head.Position
	end
	return target.root.Position + Vector3.new(0, Config.TargetFocusHeight, 0)
end

local function buildTarget(character: Model, targetPlayer: Player?, localCharacter: Model, localRoot: BasePart): TargetInfo?
	if character == localCharacter or not character:IsDescendantOf(Workspace) then
		return nil
	end
	local humanoid = getHumanoid(character)
	local root = getRoot(character)
	if humanoid == nil or root == nil or humanoid.Health <= 0 then
		return nil
	end
	return {
		character = character,
		humanoid = humanoid,
		root = root,
		player = targetPlayer,
		displayName = Shared.getDisplayName(targetPlayer, humanoid, character),
		worldDistance = (root.Position - localRoot.Position).Magnitude,
	}
end

local function gatherTargets(localCharacter: Model, localRoot: BasePart): { TargetInfo }
	local targets: { TargetInfo } = {}
	for _, member in Shared.getLobbyMembers(player, excludeTeammates) do
		local character = member.character
		local humanoid = member.humanoid
		local root = member.root
		if member.isReady and character ~= nil and humanoid ~= nil and root ~= nil and character ~= localCharacter then
			table.insert(targets, {
				character = character,
				humanoid = humanoid,
				root = root,
				player = member.player,
				displayName = member.displayName,
				worldDistance = (root.Position - localRoot.Position).Magnitude,
			})
		end
	end
	return targets
end

local function findClosestTarget(localCharacter: Model, localRoot: BasePart, excludeCharacter: Model?): TargetInfo?
	local best: TargetInfo? = nil
	for _, target in gatherTargets(localCharacter, localRoot) do
		if target.character ~= excludeCharacter and (best == nil or target.worldDistance < best.worldDistance - EPSILON) then
			best = target
		end
	end
	return best
end

local function resolveTargetRequest(requested: Instance?, localCharacter: Model, localRoot: BasePart): (TargetInfo?, string?)
	if requested == nil then
		return nil, "Cannot lock: target unavailable"
	end
	if requested:IsA("Player") then
		if requested == player then
			return nil, "Cannot lock: that is you"
		end
		if requested.Parent ~= Players then
			return nil, "Cannot lock: target left"
		end
		if Shared.isAvoided(requested) then
			return nil, "Cannot lock: avoided"
		end
		if Shared.isTeammate(player, requested, excludeTeammates) then
			return nil, "Cannot lock: teammate"
		end
		local character = requested.Character
		if character == nil or not character:IsDescendantOf(Workspace) then
			return nil, "Cannot lock: target not ready"
		end
		local humanoid = getHumanoid(character)
		local root = getRoot(character)
		if humanoid == nil or root == nil then
			return nil, "Cannot lock: target not ready"
		end
		if humanoid.Health <= 0 then
			return nil, "Cannot lock: target defeated"
		end
		local built = buildTarget(character, requested, localCharacter, localRoot)
		if built == nil then
			return nil, "Cannot lock: target unavailable"
		end
		return built, nil
	end
	if requested:IsA("Model") then
		if requested == localCharacter then
			return nil, "Cannot lock: that is you"
		end
		if Shared.isAvoided(requested) then
			return nil, "Cannot lock: avoided"
		end
		if not requested:IsDescendantOf(Workspace) then
			return nil, "Cannot lock: target unavailable"
		end
		local humanoid = getHumanoid(requested)
		local root = getRoot(requested)
		if humanoid == nil or root == nil then
			return nil, "Cannot lock: target unavailable"
		end
		local targetPlayer = Players:GetPlayerFromCharacter(requested)
		if targetPlayer ~= nil then
			if targetPlayer == player then
				return nil, "Cannot lock: that is you"
			end
			if targetPlayer.Parent ~= Players then
				return nil, "Cannot lock: target left"
			end
			if Shared.isAvoided(targetPlayer) then
				return nil, "Cannot lock: avoided"
			end
			if Shared.isTeammate(player, targetPlayer, excludeTeammates) then
				return nil, "Cannot lock: teammate"
			end
			if targetPlayer.Character ~= requested then
				return nil, "Cannot lock: target unavailable"
			end
		elseif not Config.IncludeTaggedTargets or not CollectionService:HasTag(requested, Config.TargetTag) then
			return nil, "Cannot lock: target unavailable"
		end
		if humanoid.Health <= 0 then
			return nil, "Cannot lock: target defeated"
		end
		local built = buildTarget(requested, targetPlayer, localCharacter, localRoot)
		if built == nil then
			return nil, "Cannot lock: target unavailable"
		end
		return built, nil
	end
	return nil, "Cannot lock: target unavailable"
end

local function getTargetInvalidReason(target: TargetInfo): (string?, boolean)
	if target.character.Parent == nil or not target.character:IsDescendantOf(Workspace) then
		return "Lock released: target lost", true
	end
	if target.root.Parent == nil or target.humanoid.Parent == nil then
		return "Lock released: target lost", true
	end
	if target.humanoid.Health <= 0 then
		return "Lock released: target defeated", true
	end
	if target.player ~= nil then
		if target.player.Parent ~= Players then
			return "Lock released: target left", true
		end
		if target.player.Character ~= target.character then
			return "Lock released: target lost", true
		end
		if Shared.isAvoided(target.player) then
			return "Lock released: avoided", false
		end
		if Shared.isTeammate(player, target.player, excludeTeammates) then
			return "Lock released: teammate", false
		end
	elseif Shared.isAvoided(target.character) then
		return "Lock released: avoided", false
	elseif not Config.IncludeTaggedTargets or not CollectionService:HasTag(target.character, Config.TargetTag) then
		return "Lock released: target lost", true
	end
	return nil, false
end

-- Marker
local function destroyMarker()
	if markerBillboard ~= nil then
		markerBillboard:Destroy()
	end
	markerBillboard = nil
	markerDistanceLabel = nil
end

local function createMarker(target: TargetInfo, worldDistance: number)
	destroyMarker()
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "CameraLockMarker"
	billboard.AlwaysOnTop = false
	billboard.LightInfluence = 0
	billboard.Size = UDim2.fromOffset(168, 108)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 2.7, 0)
	billboard.Adornee = target.root

	local ring = Instance.new("Frame")
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(52, 52)
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel = 0
	local ringCorner = Instance.new("UICorner")
	ringCorner.CornerRadius = UDim.new(1, 0)
	ringCorner.Parent = ring
	local ringStroke = Instance.new("UIStroke")
	ringStroke.Color = Config.MarkerColor
	ringStroke.Thickness = 2.5
	ringStroke.Parent = ring
	ring.Parent = billboard

	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(6, 6)
	dot.BackgroundColor3 = Config.MarkerColor
	dot.BorderSizePixel = 0
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = dot
	dot.Parent = billboard

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "TargetName"
	nameLabel.AnchorPoint = Vector2.new(0.5, 1)
	nameLabel.Position = UDim2.new(0.5, 0, 0.5, -32)
	nameLabel.Size = UDim2.fromOffset(168, 20)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	nameLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	nameLabel.TextStrokeTransparency = 0.35
	nameLabel.Text = target.displayName
	nameLabel.Parent = billboard

	local distanceLabel = Instance.new("TextLabel")
	distanceLabel.Name = "Distance"
	distanceLabel.AnchorPoint = Vector2.new(0.5, 0)
	distanceLabel.Position = UDim2.new(0.5, 0, 0.5, 30)
	distanceLabel.Size = UDim2.fromOffset(120, 16)
	distanceLabel.BackgroundTransparency = 1
	distanceLabel.Font = Enum.Font.Gotham
	distanceLabel.TextSize = 12
	distanceLabel.TextColor3 = Config.MarkerColor
	distanceLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	distanceLabel.TextStrokeTransparency = 0.35
	distanceLabel.Text = string.format("%d studs", math.floor(worldDistance + 0.5))
	distanceLabel.Parent = billboard

	billboard.Parent = target.root
	markerBillboard = billboard
	markerDistanceLabel = distanceLabel
end

-- Lock lifecycle
local function setNotice(noticeText: string?)
	local text = noticeText or ""
	noticeToken += 1
	local token = noticeToken
	gui:SetAttribute("Notice", text)
	if text ~= "" then
		task.delay(Config.NoticeDuration, function()
			if token == noticeToken and gui.Parent ~= nil then
				gui:SetAttribute("Notice", "")
			end
		end)
	end
end

local function publishLockedState(noticeText: string?)
	gui:SetAttribute("Locked", lockActive)
	local target = currentTarget
	if lockActive and target ~= nil then
		local rounded = math.floor(currentWorldDistance + 0.5)
		lastPublishedDistance = rounded
		gui:SetAttribute("TargetName", target.displayName)
		gui:SetAttribute("TargetDistance", rounded)
		lockedTargetValue.Value = target.character
	else
		lastPublishedDistance = -1
		gui:SetAttribute("TargetName", "")
		gui:SetAttribute("TargetDistance", 0)
		lockedTargetValue.Value = nil
	end
	if noticeText ~= nil then
		setNotice(noticeText)
	end
end

local function stopLock(noticeText: string?)
	if not lockActive then
		return
	end
	lockActive = false
	if renderBound then
		renderBound = false
		RunService:UnbindFromRenderStep(RENDER_BINDING)
	end
	disconnectAll(sessionConnections)
	disconnectAll(targetConnections)
	destroyMarker()
	CameraRig.showCharacter()

	local state = savedState
	savedState = nil
	if state ~= nil then
		if state.humanoid.Parent ~= nil then
			state.humanoid.AutoRotate = state.autoRotate
		end
		resetBodyTilt(state.bodyTilt)
		local camera = Workspace.CurrentCamera
		if camera ~= nil then
			local subject: Instance? = state.cameraSubject
			local currentCharacter = getLocalCharacter()
			local currentHumanoid = if currentCharacter ~= nil then getHumanoid(currentCharacter) else nil
			if (currentCharacter ~= nil and currentCharacter ~= lockedCharacter) or subject == nil or not subject:IsDescendantOf(game) then
				subject = currentHumanoid
			end
			if subject ~= nil then
				camera.CameraSubject = subject
			end
			camera.CameraType = state.cameraType
		end
	end

	lockFirstPerson = false
	lockedCharacter = nil
	lockedHumanoid = nil
	lockedRoot = nil
	currentTarget = nil
	markerUpdateTimer = 0
	currentWorldDistance = 0
	resetAutoClickCadence()
	autoClickWarned = false
	publishLockedState(noticeText)
end

local autoSwitchOrRelease: (string) -> ()

local function bindTargetConnections(target: TargetInfo)
	disconnectAll(targetConnections)
	table.insert(targetConnections, target.humanoid.Died:Connect(function()
		local activeTarget = currentTarget
		if lockActive and activeTarget ~= nil and activeTarget.humanoid == target.humanoid then
			autoSwitchOrRelease("Lock released: target defeated")
		end
	end))
	local targetPlayer = target.player
	if targetPlayer ~= nil then
		table.insert(targetConnections, targetPlayer.CharacterRemoving:Connect(function(character)
			local activeTarget = currentTarget
			if lockActive and activeTarget ~= nil and activeTarget.character == character then
				autoSwitchOrRelease("Lock released: target lost")
			end
		end))
		table.insert(targetConnections, targetPlayer.AncestryChanged:Connect(function()
			local activeTarget = currentTarget
			if lockActive and activeTarget ~= nil and activeTarget.player == targetPlayer and targetPlayer.Parent == nil then
				autoSwitchOrRelease("Lock released: target left")
			end
		end))
	end
end

local function adoptTarget(target: TargetInfo)
	currentTarget = target
	markerUpdateTimer = 0
	currentWorldDistance = target.worldDistance
	-- A new target starts a fresh visible period, so its first click is immediate.
	resetAutoClickCadence()
	bindTargetConnections(target)
	createMarker(target, target.worldDistance)
	publishLockedState(nil)
end

-- The locked target is gone (defeated, lost, or left). With Auto-switch ON, keep the lock
-- and move to the closest remaining target; otherwise (or if nobody else can be locked),
-- release with the original notice.
autoSwitchOrRelease = function(reason: string)
	local activeTarget = currentTarget
	if lockActive and autoSwitch and activeTarget ~= nil then
		local localCharacter = lockedCharacter
		local localHumanoid = lockedHumanoid
		local localRoot = lockedRoot
		if localCharacter ~= nil and localHumanoid ~= nil and localRoot ~= nil
			and localHumanoid.Health > 0 and localHumanoid.Parent ~= nil and localRoot.Parent ~= nil then
			local nextTarget = findClosestTarget(localCharacter, localRoot, activeTarget.character)
			if nextTarget ~= nil then
				adoptTarget(nextTarget)
				setNotice("Auto-switched: " .. nextTarget.displayName)
				return
			end
		end
	end
	stopLock(reason)
end

-- Auto-click ------------------------------------------------------------------
-- Left-clicks the locked target while it is visible on screen: its head is inside the
-- viewport and a ray from the camera to the head hits nothing before it except the local
-- character (ignored) and the target's own parts. Only solid parts (CanCollide = true)
-- block the ray, so invisible trigger zones do not count as walls. Clicks pause while the
-- target's screen point is under this panel or the lock button, and while the left mouse
-- button is already held. The first click of each visible period is immediate; later
-- clicks follow every AUTO_CLICK_INTERVAL seconds.

type ClickResult = "sent" | "skipped" | "unavailable"
type ClickGlobal = (...any) -> ...any

local autoClickPanel = gui:FindFirstChild("InjectorPanel")
local autoClickLockButton = gui:FindFirstChild("LockButton")

local function getGlobalFunction(name: string): ClickGlobal?
	local ok, env = pcall(function()
		return getfenv(1)
	end)
	if ok and type(env) == "table" then
		local fn = (env :: { [string]: any })[name]
		if type(fn) == "function" then
			return fn
		end
	end
	return nil
end

-- Executor fallback at the real cursor: mouse1click first (one complete click), then
-- mouse1press + mouse1release.
local function tryExecutorCursorClick(): ClickResult
	local click = getGlobalFunction("mouse1click")
	if click ~= nil then
		local ok = pcall(click)
		if ok then
			return "sent"
		end
	end
	local press = getGlobalFunction("mouse1press")
	local release = getGlobalFunction("mouse1release")
	if press ~= nil and release ~= nil then
		local ok = pcall(function()
			press()
			release()
		end)
		if ok then
			return "sent"
		end
	end
	return "unavailable"
end

-- Executor path: VirtualInputManager sends mouse events at the given screen position.
local function tryVirtualInputManagerClick(position: Vector2): boolean
	local ok, virtualInputManager = pcall(function()
		return (game :: any):GetService("VirtualInputManager")
	end)
	if not ok or virtualInputManager == nil then
		return false
	end
	local x = math.floor(position.X + 0.5)
	local y = math.floor(position.Y + 0.5)
	local pressed = pcall(function()
		virtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 0)
	end)
	if not pressed then
		return false
	end
	pcall(function()
		virtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 0)
	end)
	return true
end

-- Official path (Studio Play, and clients that support it): CreateVirtualInput sends real
-- input through UserInputService at the given viewport position.
local function tryVirtualInputClick(position: Vector2): boolean
	local virtualInput = virtualInputObject
	if virtualInput == nil then
		local ok, created = pcall(function()
			return (UserInputService :: any):CreateVirtualInput()
		end)
		if not ok or created == nil then
			return false
		end
		virtualInput = created
		virtualInputObject = created
	end
	local pressed = pcall(function()
		virtualInput:SendMouseButton(position, Enum.UserInputType.MouseButton1, true, 0)
	end)
	if not pressed then
		virtualInputObject = nil
		return false
	end
	pcall(function()
		virtualInput:SendMouseButton(position, Enum.UserInputType.MouseButton1, false, 0)
	end)
	return true
end

local function isGuiPointOver(guiPoint: Vector2, element: Instance?): boolean
	if element == nil or not element:IsA("GuiObject") or not element.Visible or not element:IsDescendantOf(gui) then
		return false
	end
	local topLeft = element.AbsolutePosition
	local size = element.AbsoluteSize
	return guiPoint.X >= topLeft.X and guiPoint.X <= topLeft.X + size.X
		and guiPoint.Y >= topLeft.Y and guiPoint.Y <= topLeft.Y + size.Y
end

-- Viewport points (WorldToViewportPoint) are full-screen pixels; GUI AbsolutePosition is
-- measured from below the top bar, so subtract the GUI inset before comparing.
local function isViewportPointOverOurGui(viewportPoint: Vector2): boolean
	local inset = GuiService:GetGuiInset()
	local guiPoint = Vector2.new(viewportPoint.X - inset.X, viewportPoint.Y - inset.Y)
	return isGuiPointOver(guiPoint, autoClickPanel) or isGuiPointOver(guiPoint, autoClickLockButton)
end

local function isCursorOverOurGui(): boolean
	return isViewportPointOverOurGui(UserInputService:GetMouseLocation())
end

local function sendAutoClick(viewportPoint: Vector2): ClickResult
	local position = Vector2.new(math.floor(viewportPoint.X + 0.5), math.floor(viewportPoint.Y + 0.5))
	local kind = clickSenderKind
	if kind == "virtualInputManager" then
		if tryVirtualInputManagerClick(position) then
			return "sent"
		end
		clickSenderKind = nil
	elseif kind == "virtualInput" then
		if tryVirtualInputClick(position) then
			return "sent"
		end
		clickSenderKind = nil
	elseif kind == "cursor" then
		if isCursorOverOurGui() then
			return "skipped"
		end
		if tryExecutorCursorClick() == "sent" then
			return "sent"
		end
		clickSenderKind = nil
	end
	-- First use, or the remembered method failed: try each method in order.
	if tryVirtualInputManagerClick(position) then
		clickSenderKind = "virtualInputManager"
		return "sent"
	end
	if tryVirtualInputClick(position) then
		clickSenderKind = "virtualInput"
		return "sent"
	end
	if isCursorOverOurGui() then
		return "skipped"
	end
	if tryExecutorCursorClick() == "sent" then
		clickSenderKind = "cursor"
		return "sent"
	end
	return "unavailable"
end

local function isTargetVisible(camera: Camera, target: TargetInfo, targetHead: Vector3, localCharacter: Model): (boolean, Vector2)
	local viewportVector, inViewport = camera:WorldToViewportPoint(targetHead)
	if not inViewport or viewportVector.Z <= 0 then
		return false, Vector2.zero
	end
	local viewportSize = camera.ViewportSize
	if viewportVector.X < 0 or viewportVector.X > viewportSize.X or viewportVector.Y < 0 or viewportVector.Y > viewportSize.Y then
		return false, Vector2.zero
	end
	local rayParams = autoClickRayParams
	if rayParams == nil then
		rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.RespectCanCollide = true
		rayParams.IgnoreWater = true
		autoClickRayParams = rayParams
	end
	rayParams.FilterDescendantsInstances = { localCharacter }
	local origin = camera.CFrame.Position
	local hit = Workspace:Raycast(origin, targetHead - origin, rayParams)
	if hit ~= nil and not hit.Instance:IsDescendantOf(target.character) then
		return false, Vector2.zero
	end
	return true, Vector2.new(viewportVector.X, viewportVector.Y)
end

local function updateAutoClick(deltaTime: number, camera: Camera, target: TargetInfo, targetHead: Vector3, localCharacter: Model)
	if not autoClick or not lockActive then
		resetAutoClickCadence()
		return
	end
	local visible, viewportPoint = isTargetVisible(camera, target, targetHead, localCharacter)
	if not visible or isViewportPointOverOurGui(viewportPoint) then
		resetAutoClickCadence()
		return
	end
	if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
		-- The left button is already down (the player is holding or dragging it). Pressing it
		-- again would fail, so wait for the release and click at once after it.
		resetAutoClickCadence()
		return
	end
	if autoClickVisible then
		autoClickCooldown -= math.max(deltaTime, 0)
		if autoClickCooldown > 0 then
			return
		end
	else
		-- First frame the target is visible: click at once.
		autoClickVisible = true
	end
	autoClickCooldown = AUTO_CLICK_INTERVAL
	local result = sendAutoClick(viewportPoint)
	if result == "unavailable" and not autoClickWarned then
		autoClickWarned = true
		setNotice("Auto-click unavailable: no click method")
	end
end

local function onRenderStep(deltaTime: number)
	if not lockActive then
		return
	end
	local localCharacter = lockedCharacter
	local localHumanoid = lockedHumanoid
	local localRoot = lockedRoot
	local target = currentTarget
	local camera = Workspace.CurrentCamera
	if localCharacter == nil or localHumanoid == nil or localRoot == nil or target == nil or camera == nil then
		stopLock("Lock released")
		return
	end
	if localHumanoid.Health <= 0 or localHumanoid.Parent == nil or localRoot.Parent == nil then
		stopLock("Lock released: character defeated")
		return
	end
	local invalidReason, canAutoSwitch = getTargetInvalidReason(target)
	if invalidReason ~= nil then
		if canAutoSwitch then
			autoSwitchOrRelease(invalidReason)
		else
			stopLock(invalidReason)
		end
		return
	end

	local worldDistance = (target.root.Position - localRoot.Position).Magnitude
	currentWorldDistance = worldDistance

	local targetHead = getTargetHeadPosition(target)
	local forward = if lockFirstPerson
		then CameraRig.applyFirstPerson(camera, localHumanoid, localRoot, targetHead)
		else CameraRig.applyThirdPerson(camera, localRoot, targetHead, worldDistance)
	updateAutoClick(deltaTime, camera, target, targetHead, localCharacter)

	local rootPosition = localRoot.Position
	local headOffset = targetHead - rootPosition
	local flatHead = Vector3.new(headOffset.X, 0, headOffset.Z)
	local flatHeadLength = flatHead.Magnitude
	local headYawDir = if flatHeadLength > 0.05 then flatHead / flatHeadLength else forward
	localRoot.CFrame = CFrame.lookAt(rootPosition, rootPosition + headYawDir)
	local state = savedState
	if state ~= nil then
		local pitch = math.clamp(math.atan2(headOffset.Y, math.max(flatHeadLength, 0.05)), -MAX_TURN_PITCH, MAX_TURN_PITCH)
		applyBodyTilt(state.bodyTilt, pitch)
	end

	markerUpdateTimer += math.max(deltaTime, 0)
	if markerUpdateTimer >= UPDATE_INTERVAL then
		markerUpdateTimer = 0
		local rounded = math.floor(worldDistance + 0.5)
		local distanceLabel = markerDistanceLabel
		if distanceLabel ~= nil then
			distanceLabel.Text = string.format("%d studs", rounded)
		end
		if rounded ~= lastPublishedDistance then
			lastPublishedDistance = rounded
			gui:SetAttribute("TargetDistance", rounded)
		end
	end
end

local function startLock(explicitTarget: TargetInfo?)
	if lockActive then
		return
	end
	local localCharacter = getLocalCharacter()
	local localHumanoid = if localCharacter ~= nil then getHumanoid(localCharacter) else nil
	local localRoot = if localCharacter ~= nil then getRoot(localCharacter) else nil
	if localCharacter == nil or localHumanoid == nil or localRoot == nil or localHumanoid.Health <= 0 then
		setNotice("Character is not ready")
		return
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local target = explicitTarget
	if target == nil then
		target = findClosestTarget(localCharacter, localRoot)
	end
	if target == nil then
		setNotice("No targets in the lobby")
		return
	end
	local chosen: TargetInfo = target

	lockActive = true
	lockedCharacter = localCharacter
	lockedHumanoid = localHumanoid
	lockedRoot = localRoot
	currentTarget = chosen
	currentWorldDistance = chosen.worldDistance
	markerUpdateTimer = 0
	lastPublishedDistance = -1
	setNotice("")

	local firstPerson = CameraRig.isFirstPerson(player, camera, localHumanoid, localRoot)
	savedState = {
		cameraType = camera.CameraType,
		cameraSubject = camera.CameraSubject,
		autoRotate = localHumanoid.AutoRotate,
		humanoid = localHumanoid,
		bodyTilt = findBodyTilt(localCharacter, localRoot),
		firstPerson = firstPerson,
	}
	lockFirstPerson = firstPerson
	if firstPerson then
		CameraRig.hideCharacter(localCharacter)
	end
	camera.CameraType = Enum.CameraType.Scriptable
	localHumanoid.AutoRotate = false

	disconnectAll(sessionConnections)
	table.insert(sessionConnections, player:GetPropertyChangedSignal("CameraMode"):Connect(function()
		local state = savedState
		if not lockActive or state == nil then
			return
		end
		local wantFirstPerson = state.firstPerson or player.CameraMode == Enum.CameraMode.LockFirstPerson
		if wantFirstPerson == lockFirstPerson then
			return
		end
		lockFirstPerson = wantFirstPerson
		if wantFirstPerson then
			CameraRig.hideCharacter(localCharacter)
		else
			CameraRig.showCharacter()
		end
	end))
	table.insert(sessionConnections, localHumanoid.Died:Connect(function()
		if lockActive and lockedHumanoid == localHumanoid then
			stopLock("Lock released: character defeated")
		end
	end))
	bindTargetConnections(chosen)
	createMarker(chosen, currentWorldDistance)
	RunService:BindToRenderStep(RENDER_BINDING, RENDER_PRIORITY, onRenderStep)
	renderBound = true
	publishLockedState(nil)
end

local function toggleLock()
	if lockActive then
		stopLock(nil)
	else
		startLock(nil)
	end
end

local function handleTargetRequest(requestedTarget: Instance?)
	if not injected then
		return
	end
	local localCharacter = getLocalCharacter()
	local localHumanoid = if localCharacter ~= nil then getHumanoid(localCharacter) else nil
	local localRoot = if localCharacter ~= nil then getRoot(localCharacter) else nil
	if localCharacter == nil or localHumanoid == nil or localRoot == nil or localHumanoid.Health <= 0 then
		setNotice("Character is not ready")
		return
	end
	local target, reason = resolveTargetRequest(requestedTarget, localCharacter, localRoot)
	if target == nil then
		setNotice(reason or "Cannot lock: target unavailable")
		return
	end
	if lockActive then
		setNotice("")
		adoptTarget(target)
	else
		startLock(target)
	end
end

-- Input
local function isInputBlocked(): boolean
	if os.clock() < suppressUntil then
		return true
	end
	if gui:GetAttribute("CapturingKey") == true then
		return true
	end
	return UserInputService:GetFocusedTextBox() ~= nil
end

local function onToggleAction(_actionName: string, inputState: Enum.UserInputState, _inputObject: InputObject): Enum.ContextActionResult
	if inputState == Enum.UserInputState.Begin and not isInputBlocked() then
		toggleLock()
	end
	return Enum.ContextActionResult.Pass
end

local function applyToggleKey(keyCode: Enum.KeyCode)
	toggleKeyCode = keyCode
	ContextActionService:UnbindAction(ACTION_TOGGLE)
	if keyCode == Config.GamepadToggleKey then
		ContextActionService:BindAction(ACTION_TOGGLE, onToggleAction, false, Config.GamepadToggleKey)
	else
		ContextActionService:BindAction(ACTION_TOGGLE, onToggleAction, false, keyCode, Config.GamepadToggleKey)
	end
end

local function readToggleKeyFromGui(): Enum.KeyCode
	local raw = gui:GetAttribute("ToggleKey")
	if type(raw) == "string" then
		local parsed = parseKeyCode(raw)
		if parsed ~= nil then
			return parsed
		end
	end
	return Config.DefaultToggleKey
end

local function readExcludeTeammatesFromGui(): boolean
	local raw = gui:GetAttribute("ExcludeTeammates")
	if type(raw) == "boolean" then
		return raw
	end
	return Config.ExcludeTeammates
end

local function readAutoSwitchFromGui(): boolean
	local raw = gui:GetAttribute("AutoSwitch")
	if type(raw) == "boolean" then
		return raw
	end
	return Config.AutoSwitch
end

local function readAutoClickFromGui(): boolean
	local raw = gui:GetAttribute("AutoClick")
	if type(raw) == "boolean" then
		return raw
	end
	return Config.AutoClick
end

local function shutdown()
	if lockActive then
		stopLock(nil)
	end
	disconnectAll(injectConnections)
	ContextActionService:UnbindAction(ACTION_TOGGLE)
	-- The GUI client's script dies with the ScreenGui, so this run's glass is removed here.
	-- destroyAll touches only this script's own glass copies, never a newer reload's panes.
	LiquidGlass.destroyAll()
end

local function startInjected()
	if injected then
		return
	end
	injected = true
	gui:SetAttribute("Injected", true)
	gui:SetAttribute("Locked", false)
	gui:SetAttribute("TargetName", "")
	gui:SetAttribute("TargetDistance", 0)
	gui:SetAttribute("Notice", "")
	lockedTargetValue.Value = nil

	applyToggleKey(readToggleKeyFromGui())
	excludeTeammates = readExcludeTeammatesFromGui()
	autoSwitch = readAutoSwitchFromGui()
	autoClick = readAutoClickFromGui()
	resetAutoClickCadence()
	autoClickWarned = false

	captureWasActive = gui:GetAttribute("CapturingKey") == true
	table.insert(injectConnections, gui:GetAttributeChangedSignal("CapturingKey"):Connect(function()
		local active = gui:GetAttribute("CapturingKey") == true
		if captureWasActive and not active then
			suppressUntil = os.clock() + Config.InputSuppressSeconds
		end
		captureWasActive = active
	end))
	table.insert(injectConnections, gui:GetAttributeChangedSignal("ToggleKey"):Connect(function()
		local parsed = readToggleKeyFromGui()
		if parsed ~= toggleKeyCode then
			applyToggleKey(parsed)
		end
		suppressUntil = os.clock() + Config.InputSuppressSeconds
	end))
	table.insert(injectConnections, gui:GetAttributeChangedSignal("ExcludeTeammates"):Connect(function()
		local value = readExcludeTeammatesFromGui()
		if value == excludeTeammates then
			return
		end
		excludeTeammates = value
		if not excludeTeammates or not lockActive then
			return
		end
		local target = currentTarget
		if target ~= nil and target.player ~= nil and Shared.isTeammate(player, target.player, true) then
			stopLock("Lock released: teammate")
		end
	end))
	table.insert(injectConnections, gui:GetAttributeChangedSignal("AutoSwitch"):Connect(function()
		autoSwitch = readAutoSwitchFromGui()
	end))
	table.insert(injectConnections, gui:GetAttributeChangedSignal("AutoClick"):Connect(function()
		autoClick = readAutoClickFromGui()
		if not autoClick then
			resetAutoClickCadence()
			autoClickWarned = false
		end
	end))
	table.insert(injectConnections, toggleRequest.Event:Connect(function()
		if UserInputService:GetFocusedTextBox() ~= nil then
			return
		end
		toggleLock()
	end))
	table.insert(injectConnections, targetRequest.Event:Connect(function(characterModel: any)
		local model: Instance? = if typeof(characterModel) == "Instance" then (characterModel :: Instance) else nil
		handleTargetRequest(model)
	end))
	table.insert(injectConnections, player.CharacterRemoving:Connect(function(character)
		if lockActive and lockedCharacter == character then
			stopLock("Lock released: character respawned")
		end
	end))
end

script.Destroying:Connect(shutdown)
gui.Destroying:Connect(shutdown)

table.insert(injectConnections, gui:GetAttributeChangedSignal("InjectRequested"):Connect(function()
	if gui:GetAttribute("InjectRequested") == true then
		startInjected()
	end
end))
if gui:GetAttribute("InjectRequested") == true then
	startInjected()
end
