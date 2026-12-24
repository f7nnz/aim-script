--!strict
--[[
	CameraLockLiquidGlass (ModuleScript) - ReplicatedStorage.CameraLockLiquidGlass
	Liquid glass for GUI elements.

	attach(guiObject) puts a thin, camera-facing Glass pane in the workspace just in front of
	the camera, shaped to the element's on-screen rectangle and its UICorner radius, plus a
	Highlight that tints it. The pane follows the element every render frame (after the
	camera), hides with the element, and is removed by handle.destroy(),
	LiquidGlass.destroyAll(), or when the element leaves the game. Elements must not be rotated.

	The panes are plain Block parts, so no uploaded meshes or third-party assets are needed.
	The effect is client-side only and needs a high graphics quality level to render; the
	GUI stays usable without it.

	Technique inspired by "Liquid Glass - UI Blur Is A Thing Of The Past" by @7eoeb and
	@UNIVERSECORNUCOPIA on the Roblox Developer Forum:
	https://devforum.roblox.com/t/4416219
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("CameraLockConfig"))

export type GlassHandle = {
	destroy: () -> (),
}

type Piece = {
	part: Part,
	x0: number,
	y0: number,
	x1: number,
	y1: number,
}

type Handle = {
	guiObject: GuiObject,
	model: Model?,
	pieces: { Piece },
	lastWidth: number,
	lastHeight: number,
	lastRadius: number,
	ancestryConnection: RBXScriptConnection?,
	destroyed: boolean,
}

local LiquidGlass = {}

-- Unique per module load: an older copy (left behind by a reload) must not unbind the render
-- step that a newer copy has bound under the same name.
local RENDER_BINDING = "CameraLock.LiquidGlass." .. game:GetService("HttpService"):GenerateGUID(false)
local RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 2
local PANE_THICKNESS = 0.01
local SEAM_OVERLAP = 0.001
local CORNER_STEPS = 8
local FOLDER_NAME = "CameraLockGlass"
local EPSILON = 1e-6

local handles: { [Handle]: boolean } = {}
local folder: Folder? = nil
local renderBound = false

local function ensureFolder(): Folder
	local existing = folder
	if existing ~= nil and existing.Parent == Workspace then
		return existing
	end
	-- Panes left in Workspace by an earlier run of the script (for example a loadstring reload).
	local stale = Workspace:FindFirstChild(FOLDER_NAME)
	if stale ~= nil and stale ~= existing then
		stale:Destroy()
	end
	local created = Instance.new("Folder")
	created.Name = FOLDER_NAME
	created.Parent = Workspace
	folder = created
	return created
end

local function isShown(guiObject: GuiObject): boolean
	if not guiObject:IsDescendantOf(game) then
		return false
	end
	local current: Instance? = guiObject
	while current ~= nil do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		elseif current:IsA("ScreenGui") and not current.Enabled then
			return false
		end
		current = current.Parent
	end
	return true
end

local function getCornerRadius(guiObject: GuiObject, size: Vector2): number
	local corner = guiObject:FindFirstChildWhichIsA("UICorner")
	local radius = 0
	if corner ~= nil then
		radius = corner.CornerRadius.Offset + corner.CornerRadius.Scale * math.min(size.X, size.Y)
	end
	return math.clamp(radius, 0, math.min(size.X, size.Y) / 2)
end

local function makePiece(x0: number, y0: number, x1: number, y1: number): Piece
	local part = Instance.new("Part")
	part.Name = "Pane"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true
	part.Material = Enum.Material.Glass
	part.Color = Config.GlassTint
	part.Transparency = Config.GlassTransparency
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = Vector3.new(0.01, 0.01, 0.01)
	return { part = part, x0 = x0, y0 = y0, x1 = x1, y1 = y1 }
end

local function rebuildPieces(handle: Handle, width: number, height: number, radius: number)
	for _, piece in handle.pieces do
		piece.part:Destroy()
	end
	table.clear(handle.pieces)
	handle.lastWidth = width
	handle.lastHeight = height
	handle.lastRadius = radius

	local pieces = handle.pieces
	local r = math.clamp(radius, 0, math.min(width, height) / 2)
	if r < 0.5 then
		table.insert(pieces, makePiece(0, 0, width, height))
	else
		-- Rounded rectangle: a full-height middle pane, two side panes, and each corner
		-- stepped with thin panes kept inside the corner arc (no glass outside the shape).
		table.insert(pieces, makePiece(r, 0, width - r, height))
		table.insert(pieces, makePiece(0, r, r, height - r))
		table.insert(pieces, makePiece(width - r, r, width, height - r))
		local step = r / CORNER_STEPS
		for index = 1, CORNER_STEPS - 1 do
			local xa = index * step
			local xb = math.min((index + 1) * step, r)
			local reach = math.sqrt(xa * (2 * r - xa))
			table.insert(pieces, makePiece(xa, r - reach, xb, r))
			table.insert(pieces, makePiece(width - xb, r - reach, width - xa, r))
			table.insert(pieces, makePiece(xa, height - r, xb, height - r + reach))
			table.insert(pieces, makePiece(width - xb, height - r, width - xa, height - r + reach))
		end
	end

	local model = handle.model
	if model ~= nil then
		for _, piece in pieces do
			piece.part.Parent = model
		end
	end
end

local function hideHandle(handle: Handle)
	local model = handle.model
	if model ~= nil and model.Parent ~= nil then
		model.Parent = nil
	end
end

local function showHandle(handle: Handle)
	local model = handle.model
	if model ~= nil and model.Parent == nil then
		model.Parent = ensureFolder()
	end
end

local function updateHandle(handle: Handle, camera: Camera)
	local guiObject = handle.guiObject
	if handle.destroyed or not isShown(guiObject) then
		hideHandle(handle)
		return
	end
	local size = guiObject.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		hideHandle(handle)
		return
	end
	local radius = getCornerRadius(guiObject, size)
	if #handle.pieces == 0
		or math.abs(size.X - handle.lastWidth) > 0.01
		or math.abs(size.Y - handle.lastHeight) > 0.01
		or math.abs(radius - handle.lastRadius) > 0.25
	then
		rebuildPieces(handle, size.X, size.Y, radius)
	end
	if #handle.pieces == 0 then
		hideHandle(handle)
		return
	end
	showHandle(handle)

	local inset = GuiService:GetGuiInset()
	local originX = guiObject.AbsolutePosition.X + inset.X
	local originY = guiObject.AbsolutePosition.Y + inset.Y
	local depth = Config.GlassDepth
	local renderCFrame = camera:GetRenderCFrame()
	local look = renderCFrame.LookVector

	local function pointOnPlane(px: number, py: number): Vector3?
		local ray = camera:ViewportPointToRay(px, py)
		local along = ray.Direction:Dot(look)
		if along < 0.05 then
			return nil
		end
		return ray.Origin + ray.Direction * (depth / along)
	end

	local topLeft = pointOnPlane(originX, originY)
	local topRight = pointOnPlane(originX + size.X, originY)
	local bottomLeft = pointOnPlane(originX, originY + size.Y)
	local bottomRight = pointOnPlane(originX + size.X, originY + size.Y)
	if topLeft == nil or topRight == nil or bottomLeft == nil or bottomRight == nil then
		hideHandle(handle)
		return
	end

	-- Bilinear map from element pixels to the pane plane: P(u, v).
	local baseU = topRight - topLeft
	local baseV = bottomLeft - topLeft
	local warp = bottomRight - topRight - bottomLeft + topLeft
	local width = size.X
	local height = size.Y

	for _, piece in handle.pieces do
		local u0 = piece.x0 / width
		local u1 = piece.x1 / width
		local v0 = piece.y0 / height
		local v1 = piece.y1 / height
		local uc = (u0 + u1) * 0.5
		local vc = (v0 + v1) * 0.5
		local alongU = (baseU + warp * vc) * (u1 - u0)
		local alongV = (baseV + warp * uc) * (v1 - v0)
		local lengthU = alongU.Magnitude
		local lengthV = alongV.Magnitude
		if lengthU > EPSILON and lengthV > EPSILON then
			local axisX = alongU / lengthU
			local axisY = alongV / lengthV
			local center = topLeft + baseU * uc + baseV * vc + warp * (uc * vc)
			local part = piece.part
			part.Size = Vector3.new(lengthU + SEAM_OVERLAP * 2, lengthV + SEAM_OVERLAP * 2, PANE_THICKNESS)
			part.CFrame = CFrame.fromMatrix(center, axisX, axisY)
		end
	end
end

local destroyHandle: (Handle) -> ()

local function renderAll()
	-- A destroyed ScreenGui tears its LocalScript down without running script cleanup, so drop
	-- panes whose element has left the game before drawing the rest.
	local gone: { Handle }? = nil
	for handle in handles do
		if not handle.guiObject:IsDescendantOf(game) then
			gone = gone or {}
			table.insert(gone, handle)
		end
	end
	if gone ~= nil then
		for _, handle in gone do
			destroyHandle(handle)
		end
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		for handle in handles do
			hideHandle(handle)
		end
		return
	end
	for handle in handles do
		updateHandle(handle, camera)
	end
end

local function bindRender()
	if renderBound then
		return
	end
	renderBound = true
	RunService:BindToRenderStep(RENDER_BINDING, RENDER_PRIORITY, renderAll)
end

local function unbindRender()
	if not renderBound then
		return
	end
	renderBound = false
	RunService:UnbindFromRenderStep(RENDER_BINDING)
end

function destroyHandle(handle: Handle)
	if handle.destroyed then
		return
	end
	handle.destroyed = true
	handles[handle] = nil
	local connection = handle.ancestryConnection
	if connection ~= nil then
		connection:Disconnect()
		handle.ancestryConnection = nil
	end
	local model = handle.model
	if model ~= nil then
		model:Destroy()
		handle.model = nil
	end
	table.clear(handle.pieces)
	if next(handles) == nil then
		unbindRender()
		local currentFolder = folder
		folder = nil
		if currentFolder ~= nil then
			currentFolder:Destroy()
		end
	end
end

function LiquidGlass.attach(guiObject: GuiObject): GlassHandle
	if not Config.GlassEnabled or not RunService:IsClient() then
		return { destroy = function() end }
	end

	local model = Instance.new("Model")
	model.Name = "CameraLockGlass"
	local highlight = Instance.new("Highlight")
	highlight.Name = "Tint"
	highlight.FillColor = Config.GlassTint
	highlight.FillTransparency = Config.GlassFillTransparency
	highlight.OutlineColor = Config.GlassTint
	highlight.OutlineTransparency = 1
	highlight.Parent = model

	local handle: Handle = {
		guiObject = guiObject,
		model = model,
		pieces = {},
		lastWidth = -1,
		lastHeight = -1,
		lastRadius = -1,
		ancestryConnection = nil,
		destroyed = false,
	}
	handle.ancestryConnection = guiObject.AncestryChanged:Connect(function()
		if guiObject.Parent == nil then
			destroyHandle(handle)
		end
	end)
	handles[handle] = true
	bindRender()

	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		updateHandle(handle, camera)
	end

	return {
		destroy = function()
			destroyHandle(handle)
		end,
	}
end

-- Removes every pane attached by this copy of the module (its GUI script is going away).
function LiquidGlass.destroyAll()
	local list: { Handle } = {}
	for handle in handles do
		table.insert(list, handle)
	end
	for _, handle in list do
		destroyHandle(handle)
	end
end

return LiquidGlass
