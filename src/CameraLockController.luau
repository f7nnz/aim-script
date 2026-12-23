--!strict
--[[
	CameraLockController (LocalScript) - StarterPlayer.StarterPlayerScripts.CameraLockController
	Runs dormant on join. The GUI's "Inject Script" button sets CameraLockGui.InjectRequested,
	which starts the controller and binds its inputs. Owns input binding, target selection,
	camera, marker, and release/cleanup logic.

	Target rules: auto lock follows the closest living target; a click on a lobby name locks
	that target instead. There is no range limit. The camera passes through walls, aims at the
	target's head every frame without smoothing, and the character turns toward the head on
	both the horizontal and vertical planes.
]]

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("CameraLockConfig"))
local Shared = require(ReplicatedStorage:WaitForChild("CameraLockShared"))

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

-- Constants ------------------------------------------------------------------
local ACTION_TOGGLE = "CameraLock.Toggle"
local RENDER_BINDING = "CameraLock.Render"
local RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 1
local UPDATE_INTERVAL = 0.1
local AUTO_SWITCH_INTERVAL = 0.1
local UP = Vector3.new(0, 1, 0)
local EPSILON = 1e-3
local MAX_TURN_PITCH = math.rad(80)

-- Types ----------------------------------------------------------------------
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
}

-- State ----------------------------------------------------------------------
local lockActive = false
local autoMode = false -- true: follow the closest target; false: target picked from the lobby list
local lockedCharacter: Model? = nil
local lockedHumanoid: Humanoid? = nil
local lockedRoot: BasePart? = nil
local currentTarget: TargetInfo? = nil
local savedState: SavedState? = nil
local sessionConnections: { RBXScriptConnection } = {}
local targetConnections: { RBXScriptConnection } = {}
local injectConnections: { RBXScriptConnection } = {}
local renderBound = false
local markerBillboard: BillboardGui? = nil
local markerDistanceLabel: TextLabel? = nil
local currentWorldDistance = 0
local lastPublishedDistance = -1
local markerUpdateTimer = 0
local autoSwitchTimer = 0
local suppressUntil = 0
local toggleKeyCode: Enum.KeyCode = Config.DefaultToggleKey
local captureWasActive = false
local injected = false
local noticeToken = 0

-- Pure helpers ---------------------------------------------------------------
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

-- Target selection -----------------------------------------------------------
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
	for _, member in Shared.getLobbyMembers(player) do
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

local function findClosestTarget(localCharacter: Model, localRoot: BasePart): TargetInfo?
	local best: TargetInfo? = nil
	for _, target in gatherTargets(localCharacter, localRoot) do
		if best == nil or target.worldDistance < best.worldDistance - EPSILON then
			best = target
		end
	end
	return best
end

local function resolveTargetRequest(requested: Instance?, localCharacter: Model, localRoot: BasePart): (TargetInfo?, string?)
	if requested == nil then
		return nil, "Cannot lock: target unavailable"
	end
	-- Real players are sent as Player objects (the GUI lists every player in the lobby);
	-- tagged models are sent as their own Model.
	if requested:IsA("Player") then
		if requested == player then
			return nil, "Cannot lock: that is you"
		end
		if requested.Parent ~= Players then
			return nil, "Cannot lock: target left"
		end
		if Shared.isTeammate(player, requested, Config.ExcludeTeammates) then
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
			if Shared.isTeammate(player, targetPlayer, Config.ExcludeTeammates) then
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

local function getTargetInvalidReason(target: TargetInfo): string?
	if target.character.Parent == nil or not target.character:IsDescendantOf(Workspace) then
		return "Lock released: target lost"
	end
	if target.root.Parent == nil or target.humanoid.Parent == nil then
		return "Lock released: target lost"
	end
	if target.humanoid.Health <= 0 then
		return "Lock released: target defeated"
	end
	if target.player ~= nil then
		if target.player.Parent ~= Players then
			return "Lock released: target left"
		end
		if target.player.Character ~= target.character then
			return "Lock released: target lost"
		end
		if Shared.isTeammate(player, target.player, Config.ExcludeTeammates) then
			return "Lock released: teammate"
		end
	elseif not Config.IncludeTaggedTargets or not CollectionService:HasTag(target.character, Config.TargetTag) then
		return "Lock released: target lost"
	end
	return nil
end

-- Marker ---------------------------------------------------------------------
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

-- Lock lifecycle -------------------------------------------------------------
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
	autoMode = false
	if renderBound then
		renderBound = false
		RunService:UnbindFromRenderStep(RENDER_BINDING)
	end
	disconnectAll(sessionConnections)
	disconnectAll(targetConnections)
	destroyMarker()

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

	lockedCharacter = nil
	lockedHumanoid = nil
	lockedRoot = nil
	currentTarget = nil
	markerUpdateTimer = 0
	autoSwitchTimer = 0
	currentWorldDistance = 0
	publishLockedState(noticeText)
end

local function bindTargetConnections(target: TargetInfo)
	disconnectAll(targetConnections)
	table.insert(targetConnections, target.humanoid.Died:Connect(function()
		local activeTarget = currentTarget
		if lockActive and activeTarget ~= nil and activeTarget.humanoid == target.humanoid then
			stopLock("Lock released: target defeated")
		end
	end))
	local targetPlayer = target.player
	if targetPlayer ~= nil then
		table.insert(targetConnections, targetPlayer.CharacterRemoving:Connect(function(character)
			local activeTarget = currentTarget
			if lockActive and activeTarget ~= nil and activeTarget.character == character then
				stopLock("Lock released: target lost")
			end
		end))
		table.insert(targetConnections, targetPlayer.AncestryChanged:Connect(function()
			local activeTarget = currentTarget
			if lockActive and activeTarget ~= nil and activeTarget.player == targetPlayer and targetPlayer.Parent == nil then
				stopLock("Lock released: target left")
			end
		end))
	end
end

local function adoptTarget(target: TargetInfo, keepAuto: boolean)
	currentTarget = target
	if not keepAuto then
		autoMode = false
	end
	markerUpdateTimer = 0
	autoSwitchTimer = 0
	currentWorldDistance = target.worldDistance
	bindTargetConnections(target)
	createMarker(target, target.worldDistance)
	publishLockedState(nil)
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
	local invalidReason = getTargetInvalidReason(target)
	if invalidReason ~= nil then
		stopLock(invalidReason)
		return
	end

	local worldDistance = (target.root.Position - localRoot.Position).Magnitude
	-- Re-check the closest target a few times per second instead of every frame:
	-- findClosestTarget rebuilds and sorts the whole lobby member list.
	autoSwitchTimer += math.max(deltaTime, 0)
	if autoSwitchTimer >= AUTO_SWITCH_INTERVAL then
		autoSwitchTimer = 0
		if autoMode then
			local closest = findClosestTarget(localCharacter, localRoot)
			if closest ~= nil and closest.character ~= target.character and closest.worldDistance < worldDistance - EPSILON then
				adoptTarget(closest, true)
				target = closest
				worldDistance = target.worldDistance
			end
		end
	end
	currentWorldDistance = worldDistance

	-- Camera: computed from the current positions every frame, with no smoothing.
	local pivot = localRoot.Position + Vector3.new(0, Config.PivotHeight, 0)
	local targetHead = getTargetHeadPosition(target)
	local flatToTarget = Vector3.new(targetHead.X - pivot.X, 0, targetHead.Z - pivot.Z)
	local flatDistance = flatToTarget.Magnitude
	local forward: Vector3
	if flatDistance > 0.05 then
		forward = flatToTarget / flatDistance
	else
		local cameraLook = camera.CFrame.LookVector
		local flatLook = Vector3.new(cameraLook.X, 0, cameraLook.Z)
		forward = if flatLook.Magnitude > 0.05 then flatLook.Unit else Vector3.new(0, 0, -1)
	end
	local right = forward:Cross(UP)
	local boom = math.clamp(Config.BaseBoom + worldDistance * Config.BoomPerStud, Config.MinBoom, Config.MaxBoom)
	local cameraPos = pivot - forward * boom + right * Config.ShoulderOffset + Vector3.new(0, Config.CameraLift, 0)
	local aimOffset = targetHead - cameraPos
	local lookAtPoint = if aimOffset.Magnitude >= 0.1 then targetHead else cameraPos + forward
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(cameraPos, lookAtPoint)
	camera.Focus = CFrame.new(targetHead)

	-- Turn the character toward the target's head. The upright root turns horizontally;
	-- the visible body pitches through the root joint, so Humanoid movement stays stable.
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
	local manual = target ~= nil
	if target == nil then
		target = findClosestTarget(localCharacter, localRoot)
	end
	if target == nil then
		setNotice("No targets in the lobby")
		return
	end
	local chosen: TargetInfo = target

	lockActive = true
	autoMode = not manual
	lockedCharacter = localCharacter
	lockedHumanoid = localHumanoid
	lockedRoot = localRoot
	currentTarget = chosen
	currentWorldDistance = chosen.worldDistance
	markerUpdateTimer = 0
	autoSwitchTimer = 0
	lastPublishedDistance = -1
	setNotice("")

	savedState = {
		cameraType = camera.CameraType,
		cameraSubject = camera.CameraSubject,
		autoRotate = localHumanoid.AutoRotate,
		humanoid = localHumanoid,
		bodyTilt = findBodyTilt(localCharacter, localRoot),
	}
	camera.CameraType = Enum.CameraType.Scriptable
	localHumanoid.AutoRotate = false

	disconnectAll(sessionConnections)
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
		adoptTarget(target, false)
	else
		startLock(target)
	end
end

-- Input ----------------------------------------------------------------------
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

local function shutdown()
	if lockActive then
		stopLock(nil)
	end
	disconnectAll(injectConnections)
	ContextActionService:UnbindAction(ACTION_TOGGLE)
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

-- Injection: the script stays dormant until the GUI's Inject Script button sets InjectRequested.
table.insert(injectConnections, gui:GetAttributeChangedSignal("InjectRequested"):Connect(function()
	if gui:GetAttribute("InjectRequested") == true then
		startInjected()
	end
end))
if gui:GetAttribute("InjectRequested") == true then
	startInjected()
end
