if not LPH_OBFUSCATED then
    LPH_ATTRIBUTES = function(...) end
    VM = function(...) end
    NONE = "NONE"
end

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")

local LocalPlayer = Players.LocalPlayer

local SHADOW_ASSET = "rbxassetid://6015897843"
local SHADOW_SLICE = Rect.new(49, 49, 450, 450)
local SHADOW_IMAGE = SHADOW_ASSET

local function getGlobal(name: string): ((...any) -> ...any)?
    local ok, fn = pcall(function()
        local env = (getfenv and getfenv(0)) or _G
        if type(env) == "table" and type(env[name]) == "function" then
            return env[name]
        end
        if type(_G) == "table" and type(_G[name]) == "function" then
            return _G[name]
        end
        return nil
    end)
    if ok and type(fn) == "function" then
        return fn
    end
    return nil
end

local function getGuiParent(): Instance
    local gethui = getGlobal("gethui")
    if gethui then
        local ok, container = pcall(gethui)
        if ok and typeof(container) == "Instance" then
            return container
        end
    end

    local okCore, canCore = pcall(function()
        local probe = Instance.new("Folder")
        probe.Name = "__frostcc_probe"
        probe.Parent = CoreGui
        probe:Destroy()
        return true
    end)
    if okCore and canCore then
        return CoreGui
    end

    return LocalPlayer:WaitForChild("PlayerGui")
end

local Theme = table.freeze({

    Text            = Color3.fromRGB(255, 255, 255),

    WindowTop       = Color3.fromRGB(10, 12, 16),
    WindowBottom    = Color3.fromRGB(13, 17, 23),
    ChromeBg        = Color3.fromRGB(11, 14, 19),
    GroupTop        = Color3.fromRGB(13, 16, 22),
    GroupBottom     = Color3.fromRGB(16, 20, 28),
    ControlTop      = Color3.fromRGB(18, 23, 31),
    ControlBottom   = Color3.fromRGB(13, 17, 24),
    ControlHover    = Color3.fromRGB(23, 30, 41),
    ControlActive   = Color3.fromRGB(27, 37, 51),
    FieldBg         = Color3.fromRGB(10, 13, 18),
    TrackBg         = Color3.fromRGB(8, 11, 15),

    FrostWhite      = Color3.fromRGB(234, 243, 252),
    IcePale         = Color3.fromRGB(168, 198, 224),
    IceBlue         = Color3.fromRGB(92, 134, 174),
    IceMid          = Color3.fromRGB(46, 76, 110),
    IceDeep         = Color3.fromRGB(18, 30, 46),
    IceSmoke        = Color3.fromRGB(10, 15, 23),
    Hairline        = Color3.fromRGB(255, 255, 255),

    FontBold        = Enum.Font.GothamBold,
    FontMedium      = Enum.Font.GothamMedium,
    FontRegular     = Enum.Font.Gotham,
    FontMono        = Enum.Font.Code,
})

local TweenMicro  = TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TweenFast   = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local TweenSmooth = TweenInfo.new(0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local TweenOpen   = TweenInfo.new(0.30, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
local TweenClose  = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.In)

type StorageBackend = {
    Mode: string,
    Folder: string,
    EnsureFolder: (self: StorageBackend) -> (),
    Exists: (self: StorageBackend, name: string) -> boolean,
    Write: (self: StorageBackend, name: string, payload: string) -> (boolean, string?),
    Read: (self: StorageBackend, name: string) -> (boolean, string),
    Delete: (self: StorageBackend, name: string) -> (boolean, string?),
    ReadMeta: (self: StorageBackend) -> (boolean, string),
    WriteMeta: (self: StorageBackend, payload: string) -> (boolean, string?),
    List: (self: StorageBackend) -> { string },
}

local function createStorageAdapter(folderName: string): StorageBackend
    local checkFolder = getGlobal("isfolder")
    local makeFolder = getGlobal("makefolder")
    local checkFile = getGlobal("isfile")
    local writeFile = getGlobal("writefile")
    local readFile = getGlobal("readfile")
    local deleteFile = getGlobal("delfile")
    local listFiles = getGlobal("listfiles")

    local hasFileSystem = (writeFile ~= nil and readFile ~= nil and listFiles ~= nil and checkFile ~= nil)
    local memoryStore: { [string]: string } = {}
    local memoryMeta: string? = nil

    local adapter = {} :: StorageBackend
    adapter.Folder = folderName
    adapter.Mode = if hasFileSystem then "Filesystem" else "Session Memory"

    function adapter:EnsureFolder()
        if not hasFileSystem then
            return
        end
        if makeFolder then
            local hasDir = false
            if checkFolder then
                local ok, exists = pcall(checkFolder, self.Folder)
                hasDir = ok and exists == true
            end
            if not hasDir then
                pcall(makeFolder, self.Folder)
            end
        end
    end

    local function pathFor(name: string): string
        return folderName .. "/" .. name .. ".json"
    end

    local function metaPath(): string
        return folderName .. "/_frost_meta.json"
    end

    function adapter:Exists(name: string): boolean
        if hasFileSystem and checkFile then
            self:EnsureFolder()
            local ok, res = pcall(checkFile, pathFor(name))
            return ok and res == true
        end
        return memoryStore[name] ~= nil
    end

    function adapter:Write(name: string, payload: string): (boolean, string?)
        if hasFileSystem and writeFile then
            self:EnsureFolder()
            local ok, err = pcall(writeFile, pathFor(name), payload)
            if not ok then
                return false, tostring(err)
            end
            return true, nil
        end
        memoryStore[name] = payload
        return true, nil
    end

    function adapter:Read(name: string): (boolean, string)
        if hasFileSystem and readFile then
            if not self:Exists(name) then
                return false, "Config not found."
            end
            local ok, data = pcall(readFile, pathFor(name))
            if not ok or type(data) ~= "string" then
                return false, tostring(data)
            end
            return true, data
        end
        local data = memoryStore[name]
        if data == nil then
            return false, "Config not found."
        end
        return true, data
    end

    function adapter:Delete(name: string): (boolean, string?)
        if hasFileSystem then
            if not self:Exists(name) then
                return false, "Config not found."
            end
            if deleteFile then
                local ok, err = pcall(deleteFile, pathFor(name))
                if not ok then
                    return false, tostring(err)
                end
                return true, nil
            end
            return false, "Delete is not supported by this executor."
        end
        if memoryStore[name] == nil then
            return false, "Config not found."
        end
        memoryStore[name] = nil
        return true, nil
    end

    function adapter:ReadMeta(): (boolean, string)
        if hasFileSystem and checkFile and readFile then
            self:EnsureFolder()
            local okEx, exists = pcall(checkFile, metaPath())
            if not okEx or exists ~= true then
                return false, "Meta not found."
            end
            local ok, data = pcall(readFile, metaPath())
            if not ok or type(data) ~= "string" then
                return false, tostring(data)
            end
            return true, data
        end
        if memoryMeta == nil then
            return false, "Meta not found."
        end
        return true, memoryMeta
    end

    function adapter:WriteMeta(payload: string): (boolean, string?)
        if hasFileSystem and writeFile then
            self:EnsureFolder()
            local ok, err = pcall(writeFile, metaPath(), payload)
            if not ok then
                return false, tostring(err)
            end
            return true, nil
        end
        memoryMeta = payload
        return true, nil
    end

    function adapter:List(): { string }
        local names: { string } = {}
        if hasFileSystem and listFiles then
            self:EnsureFolder()
            local ok, files = pcall(listFiles, self.Folder)
            if ok and type(files) == "table" then
                for _, fullPath in ipairs(files) do
                    if type(fullPath) == "string" then
                        local fileName = fullPath:match("([^/\\]+)$") or fullPath
                        local stem = fileName:match("^(.+)%.json$")
                        if stem and #stem > 0 and stem:sub(1, 1) ~= "_" then
                            table.insert(names, stem)
                        end
                    end
                end
            end
        else
            for k in pairs(memoryStore) do
                if k:sub(1, 1) ~= "_" then
                    table.insert(names, k)
                end
            end
        end
        table.sort(names, function(a, b)
            return a:lower() < b:lower()
        end)
        return names
    end

    return adapter
end

local function tween(obj: Instance, info: TweenInfo, props: { [string]: any }): Tween
    LPH_ATTRIBUTES(VM(NONE))
    local t = TweenService:Create(obj, info, props)
    t:Play()
    return t
end

local function create(className: string, props: { [string]: any }, children: { Instance }?): any
    LPH_ATTRIBUTES(VM(NONE))
    local inst = Instance.new(className)
    for k, v in pairs(props) do
        if k ~= "Parent" then
            (inst :: any)[k] = v
        end
    end
    if children then
        for _, child in ipairs(children) do
            child.Parent = inst
        end
    end
    if props.Parent ~= nil then
        inst.Parent = props.Parent
    end
    return inst
end

local function sanitizeConfigName(raw: string): string
    local trimmed = raw:match("^%s*(.-)%s*$") or ""
    local cleaned = trimmed:gsub("[^%w_%-%s]", ""):gsub("%s+", "_"):gsub("^_+", "")
    if #cleaned > 32 then
        cleaned = cleaned:sub(1, 32)
    end
    return cleaned
end

local function roundToStep(value: number, minVal: number, maxVal: number, step: number): number
    if step <= 0 then
        return math.clamp(value, minVal, maxVal)
    end
    local snapped = minVal + math.floor(((value - minVal) / step) + 0.5) * step
    local decimals = 0
    local stepStr = tostring(step)
    local dot = stepStr:find("%.")
    if dot then
        decimals = #stepStr - dot
    end
    local mult = 10 ^ decimals
    snapped = math.floor(snapped * mult + 0.5) / mult
    return math.clamp(snapped, minVal, maxVal)
end

local function clampSliderExact(value: number, minVal: number, maxVal: number): number
    local clamped = math.clamp(value, minVal, maxVal)
    return math.floor(clamped * 1000 + 0.5) / 1000
end

local function formatSliderRaw(value: number, step: number): string
    local minDecimals = 0
    local stepStr = tostring(step)
    local dot = stepStr:find("%.")
    if dot then
        minDecimals = math.min(#stepStr - dot, 3)
    end

    local rounded3 = math.floor(value * 1000 + 0.5) / 1000
    local full = string.format("%.3f", rounded3)
    local intPart, fracPart = full:match("^(-?%d+)%.(%d+)$")
    if not intPart or not fracPart then
        return tostring(rounded3)
    end

    local trimmedFrac = fracPart:gsub("0+$", "")
    local targetDecimals = math.max(minDecimals, #trimmedFrac)
    if targetDecimals <= 0 then
        return intPart
    end
    return string.format("%." .. tostring(targetDecimals) .. "f", rounded3)
end

local function formatSliderValue(value: number, step: number, suffix: string): string
    return formatSliderRaw(value, step) .. suffix
end

local SHORT_KEY_NAMES: { [string]: string } = {
    LeftShift = "Lshift",
    RightShift = "Rshift",
    LeftControl = "Lctrl",
    RightControl = "Rctrl",
    LeftAlt = "Lalt",
    RightAlt = "Ralt",
    CapsLock = "Caps",
    Return = "Enter",
    Backspace = "Bksp",
    Space = "Space",
    Insert = "Ins",
    Delete = "Del",
    PageUp = "Pgup",
    PageDown = "Pgdn",
    MouseButton1 = "Mb1",
    MouseButton2 = "Mb2",
    MouseButton3 = "Mb3",
    Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
    Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
}

local function formatBindName(bind: EnumItem?): string
    if bind == nil then
        return "None"
    end
    local raw = bind.Name
    if SHORT_KEY_NAMES[raw] then
        return SHORT_KEY_NAMES[raw]
    end
    local clipped = if #raw > 6 then raw:sub(1, 6) else raw
    return string.upper(clipped:sub(1, 1)) .. string.lower(clipped:sub(2))
end

local function serializeValue(v: any): any
    local t = typeof(v)
    if t == "boolean" or t == "number" or t == "string" then
        if t == "number" and (v ~= v or v == math.huge or v == -math.huge) then
            return nil
        end
        return v
    elseif t == "Color3" then
        return {
            __type = "Color3",
            r = math.floor(v.R * 1000 + 0.5) / 1000,
            g = math.floor(v.G * 1000 + 0.5) / 1000,
            b = math.floor(v.B * 1000 + 0.5) / 1000,
        }
    elseif t == "table" and v.__type == "Keybind" then
        return {
            __type = "Keybind",
            enumType = v.enumType,
            name = v.name,
            mode = v.mode,
        }
    elseif t == "table" and v.__type == "Multi" and type(v.items) == "table" then
        local copied = {}
        for _, item in ipairs(v.items) do
            if type(item) == "string" then
                table.insert(copied, item)
            end
        end
        return {
            __type = "Multi",
            items = copied,
        }
    end
    return nil
end

local function deserializeColor(raw: any): Color3?
    if typeof(raw) == "Color3" then
        return raw
    end
    if type(raw) == "table" and raw.__type == "Color3" then
        local r = tonumber(raw.r)
        local g = tonumber(raw.g)
        local b = tonumber(raw.b)
        if r and g and b then
            return Color3.new(math.clamp(r, 0, 1), math.clamp(g, 0, 1), math.clamp(b, 0, 1))
        end
    end
    return nil
end

local function deserializeBind(raw: any): (EnumItem?, string?)
    if type(raw) ~= "table" or raw.__type ~= "Keybind" then
        return nil, nil
    end
    local mode = if type(raw.mode) == "string" then raw.mode else nil
    if type(raw.name) == "string" and #raw.name > 0 then
        if raw.enumType == "UserInputType" then
            local ok, item = pcall(function()
                return (Enum.UserInputType :: any)[raw.name]
            end)
            if ok and typeof(item) == "EnumItem" then
                return item, mode
            end
        else
            local ok, item = pcall(function()
                return (Enum.KeyCode :: any)[raw.name]
            end)
            if ok and typeof(item) == "EnumItem" then
                return item, mode
            end
        end
    end
    return nil, mode
end

local function getViewportSize(): Vector2
    local cam = workspace.CurrentCamera
    if cam and cam.ViewportSize.X > 0 and cam.ViewportSize.Y > 0 then
        return cam.ViewportSize
    end
    return Vector2.new(1280, 720)
end

local function isPointerBegin(input: InputObject): boolean
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

local function isPointerMove(input: InputObject): boolean
    return input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch
end

local function addShadow(parent: Instance, color: Color3, spread: number, transparency: number, zIndex: number): ImageLabel
    LPH_ATTRIBUTES(VM(NONE))
    return create("ImageLabel", {
        Name = "AmbientShadow",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 3),
        Size = UDim2.new(1, spread * 2, 1, spread * 2),
        BackgroundTransparency = 1,
        Image = SHADOW_ASSET,
        ImageColor3 = color,
        ImageTransparency = transparency,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = SHADOW_SLICE,
        ZIndex = zIndex,
        Parent = parent,
    })
end

local function addGlassBorder(parent: Instance, transparency: number): UIStroke
    LPH_ATTRIBUTES(VM(NONE))
    local stroke = create("UIStroke", {
        Color = Theme.Hairline,
        Thickness = 1,
        Transparency = transparency,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = parent,
    })
    create("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0.00, Theme.FrostWhite),
            ColorSequenceKeypoint.new(0.32, Theme.IcePale),
            ColorSequenceKeypoint.new(1.00, Theme.IceDeep),
        }),
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0.00, 0.00),
            NumberSequenceKeypoint.new(0.35, 0.34),
            NumberSequenceKeypoint.new(1.00, 0.58),
        }),
        Parent = stroke,
    })
    return stroke
end

local function playShineEffect(button: GuiObject, zIndex: number)
    local sweepClip = button:FindFirstChild("__FrostSweepClip") :: Frame?
    if not sweepClip then
        sweepClip = create("Frame", {
            Name = "__FrostSweepClip",
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            ClipsDescendants = true,
            ZIndex = zIndex,
            Parent = button,
        })
        local corner = button:FindFirstChildOfClass("UICorner")
        if corner then
            create("UICorner", { CornerRadius = corner.CornerRadius, Parent = sweepClip })
        end
    end

    local band = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(-0.25, 0, 0.5, 0),
        Size = UDim2.new(0, 34, 1.9, 0),
        Rotation = 22,
        BackgroundColor3 = Theme.FrostWhite,
        BackgroundTransparency = 0.78,
        BorderSizePixel = 0,
        ZIndex = zIndex + 1,
        Parent = sweepClip,
    }, {
        create("UIGradient", {
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0.0, 1.0),
                NumberSequenceKeypoint.new(0.5, 0.0),
                NumberSequenceKeypoint.new(1.0, 1.0),
            }),
        }),
    })

    tween(band, TweenInfo.new(0.36, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
        Position = UDim2.new(1.25, 0, 0.5, 0),
        BackgroundTransparency = 0.96,
    })
    task.delay(0.38, function()
        if band.Parent then
            band:Destroy()
        end
    end)
end

local function makeIcicle(
    parent: Instance,
    xPos: UDim,
    topWidth: number,
    heightPx: number,
    baseTransp: number,
    zIndex: number
): Frame
    local holder = create("Frame", {
        Name = "Icicle",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(xPos.Scale, xPos.Offset, 0, 0),
        Size = UDim2.fromOffset(topWidth + 2, heightPx),
        BackgroundTransparency = 1,
        ZIndex = zIndex,
        Parent = parent,
    })

    create("Frame", {
        Name = "Meniscus",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.fromScale(0.5, 0),
        Size = UDim2.fromOffset(topWidth + 1, 1),
        BackgroundColor3 = Theme.FrostWhite,
        BackgroundTransparency = math.clamp(baseTransp - 0.04, 0.16, 0.85),
        BorderSizePixel = 0,
        ZIndex = zIndex,
        Parent = holder,
    })

    local stepY = if heightPx <= 8 then 1 else 2
    local steps = math.max(3, math.ceil(heightPx / stepY))
    for i = 0, steps - 1 do
        local frac = i / math.max(steps - 1, 1)
        local w = math.max(1, math.floor(topWidth * ((1 - frac) ^ 0.92) + 0.4))
        local y = i * stepY
        local h = math.min(stepY + 1, heightPx - y)
        if h <= 0 then
            break
        end
        local sliceTransp = math.clamp(baseTransp + frac * 0.36, 0.22, 0.90)

        local slice = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, y),
            Size = UDim2.fromOffset(w, h),
            BackgroundColor3 = Color3.fromRGB(255, 255, 255),
            BackgroundTransparency = sliceTransp,
            BorderSizePixel = 0,
            ZIndex = zIndex,
            Parent = holder,
        })

        create("UIGradient", {
            Rotation = 0,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.00, Theme.IceDeep),
                ColorSequenceKeypoint.new(0.30, Theme.FrostWhite),
                ColorSequenceKeypoint.new(0.64, Theme.IceBlue),
                ColorSequenceKeypoint.new(1.00, Theme.IceSmoke),
            }),
            Parent = slice,
        })
    end

    if heightPx >= 9 then
        create("Frame", {
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 0, 1, 0),
            Size = UDim2.fromOffset(1, 2),
            BackgroundColor3 = Theme.FrostWhite,
            BackgroundTransparency = math.clamp(baseTransp + 0.10, 0.26, 0.78),
            BorderSizePixel = 0,
            ZIndex = zIndex + 1,
            Parent = holder,
        })
    end

    return holder
end

local function makeSnowflake(
    parent: Instance,
    sizePx: number,
    transparency: number,
    detailed: boolean,
    zIndex: number
): Frame
    LPH_ATTRIBUTES(VM(NONE))
    local root = create("Frame", {
        Name = "Snowflake",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(sizePx, sizePx),
        BackgroundTransparency = 1,
        ZIndex = zIndex,
        Parent = parent,
    })

    local half = sizePx * 0.5

    for i = 0, 5 do
        local deg = i * 60
        local rayPivot = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(sizePx, sizePx),
            Rotation = deg,
            BackgroundTransparency = 1,
            ZIndex = zIndex,
            Parent = root,
        })

        create("Frame", {
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(1, math.max(4, math.floor(half))),
            BackgroundColor3 = Theme.FrostWhite,
            BackgroundTransparency = transparency,
            BorderSizePixel = 0,
            ZIndex = zIndex,
            Parent = rayPivot,
        }, {
            create("UIGradient", {
                Rotation = 90,
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0.0, 0.45),
                    NumberSequenceKeypoint.new(0.25, 0.0),
                    NumberSequenceKeypoint.new(1.0, 0.05),
                }),
            }),
        })

        if detailed and sizePx >= 14 then

            local outerDist = math.floor(half * 0.62)
            local outerLen = math.max(3, math.floor(half * 0.44))
            for _, sign in ipairs({ -1, 1 }) do
                create("Frame", {
                    AnchorPoint = Vector2.new(0.5, 1),
                    Position = UDim2.new(0.5, 0, 0.5, -outerDist + 1),
                    Size = UDim2.fromOffset(1, outerLen),
                    Rotation = sign * 60,
                    BackgroundColor3 = Theme.FrostWhite,
                    BackgroundTransparency = math.clamp(transparency + 0.08, 0.05, 0.92),
                    BorderSizePixel = 0,
                    ZIndex = zIndex,
                    Parent = rayPivot,
                })
            end

            if sizePx >= 16 then
                local innerDist = math.max(2, math.floor(half * 0.32))
                local innerLen = math.max(2, math.floor(half * 0.34))
                create("Frame", {
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.new(0.5, 0, 0.5, -innerDist),
                    Size = UDim2.fromOffset(innerLen, 1),
                    BackgroundColor3 = Theme.IcePale,
                    BackgroundTransparency = math.clamp(transparency + 0.16, 0.10, 0.94),
                    BorderSizePixel = 0,
                    ZIndex = zIndex,
                    Parent = rayPivot,
                })
            end
        elseif sizePx >= 10 then

            local outerDist = math.floor(half * 0.58)
            local outerLen = math.max(2, math.floor(half * 0.36))
            for _, sign in ipairs({ -1, 1 }) do
                create("Frame", {
                    AnchorPoint = Vector2.new(0.5, 1),
                    Position = UDim2.new(0.5, 0, 0.5, -outerDist + 1),
                    Size = UDim2.fromOffset(1, outerLen),
                    Rotation = sign * 60,
                    BackgroundColor3 = Theme.IcePale,
                    BackgroundTransparency = math.clamp(transparency + 0.14, 0.10, 0.94),
                    BorderSizePixel = 0,
                    ZIndex = zIndex,
                    Parent = rayPivot,
                })
            end
        end
    end

    local coreSz = if sizePx >= 16 then 3 else 2
    create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(coreSz, coreSz),
        Rotation = 45,
        BackgroundColor3 = Theme.FrostWhite,
        BackgroundTransparency = math.clamp(transparency, 0.04, 0.90),
        BorderSizePixel = 0,
        ZIndex = zIndex + 1,
        Parent = root,
    })

    return root
end

type PadlockIconAPI = {
    Root: Frame,
    SetLocked: (locked: boolean) -> (),
}

local function makeLockIcon(parent: Instance, zIndex: number): PadlockIconAPI
    local holder = create("Frame", {
        Name = "LockIcon",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(12, 13),
        BackgroundTransparency = 1,
        ClipsDescendants = false,
        ZIndex = zIndex,
        Parent = parent,
    })

    local shackleClip = create("Frame", {
        Name = "ShackleClip",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 0),
        Size = UDim2.fromOffset(10, 7),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        ZIndex = zIndex,
        Parent = holder,
    })

    local shackle = create("Frame", {
        Name = "Shackle",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, -1, 0, 0),
        Size = UDim2.fromOffset(5, 7),
        BackgroundTransparency = 1,
        ZIndex = zIndex,
        Parent = shackleClip,
    }, {
        create("UICorner", { CornerRadius = UDim.new(1, 0) }),
    })

    local shackleStroke = create("UIStroke", {
        Color = Theme.Hairline,
        Thickness = 1.2,
        Transparency = 0.34,
        Parent = shackle,
    })

    local openGap = create("Frame", {
        Name = "OpenGap",
        Position = UDim2.fromOffset(6, 4),
        Size = UDim2.fromOffset(4, 3),
        BackgroundColor3 = Theme.ChromeBg,
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        Visible = true,
        ZIndex = zIndex + 1,
        Parent = shackleClip,
    })

    local body = create("Frame", {
        Name = "LockBody",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -1),
        Size = UDim2.fromOffset(9, 6),
        BackgroundColor3 = Theme.TrackBg,
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0,
        ZIndex = zIndex + 2,
        Parent = holder,
    }, {
        create("UICorner", { CornerRadius = UDim.new(0, 2) }),
    })

    local bodyStroke = create("UIStroke", {
        Color = Theme.Hairline,
        Thickness = 1.2,
        Transparency = 0.34,
        Parent = body,
    })

    local keyhole = create("Frame", {
        Name = "Keyhole",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(2, 3),
        BackgroundColor3 = Theme.Hairline,
        BackgroundTransparency = 0.34,
        BorderSizePixel = 0,
        ZIndex = zIndex + 3,
        Parent = body,
    }, {
        create("UICorner", { CornerRadius = UDim.new(1, 0) }),
    })

    return {
        Root = holder,
        SetLocked = function(locked: boolean)
            local tr = if locked then 0.04 else 0.34
            openGap.Visible = not locked
            tween(shackle, TweenFast, {
                Position = if locked then UDim2.new(0.5, 0, 0, 2) else UDim2.new(0.5, -1, 0, 0),
            })
            tween(shackleStroke, TweenFast, { Transparency = tr })
            tween(bodyStroke, TweenFast, { Transparency = tr })
            tween(keyhole, TweenFast, { BackgroundTransparency = tr })
        end,
    }
end

type SnowParticle = {
    Obj: Frame,
    IsCrystal: boolean,
    X: number,
    Y: number,
    SpeedY: number,
    DriftX: number,
    WindScale: number,
    SwayAmp: number,
    SwayFreq: number,
    Phase: number,
    Rot: number,
    RotSpeed: number,
}

type SnowEngine = {
    Enabled: boolean,
    WindowVisible: boolean,
    Container: Frame,
    SetEnabled: (self: SnowEngine, state: boolean) -> (),
    SetWindowVisible: (self: SnowEngine, visible: boolean) -> (),
    Destroy: (self: SnowEngine) -> (),
}

local function createSnowfall(parent: Instance, zIndex: number): SnowEngine
    LPH_ATTRIBUTES(VM(NONE))
    local randomGen = Random.new()

    local container = create("Frame", {
        Name = "SnowLayer",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        ZIndex = zIndex,
        Parent = parent,
    })

    create("Frame", {
        Name = "ColdFrostHaze",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0.22, 0),
        BackgroundColor3 = Theme.IceMid,
        BackgroundTransparency = 0.92,
        BorderSizePixel = 0,
        ZIndex = zIndex,
        Parent = container,
    }, {
        create("UIGradient", {
            Rotation = -90,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0.0, 0.15),
                NumberSequenceKeypoint.new(0.55, 0.78),
                NumberSequenceKeypoint.new(1.0, 1.0),
            }),
        }),
    })

    local particles: { SnowParticle } = {}

    for i = 1, 36 do
        local sz = if i % 3 == 0 then 2 else 1
        local mote = create("Frame", {
            Name = "Dust_" .. tostring(i),
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(sz, sz),
            BackgroundColor3 = Theme.FrostWhite,
            BackgroundTransparency = randomGen:NextNumber(0.56, 0.84),
            BorderSizePixel = 0,
            ZIndex = zIndex + 1,
            Parent = container,
        }, {
            create("UICorner", { CornerRadius = UDim.new(1, 0) }),
        })

        table.insert(particles, {
            Obj = mote,
            IsCrystal = false,
            X = randomGen:NextNumber(0, 1),
            Y = randomGen:NextNumber(0, 1),
            SpeedY = randomGen:NextNumber(0.024, 0.054),
            DriftX = randomGen:NextNumber(-0.004, 0.012),
            WindScale = 0.45,
            SwayAmp = randomGen:NextNumber(0.005, 0.014),
            SwayFreq = randomGen:NextNumber(0.55, 1.15),
            Phase = randomGen:NextNumber(0, math.pi * 2),
            Rot = 0,
            RotSpeed = 0,
        })
    end

    for i = 1, 22 do
        local sz = randomGen:NextInteger(2, 3)
        local flake = create("Frame", {
            Name = "MidFlake_" .. tostring(i),
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(sz, sz),
            BackgroundColor3 = if i % 4 == 0 then Theme.IcePale else Theme.FrostWhite,
            BackgroundTransparency = randomGen:NextNumber(0.36, 0.64),
            BorderSizePixel = 0,
            ZIndex = zIndex + 1,
            Parent = container,
        }, {
            create("UICorner", { CornerRadius = UDim.new(1, 0) }),
        })

        table.insert(particles, {
            Obj = flake,
            IsCrystal = false,
            X = randomGen:NextNumber(0, 1),
            Y = randomGen:NextNumber(0, 1),
            SpeedY = randomGen:NextNumber(0.052, 0.095),
            DriftX = randomGen:NextNumber(-0.006, 0.018),
            WindScale = 0.85,
            SwayAmp = randomGen:NextNumber(0.010, 0.024),
            SwayFreq = randomGen:NextNumber(0.75, 1.45),
            Phase = randomGen:NextNumber(0, math.pi * 2),
            Rot = 0,
            RotSpeed = 0,
        })
    end

    for i = 1, 10 do
        local bokeh = create("Frame", {
            Name = "Bokeh_" .. tostring(i),
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(4, 4),
            BackgroundColor3 = Theme.FrostWhite,
            BackgroundTransparency = randomGen:NextNumber(0.45, 0.68),
            BorderSizePixel = 0,
            ZIndex = zIndex + 1,
            Parent = container,
        }, {
            create("UICorner", { CornerRadius = UDim.new(1, 0) }),
            create("UIStroke", {
                Color = Theme.IcePale,
                Thickness = 1.5,
                Transparency = 0.84,
            }),
        })

        table.insert(particles, {
            Obj = bokeh,
            IsCrystal = false,
            X = randomGen:NextNumber(0, 1),
            Y = randomGen:NextNumber(0, 1),
            SpeedY = randomGen:NextNumber(0.088, 0.135),
            DriftX = randomGen:NextNumber(0.002, 0.022),
            WindScale = 1.15,
            SwayAmp = randomGen:NextNumber(0.014, 0.028),
            SwayFreq = randomGen:NextNumber(0.85, 1.55),
            Phase = randomGen:NextNumber(0, math.pi * 2),
            Rot = 0,
            RotSpeed = 0,
        })
    end

    for i = 1, 10 do
        local sz = randomGen:NextInteger(11, 16)
        local transp = randomGen:NextNumber(0.52, 0.76)
        local crystal = makeSnowflake(container, sz, transp, sz >= 14, zIndex + 2)
        local dir = if randomGen:NextNumber() > 0.5 then 1 else -1

        table.insert(particles, {
            Obj = crystal,
            IsCrystal = true,
            X = randomGen:NextNumber(0, 1),
            Y = randomGen:NextNumber(0, 1),
            SpeedY = randomGen:NextNumber(0.042, 0.082),
            DriftX = randomGen:NextNumber(-0.004, 0.016),
            WindScale = 0.95,
            SwayAmp = randomGen:NextNumber(0.015, 0.032),
            SwayFreq = randomGen:NextNumber(0.60, 1.20),
            Phase = randomGen:NextNumber(0, math.pi * 2),
            Rot = randomGen:NextNumber(0, 360),
            RotSpeed = dir * randomGen:NextNumber(10, 26),
        })
    end

    local engine = {} :: SnowEngine
    engine.Enabled = true
    engine.WindowVisible = true
    engine.Container = container

    local elapsed = 0
    local conn: RBXScriptConnection? = nil

    local step = function(dt: number)
        if not engine.Enabled or not engine.WindowVisible then
            return
        end
        local stepTime = math.min(dt, 0.05)
        elapsed += stepTime

        local wind = math.sin(elapsed * 0.28) * 0.015 + math.sin(elapsed * 0.73) * 0.006

        for _, p in ipairs(particles) do
            p.Y += p.SpeedY * stepTime
            p.X += (p.DriftX + wind * p.WindScale) * stepTime

            if p.Y > 1.06 then
                p.Y = -0.06
                p.X = randomGen:NextNumber(0, 1)
            end
            if p.X > 1.06 then
                p.X = -0.05
            elseif p.X < -0.06 then
                p.X = 1.05
            end

            local swayX = p.X + math.sin(elapsed * p.SwayFreq + p.Phase) * p.SwayAmp
            p.Obj.Position = UDim2.fromScale(swayX, p.Y)

            if p.IsCrystal then
                p.Rot = (p.Rot + p.RotSpeed * stepTime) % 360
                p.Obj.Rotation = p.Rot
            end
        end
    end

    conn = RunService.RenderStepped:Connect(step)

    function engine:SetEnabled(state: boolean)
        self.Enabled = state
        container.Visible = state
    end

    function engine:SetWindowVisible(visible: boolean)
        self.WindowVisible = visible
    end

    function engine:Destroy()
        if conn then
            conn:Disconnect()
            conn = nil
        end
        container:Destroy()
    end

    return engine
end

type MiniSnowConfig = {
    DustCount: number,
    MidCount: number,
    BokehCount: number,
    CrystalCount: number,
    CrystalMinSize: number,
    CrystalMaxSize: number,
    Seed: number,
    TimeOffset: number,
    SpeedScale: number,
}

local function createSmallSnowfall(parent: Instance, zIndex: number, cfg: MiniSnowConfig): SnowEngine
    LPH_ATTRIBUTES(VM(NONE))
    local randomGen = Random.new(cfg.Seed)

    local container = create("Frame", {
        Name = "MobileSnowLayer",
        Position = UDim2.fromOffset(1, 1),
        Size = UDim2.new(1, -2, 1, -2),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        ZIndex = zIndex,
        Parent = parent,
    })

    create("Frame", {
        Name = "ColdFrostHaze",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0.28, 0),
        BackgroundColor3 = Theme.IceMid,
        BackgroundTransparency = 0.93,
        BorderSizePixel = 0,
        ZIndex = zIndex,
        Parent = container,
    }, {
        create("UIGradient", {
            Rotation = -90,
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0.0, 0.20),
                NumberSequenceKeypoint.new(0.60, 0.80),
                NumberSequenceKeypoint.new(1.0, 1.0),
            }),
        }),
    })

    local particles: { SnowParticle } = {}
    local speedScale = cfg.SpeedScale

    for i = 1, cfg.DustCount do
        local mote = create("Frame", {
            Name = "MiniDust_" .. tostring(i),
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(1, 1),
            BackgroundColor3 = Theme.FrostWhite,
            BackgroundTransparency = randomGen:NextNumber(0.52, 0.82),
            BorderSizePixel = 0,
            ZIndex = zIndex,
            Parent = container,
        }, {
            create("UICorner", { CornerRadius = UDim.new(1, 0) }),
        })

        table.insert(particles, {
            Obj = mote,
            IsCrystal = false,
            X = randomGen:NextNumber(0, 1),
            Y = randomGen:NextNumber(0, 1),
            SpeedY = randomGen:NextNumber(0.026, 0.052) * speedScale,
            DriftX = randomGen:NextNumber(-0.008, 0.016),
            WindScale = 0.50,
            SwayAmp = randomGen:NextNumber(0.010, 0.022),
            SwayFreq = randomGen:NextNumber(0.60, 1.25),
            Phase = randomGen:NextNumber(0, math.pi * 2),
            Rot = 0,
            RotSpeed = 0,
        })
    end

    for i = 1, cfg.MidCount do
        local sz = if i % 3 == 0 then 2 else 1
        local flake = create("Frame", {
            Name = "MiniMid_" .. tostring(i),
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(sz, sz),
            BackgroundColor3 = if i % 3 == 0 then Theme.IcePale else Theme.FrostWhite,
            BackgroundTransparency = randomGen:NextNumber(0.38, 0.68),
            BorderSizePixel = 0,
            ZIndex = zIndex,
            Parent = container,
        }, {
            create("UICorner", { CornerRadius = UDim.new(1, 0) }),
        })

        table.insert(particles, {
            Obj = flake,
            IsCrystal = false,
            X = randomGen:NextNumber(0, 1),
            Y = randomGen:NextNumber(0, 1),
            SpeedY = randomGen:NextNumber(0.048, 0.088) * speedScale,
            DriftX = randomGen:NextNumber(-0.010, 0.022),
            WindScale = 0.85,
            SwayAmp = randomGen:NextNumber(0.014, 0.028),
            SwayFreq = randomGen:NextNumber(0.75, 1.45),
            Phase = randomGen:NextNumber(0, math.pi * 2),
            Rot = 0,
            RotSpeed = 0,
        })
    end

    for i = 1, cfg.BokehCount do
        local bokeh = create("Frame", {
            Name = "MiniBokeh_" .. tostring(i),
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(3, 3),
            BackgroundColor3 = Theme.FrostWhite,
            BackgroundTransparency = randomGen:NextNumber(0.54, 0.74),
            BorderSizePixel = 0,
            ZIndex = zIndex,
            Parent = container,
        }, {
            create("UICorner", { CornerRadius = UDim.new(1, 0) }),
            create("UIStroke", {
                Color = Theme.IcePale,
                Thickness = 1,
                Transparency = 0.86,
            }),
        })

        table.insert(particles, {
            Obj = bokeh,
            IsCrystal = false,
            X = randomGen:NextNumber(0, 1),
            Y = randomGen:NextNumber(0, 1),
            SpeedY = randomGen:NextNumber(0.078, 0.115) * speedScale,
            DriftX = randomGen:NextNumber(0.002, 0.024),
            WindScale = 1.10,
            SwayAmp = randomGen:NextNumber(0.016, 0.030),
            SwayFreq = randomGen:NextNumber(0.85, 1.50),
            Phase = randomGen:NextNumber(0, math.pi * 2),
            Rot = 0,
            RotSpeed = 0,
        })
    end

    for i = 1, cfg.CrystalCount do
        local sz = randomGen:NextInteger(cfg.CrystalMinSize, cfg.CrystalMaxSize)
        local transp = randomGen:NextNumber(0.62, 0.80)
        local crystal = makeSnowflake(container, sz, transp, false, zIndex)
        local dir = if randomGen:NextNumber() > 0.5 then 1 else -1

        table.insert(particles, {
            Obj = crystal,
            IsCrystal = true,
            X = randomGen:NextNumber(0, 1),
            Y = randomGen:NextNumber(0, 1),
            SpeedY = randomGen:NextNumber(0.040, 0.072) * speedScale,
            DriftX = randomGen:NextNumber(-0.008, 0.018),
            WindScale = 0.90,
            SwayAmp = randomGen:NextNumber(0.018, 0.034),
            SwayFreq = randomGen:NextNumber(0.65, 1.25),
            Phase = randomGen:NextNumber(0, math.pi * 2),
            Rot = randomGen:NextNumber(0, 360),
            RotSpeed = dir * randomGen:NextNumber(12, 26),
        })
    end

    local engine = {} :: SnowEngine
    engine.Enabled = true
    engine.WindowVisible = true
    engine.Container = container

    local elapsed = cfg.TimeOffset
    local conn: RBXScriptConnection? = nil

    local function syncVisible()
        container.Visible = engine.Enabled and engine.WindowVisible
    end

    local step = function(dt: number)
        if not engine.Enabled or not engine.WindowVisible then
            return
        end
        local stepTime = math.min(dt, 0.05)
        elapsed += stepTime

        local wind = math.sin(elapsed * 0.28) * 0.022 + math.sin(elapsed * 0.73) * 0.010

        for _, p in ipairs(particles) do
            p.Y += p.SpeedY * stepTime
            p.X += (p.DriftX + wind * p.WindScale) * stepTime

            if p.Y > 1.12 then
                p.Y = -0.12
                p.X = randomGen:NextNumber(0.04, 0.96)
            end
            if p.X > 1.10 then
                p.X = -0.08
            elseif p.X < -0.10 then
                p.X = 1.08
            end

            local swayX = p.X + math.sin(elapsed * p.SwayFreq + p.Phase) * p.SwayAmp
            p.Obj.Position = UDim2.fromScale(swayX, p.Y)

            if p.IsCrystal then
                p.Rot = (p.Rot + p.RotSpeed * stepTime) % 360
                p.Obj.Rotation = p.Rot
            end
        end
    end

    conn = RunService.RenderStepped:Connect(step)
    syncVisible()

    function engine:SetEnabled(state: boolean)
        self.Enabled = state
        syncVisible()
    end

    function engine:SetWindowVisible(visible: boolean)
        self.WindowVisible = visible
        syncVisible()
    end

    function engine:Destroy()
        if conn then
            conn:Disconnect()
            conn = nil
        end
        container:Destroy()
    end

    return engine
end

local FrostCC = {}
FrostCC.Version = "4.1.0"

export type FlagEntry = {
    Kind: string,
    Default: any?,
    Get: () -> any,
    Set: (value: any, silent: boolean?) -> (),
}

export type WindowAPI = {
    ScreenGui: ScreenGui,
    Flags: { [string]: FlagEntry },
    CreateTab: (self: WindowAPI, name: string) -> any,
    Notify: (self: WindowAPI, title: string, message: string, duration: number?) -> (),
    SetOpen: (self: WindowAPI, open: boolean) -> (),
    IsOpen: (self: WindowAPI) -> boolean,
    GetScale: (self: WindowAPI) -> number,
    SetScale: (self: WindowAPI, scale: number) -> (),
    GetNotificationPosition: (self: WindowAPI) -> string,
    SetNotificationPosition: (self: WindowAPI, position: string) -> (),
    IsNotificationsDisabled: (self: WindowAPI) -> boolean,
    SetNotificationsDisabled: (self: WindowAPI, disabled: boolean) -> (),
    SetMobileButtonVisible: (self: WindowAPI, visible: boolean) -> (),
    SetSnowfallEnabled: (self: WindowAPI, enabled: boolean) -> (),
    SetPlayerPreviewVisible: (self: WindowAPI, visible: boolean) -> (),
    IsPlayerPreviewVisible: (self: WindowAPI) -> boolean,
    SetKeybindListVisible: (self: WindowAPI, visible: boolean) -> (),
    IsKeybindListVisible: (self: WindowAPI) -> boolean,
    GetMenuBind: (self: WindowAPI) -> EnumItem?,
    SetMenuBind: (self: WindowAPI, bind: EnumItem?) -> (),
    GetPreview: (self: WindowAPI) -> any,
    SetLocked: (self: WindowAPI, locked: boolean) -> (),
    Config: {
        Storage: StorageBackend,
        Create: (name: string) -> (boolean, string),
        Save: (name: string) -> (boolean, string),
        Load: (name: string, silent: boolean?) -> (boolean, string),
        Overwrite: (name: string) -> (boolean, string),
        Delete: (name: string) -> (boolean, string),
        Reset: () -> (boolean, string),
        Refresh: () -> { string },
        GetActive: () -> string,
        SetActive: (name: string) -> (),
        GetAutoLoad: () -> string,
        SetAutoLoad: (name: string) -> (boolean, string),
        ClearAutoLoad: () -> (boolean, string),
        IsAutoSaveEnabled: () -> boolean,
        SetAutoSaveEnabled: (enabled: boolean) -> (),
        SetSyncCallback: (fn: (() -> ())?) -> (),
        RunAutoLoad: () -> (boolean, string?),
    },
    OnDestroy: (self: WindowAPI, fn: () -> ()) -> (),
    Destroy: (self: WindowAPI) -> (),
}

function FrostCC.CreateWindow(options: {
    Title: string?,
    ConfigFolder: string?,
    ToggleKey: EnumItem?,
    GuiName: string?,
}?): WindowAPI
    local opts = options or {}
    local titleText = opts.Title or "frost.cc"
    local configFolder = opts.ConfigFolder or "frost.cc_configs"
    local guiName = opts.GuiName or "frost.cc_UI"
    local toggleKey: EnumItem? = opts.ToggleKey or Enum.KeyCode.RightControl
    local suppressMenuToggleUntil = 0
    local activeKeybindListeners = 0

    local guiParent = getGuiParent()
    local existing = guiParent:FindFirstChild(guiName)
    if existing then
        existing:Destroy()
    end

    local connections: { RBXScriptConnection } = {}
    local function addConnection(c: RBXScriptConnection): RBXScriptConnection
        table.insert(connections, c)
        return c
    end

    local storage = createStorageAdapter(configFolder)
    local flags: { [string]: FlagEntry } = {}
    local destroyed = false
    local loadingConfig = false
    local onSettingChanged: (string?) -> () = function(_) end

    local BASE_WIDTH = 588
    local BASE_HEIGHT = 382

    local initViewport = getViewportSize()
    local autoScale = 1.0
    if initViewport.Y < 455 or initViewport.X < 670 then
        local fitY = (initViewport.Y * 0.84) / BASE_HEIGHT
        local fitX = (initViewport.X * 0.90) / BASE_WIDTH
        autoScale = roundToStep(math.min(fitY, fitX), 0.60, 1.00, 0.05)
    end

    local state = {
        Open = true,
        Scale = autoScale,
        Locked = false,
        Snowfall = true,
        MobileButtonVisible = true,
        PreviewVisible = false,
        PreviewHook = nil,
        KeybindListVisible = false,
        NotificationPosition = "Bottom Center",
        DisableNotifications = false,
        ActiveTabName = "",
        DraggingWindow = false,
    }

    local screenGui = create("ScreenGui", {
        Name = guiName,
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 100,
        Parent = guiParent,
    })

    local function getBottomNotifyOffset(): number
        local vp = getViewportSize()
        if vp.Y < 500 then
            return -16
        end
        return -24
    end

    local notifyBox = create("Frame", {
        Name = "FrostToasts",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 10, 1, getBottomNotifyOffset()),
        Size = UDim2.fromOffset(0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        ClipsDescendants = false,
        ZIndex = 200,
        Parent = screenGui,
    })

    local notifyList = create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 5),
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Bottom,
        Parent = notifyBox,
    })

    local function applyToastPlacement()
        notifyBox.AnchorPoint = Vector2.new(0.5, 1)
        notifyBox.Position = UDim2.new(0.5, 10, 1, getBottomNotifyOffset())
        notifyList.HorizontalAlignment = Enum.HorizontalAlignment.Center
        notifyList.VerticalAlignment = Enum.VerticalAlignment.Bottom
    end
    applyToastPlacement()

    local notifyCount = 0

    local function notify(title: string, message: string, duration: number?)
        LPH_ATTRIBUTES(VM(NONE))
        if destroyed or state.DisableNotifications or loadingConfig then
            return
        end
        local life = duration or 2.8
        notifyCount += 1

        local displayText = if type(message) == "string" and #message > 0
            then message
            else tostring(title or "")

        local vp = getViewportSize()
        local padL, padR, iconW, gap = 10, 12, 11, 7
        local chromeW = padL + iconW + gap + padR
        local maxPillW = math.max(200, math.floor(vp.X * 0.86))
        local maxTextW = math.max(120, maxPillW - chromeW)

        local textW = math.min(maxTextW, math.max(40, #displayText * 7))
        local textH = 14
        local okMeasure, bounds = pcall(function()
            return TextService:GetTextSize(displayText, 11, Theme.FontBold, Vector2.new(maxTextW, 120))
        end)
        if okMeasure and typeof(bounds) == "Vector2" and bounds.X > 0 then
            textW = math.min(maxTextW, math.ceil(bounds.X) + 6)
            textH = math.max(14, math.ceil(bounds.Y))
        end

        local pillW = math.clamp(textW + chromeW, 78, maxPillW)
        local finalTextW = math.max(20, pillW - chromeW)
        local isMultiLine = textH > 16
        local pillH = if isMultiLine then (textH + 12) else 25

        local slot = create("Frame", {
            Name = "ToastSlot",
            Size = UDim2.fromOffset(pillW, pillH),
            BackgroundTransparency = 1,
            ClipsDescendants = false,
            LayoutOrder = notifyCount,
            ZIndex = 200,
            Parent = notifyBox,
        })

        local holder = create("Frame", {
            Name = "ToastHolder",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 10),
            Size = UDim2.fromOffset(pillW, pillH),
            BackgroundTransparency = 1,
            ClipsDescendants = false,
            ZIndex = 200,
            Parent = slot,
        })

        local popScale = create("UIScale", {
            Scale = 0.92,
            Parent = holder,
        })

        local glow = create("ImageLabel", {
            Name = "FrostHalo",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, 0),
            Size = UDim2.new(1, 16, 1, 16),
            BackgroundTransparency = 1,
            Image = SHADOW_ASSET,
            ImageColor3 = Theme.IcePale,
            ImageTransparency = 1,
            ScaleType = Enum.ScaleType.Slice,
            SliceCenter = SHADOW_SLICE,
            ZIndex = 200,
            Parent = holder,
        })

        local card = create("Frame", {
            Name = "Toast",
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Theme.WindowTop,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = false,
            ZIndex = 201,
            Parent = holder,
        }, {
            create("UICorner", { CornerRadius = UDim.new(0, 7) }),
            create("UIGradient", {
                Rotation = 90,
                Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0.00, Theme.WindowTop),
                    ColorSequenceKeypoint.new(1.00, Theme.WindowBottom),
                }),
            }),
        })

        local stroke = addGlassBorder(card, 1)

        local content = create("Frame", {
            Name = "Body",
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            ZIndex = 202,
            Parent = card,
        }, {
            create("UIPadding", {
                PaddingLeft = UDim.new(0, padL),
                PaddingRight = UDim.new(0, padR),
            }),
            create("UIListLayout", {
                FillDirection = Enum.FillDirection.Horizontal,
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, gap),
            }),
        })

        local iconBox = create("Frame", {
            Name = "CheckIcon",
            Size = UDim2.fromOffset(iconW, iconW),
            BackgroundTransparency = 1,
            LayoutOrder = 1,
            ZIndex = 203,
            Parent = content,
        })

        local checkLeft = create("Frame", {
            Name = "CheckLeft",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.267, 0.631),
            Size = UDim2.fromOffset(5, 2),
            Rotation = 45,
            BackgroundColor3 = Theme.IcePale,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 204,
            Parent = iconBox,
        }, {
            create("UICorner", { CornerRadius = UDim.new(1, 0) }),
        })

        local checkRight = create("Frame", {
            Name = "CheckRight",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.589, 0.502),
            Size = UDim2.fromOffset(9, 2),
            Rotation = -45,
            BackgroundColor3 = Theme.IcePale,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 204,
            Parent = iconBox,
        }, {
            create("UICorner", { CornerRadius = UDim.new(1, 0) }),
        })

        local textLabel = create("TextLabel", {
            Name = "Message",
            Size = UDim2.fromOffset(finalTextW, pillH),
            BackgroundTransparency = 1,
            Font = Theme.FontBold,
            TextSize = 11,
            TextWrapped = isMultiLine,
            TextTruncate = Enum.TextTruncate.None,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Center,
            TextColor3 = Theme.FrostWhite,
            TextTransparency = 1,
            Text = displayText,
            LayoutOrder = 2,
            ZIndex = 203,
            Parent = content,
        })

        tween(holder, TweenSmooth, { Position = UDim2.new(0.5, 0, 0.5, 0) })
        tween(popScale, TweenSmooth, { Scale = 1 })
        tween(card, TweenSmooth, { BackgroundTransparency = 0.06 })
        tween(glow, TweenSmooth, { ImageTransparency = 0.74 })
        tween(stroke, TweenSmooth, { Transparency = 0.64 })
        tween(checkLeft, TweenSmooth, { BackgroundTransparency = 0 })
        tween(checkRight, TweenSmooth, { BackgroundTransparency = 0 })
        tween(textLabel, TweenSmooth, { TextTransparency = 0.04 })

        task.delay(life, function()
            if not slot.Parent then
                return
            end
            tween(holder, TweenFast, { Position = UDim2.new(0.5, 0, 0.5, 8) })
            tween(popScale, TweenFast, { Scale = 0.94 })
            tween(card, TweenFast, { BackgroundTransparency = 1 })
            tween(glow, TweenFast, { ImageTransparency = 1 })
            tween(stroke, TweenFast, { Transparency = 1 })
            tween(checkLeft, TweenFast, { BackgroundTransparency = 1 })
            tween(checkRight, TweenFast, { BackgroundTransparency = 1 })
            tween(textLabel, TweenFast, { TextTransparency = 1 })
            task.wait(0.20)
            if slot.Parent then
                slot:Destroy()
            end
        end)
    end

    local windowRoot = create("Frame", {
        Name = "MainWindowRoot",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(math.floor(initViewport.X * 0.5), math.floor(initViewport.Y * 0.5)),
        Size = UDim2.fromOffset(BASE_WIDTH, BASE_HEIGHT),
        BackgroundTransparency = 1,
        ClipsDescendants = false,
        ZIndex = 10,
        Parent = screenGui,
    })

    local windowScale = create("UIScale", {
        Name = "WindowScale",
        Scale = state.Scale,
        Parent = windowRoot,
    })

    addShadow(windowRoot, Color3.fromRGB(0, 0, 0), 18, 0.72, 8)

    local windowFrame = create("Frame", {
        Name = "MainCard",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.WindowTop,
        BackgroundTransparency = 0.06,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Active = true,
        ZIndex = 10,
        Parent = windowRoot,
    }, {
        create("UICorner", { CornerRadius = UDim.new(0, 10) }),
        create("UIGradient", {
            Rotation = 165,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.0, Theme.WindowTop),
                ColorSequenceKeypoint.new(1.0, Theme.WindowBottom),
            }),
        }),
    })

    addGlassBorder(windowFrame, 0.78)

    local snowEngine = createSnowfall(windowFrame, 11)

    local function clampWindowPosition(targetX: number, targetY: number): (number, number)
        local vp = getViewportSize()
        local scaledW = BASE_WIDTH * state.Scale
        local scaledH = BASE_HEIGHT * state.Scale
        local margin = 12

        local minX = math.min(vp.X * 0.5, scaledW * 0.5 - (scaledW - 140))
        local maxX = math.max(vp.X * 0.5, vp.X - scaledW * 0.5 + (scaledW - 140))
        if scaledW < vp.X - margin * 2 then
            minX = scaledW * 0.5 + margin
            maxX = vp.X - scaledW * 0.5 - margin
        end

        local minY = scaledH * 0.5 + 8
        local maxY = math.max(minY, vp.Y - scaledH * 0.5 - 8)
        if scaledH > vp.Y - 16 then
            minY = scaledH * 0.5 + 4
            maxY = vp.Y + scaledH * 0.5 - 52
        end

        return math.clamp(targetX, minX, maxX), math.clamp(targetY, minY, maxY)
    end

    local TOPBAR_H = 44

    local topBar = create("Frame", {
        Name = "TopChrome",
        Size = UDim2.new(1, 0, 0, TOPBAR_H),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Active = true,
        ZIndex = 20,
        Parent = windowFrame,
    }, {

        create("Frame", {
            Name = "BottomHairline",
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 0, 1, 0),
            Size = UDim2.new(1, -28, 0, 1),
            BackgroundColor3 = Theme.Hairline,
            BackgroundTransparency = 0.90,
            BorderSizePixel = 0,
            ZIndex = 22,
        }, {
            create("UIGradient", {
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0.0, 0.85),
                    NumberSequenceKeypoint.new(0.15, 0.0),
                    NumberSequenceKeypoint.new(0.85, 0.0),
                    NumberSequenceKeypoint.new(1.0, 0.85),
                }),
            }),
        }),
    })

    local brandGroup = create("Frame", {
        Name = "Brand",
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(0, 92, 1, 0),
        BackgroundTransparency = 1,
        ZIndex = 23,
        Parent = topBar,
    })

    local brandSnowflake = makeSnowflake(brandGroup, 15, 0.12, true, 24)
    brandSnowflake.Position = UDim2.new(0, 8, 0.5, 0)

    create("TextLabel", {
        Name = "Wordmark",
        Position = UDim2.fromOffset(23, 0),
        Size = UDim2.new(1, -23, 1, 0),
        BackgroundTransparency = 1,
        Font = Theme.FontMedium,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = Theme.Text,
        TextTransparency = 0.04,
        Text = titleText,
        ZIndex = 24,
        Parent = brandGroup,
    })

    local navRow = create("Frame", {
        Name = "NavTrack",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 112, 0.5, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.fromOffset(0, 28),
        BackgroundColor3 = Theme.TrackBg,
        BackgroundTransparency = 0.34,
        BorderSizePixel = 0,
        ZIndex = 23,
        Parent = topBar,
    }, {
        create("UICorner", { CornerRadius = UDim.new(0, 6) }),
        create("UIStroke", {
            Color = Theme.Hairline,
            Thickness = 1,
            Transparency = 0.90,
        }),
        create("UIPadding", {
            PaddingTop = UDim.new(0, 3),
            PaddingBottom = UDim.new(0, 3),
            PaddingLeft = UDim.new(0, 3),
            PaddingRight = UDim.new(0, 3),
        }),
        create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            VerticalAlignment = Enum.VerticalAlignment.Center,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 2),
        }),
    })

    local minimizeIcon = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(10, 1.5),
        BackgroundColor3 = Theme.Hairline,
        BackgroundTransparency = 0.38,
        BorderSizePixel = 0,
        ZIndex = 25,
    })

    local minimizeButton = create("TextButton", {
        Name = "MinimizeBtn",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0),
        Size = UDim2.fromOffset(24, 24),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 24,
        Parent = topBar,
    }, {
        minimizeIcon,
    })

    addConnection(minimizeButton.MouseEnter:Connect(function()
        tween(minimizeIcon, TweenMicro, { BackgroundTransparency = 0.0 })
    end))
    addConnection(minimizeButton.MouseLeave:Connect(function()
        tween(minimizeIcon, TweenMicro, { BackgroundTransparency = 0.38 })
    end))

    local dragInputObj: InputObject? = nil
    local dragStartPointer = Vector2.zero
    local dragStartWindow = Vector2.zero

    addConnection(topBar.InputBegan:Connect(function(input)
        if state.Locked then
            return
        end
        if isPointerBegin(input) then
            state.DraggingWindow = true
            dragInputObj = input
            dragStartPointer = Vector2.new(input.Position.X, input.Position.Y)
            dragStartWindow = Vector2.new(windowRoot.Position.X.Offset, windowRoot.Position.Y.Offset)
        end
    end))

    addConnection(UserInputService.InputChanged:Connect(function(input)
        if not state.DraggingWindow or state.Locked then
            return
        end
        if not isPointerMove(input) then
            return
        end
        if input.UserInputType == Enum.UserInputType.Touch and dragInputObj ~= nil and input ~= dragInputObj then
            return
        end
        local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStartPointer
        local cx, cy = clampWindowPosition(dragStartWindow.X + delta.X, dragStartWindow.Y + delta.Y)
        windowRoot.Position = UDim2.fromOffset(cx, cy)
    end))

    addConnection(UserInputService.InputEnded:Connect(function(input)
        if not state.DraggingWindow then
            return
        end
        if input == dragInputObj or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            state.DraggingWindow = false
            dragInputObj = nil
        end
    end))

    local contentStage = create("Frame", {
        Name = "ContentStage",
        Position = UDim2.fromOffset(0, TOPBAR_H),
        Size = UDim2.new(1, 0, 1, -TOPBAR_H),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        ZIndex = 16,
        Parent = windowFrame,
    })

    local UI_BTN_W = 84
    local UI_BTN_H = 26
    local LOCK_BTN_W = 84
    local LOCK_BTN_H = 24
    local DOCK_H = UI_BTN_H + LOCK_BTN_H
    local DETACH_THRESHOLD = 14
    local SNAP_RADIUS = 16

    local initInset = GuiService:GetGuiInset()
    local spawnX = 12
    local spawnY = math.floor(initInset.Y) + 10

    local buttonsPaired = true

    local dockHolder = create("Frame", {
        Name = "FrostMobileDockRoot",
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.fromOffset(spawnX, spawnY),
        Size = UDim2.fromOffset(UI_BTN_W, DOCK_H),
        BackgroundTransparency = 1,
        Visible = state.MobileButtonVisible,
        ZIndex = 150,
        Parent = screenGui,
    })

    local dockScale = create("UIScale", { Scale = 1, Parent = dockHolder })
    addShadow(dockHolder, Color3.fromRGB(0, 0, 0), 8, 0.78, 148)

    local dockFrame = create("Frame", {
        Name = "DockShell",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.ChromeBg,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 150,
        Parent = dockHolder,
    }, {
        create("UICorner", { CornerRadius = UDim.new(0, 7) }),
        create("UIGradient", {
            Rotation = 155,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.00, Theme.ControlTop),
                ColorSequenceKeypoint.new(0.50, Theme.IceDeep),
                ColorSequenceKeypoint.new(1.00, Theme.WindowTop),
            }),
        }),
    })

    local dockStroke = addGlassBorder(dockFrame, 0.68)

    local dockSnow = createSmallSnowfall(dockFrame, 151, {
        DustCount = 12,
        MidCount = 7,
        BokehCount = 3,
        CrystalCount = 3,
        CrystalMinSize = 7,
        CrystalMaxSize = 10,
        Seed = 2048,
        TimeOffset = 4.2,
        SpeedScale = 4.6,
    })

    local dockSeam = create("Frame", {
        Name = "ConjoinedSeam",
        Position = UDim2.fromOffset(4, UI_BTN_H),
        Size = UDim2.new(1, -8, 0, 1),
        BackgroundColor3 = Theme.Hairline,
        BackgroundTransparency = 0.86,
        BorderSizePixel = 0,
        ZIndex = 155,
        Parent = dockFrame,
    }, {
        create("UIGradient", {
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0.00, 0.85),
                NumberSequenceKeypoint.new(0.20, 0.00),
                NumberSequenceKeypoint.new(0.80, 0.00),
                NumberSequenceKeypoint.new(1.00, 0.85),
            }),
        }),
    })

    local menuBtnHolder = create("Frame", {
        Name = "FrostMobileRectRoot",
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.fromOffset(UI_BTN_W, UI_BTN_H),
        BackgroundTransparency = 1,
        Visible = true,
        ZIndex = 152,
        Parent = dockFrame,
    })

    local mobileScale = create("UIScale", { Scale = 1, Parent = menuBtnHolder })
    local mobileShadow = addShadow(menuBtnHolder, Color3.fromRGB(0, 0, 0), 8, 0.78, 148)
    mobileShadow.Visible = false

    local mobileCorner = create("UICorner", { CornerRadius = UDim.new(0, 0) })

    local menuToggleButton = create("TextButton", {
        Name = "FrostMobileButton",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.ChromeBg,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ClipsDescendants = true,
        ZIndex = 150,
        Parent = menuBtnHolder,
    }, {
        mobileCorner,
        create("UIGradient", {
            Rotation = 155,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.00, Theme.ControlTop),
                ColorSequenceKeypoint.new(0.55, Theme.IceDeep),
                ColorSequenceKeypoint.new(1.00, Theme.WindowTop),
            }),
        }),
    })

    local rectStroke = addGlassBorder(menuToggleButton, 1)

    local mobileSoloSnow = createSmallSnowfall(menuToggleButton, 151, {
        DustCount = 6,
        MidCount = 4,
        BokehCount = 2,
        CrystalCount = 2,
        CrystalMinSize = 7,
        CrystalMaxSize = 9,
        Seed = 4109,
        TimeOffset = 17.3,
        SpeedScale = 8.4,
    })

    local mobileSnowflake = makeSnowflake(menuToggleButton, 13, 0.04, false, 152)
    mobileSnowflake.Position = UDim2.new(0, 14, 0.5, 0)

    create("TextLabel", {
        Name = "RectLabel",
        Position = UDim2.fromOffset(25, 0),
        Size = UDim2.new(1, -28, 1, 0),
        BackgroundTransparency = 1,
        Font = Theme.FontMedium,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = Theme.Text,
        TextTransparency = 0.02,
        Text = titleText,
        ZIndex = 152,
        Parent = menuToggleButton,
    })

    local lockBtnHolder = create("Frame", {
        Name = "FrostLockRectRoot",
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.fromOffset(0, UI_BTN_H),
        Size = UDim2.fromOffset(LOCK_BTN_W, LOCK_BTN_H),
        BackgroundTransparency = 1,
        Visible = true,
        ZIndex = 152,
        Parent = dockFrame,
    })

    local lockScale = create("UIScale", { Scale = 1, Parent = lockBtnHolder })
    local lockShadow = addShadow(lockBtnHolder, Color3.fromRGB(0, 0, 0), 8, 0.78, 148)
    lockShadow.Visible = false

    local lockCorner = create("UICorner", { CornerRadius = UDim.new(0, 0) })

    local lockToggleButton = create("TextButton", {
        Name = "FrostLockButton",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.ChromeBg,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ClipsDescendants = true,
        ZIndex = 150,
        Parent = lockBtnHolder,
    }, {
        lockCorner,
        create("UIGradient", {
            Rotation = 155,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.0, Theme.ControlTop),
                ColorSequenceKeypoint.new(1.0, Theme.WindowTop),
            }),
        }),
    })

    local lockRectStroke = addGlassBorder(lockToggleButton, 1)

    local lockSoloSnow = createSmallSnowfall(lockToggleButton, 151, {
        DustCount = 6,
        MidCount = 4,
        BokehCount = 2,
        CrystalCount = 2,
        CrystalMinSize = 7,
        CrystalMaxSize = 9,
        Seed = 9823,
        TimeOffset = 53.9,
        SpeedScale = 9.0,
    })

    local lockIconHolder = create("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 8, 0.5, 0),
        Size = UDim2.fromOffset(12, 13),
        BackgroundTransparency = 1,
        ZIndex = 152,
        Parent = lockToggleButton,
    })
    local lockIcon = makeLockIcon(lockIconHolder, 152)

    local lockButtonLabel = create("TextLabel", {
        Name = "LockLabel",
        Position = UDim2.fromOffset(25, 0),
        Size = UDim2.new(1, -28, 1, 0),
        BackgroundTransparency = 1,
        Font = Theme.FontMedium,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = Theme.Text,
        TextTransparency = 0.26,
        Text = "Lock Ui",
        ZIndex = 152,
        Parent = lockToggleButton,
    })

    local function syncMobileSnow()
        local visible = state.MobileButtonVisible
        dockSnow:SetWindowVisible(visible and buttonsPaired)
        mobileSoloSnow:SetWindowVisible(visible and not buttonsPaired)
        lockSoloSnow:SetWindowVisible(visible and not buttonsPaired)
    end
    syncMobileSnow()

    local function clampTopLeftButton(x: number, y: number, w: number, h: number): (number, number)
        local vp = getViewportSize()
        local inset = GuiService:GetGuiInset()
        local pad = 6
        return math.clamp(x, pad, math.max(pad, vp.X - w - pad)),
               math.clamp(y, math.floor(inset.Y) + pad, math.max(math.floor(inset.Y) + pad, vp.Y - h - pad))
    end

    local function separateButtons()
        if not buttonsPaired then
            return
        end
        buttonsPaired = false
        local baseX = dockHolder.Position.X.Offset
        local baseY = dockHolder.Position.Y.Offset

        menuBtnHolder.Parent = screenGui
        menuBtnHolder.Position = UDim2.fromOffset(baseX, baseY)
        menuBtnHolder.Visible = state.MobileButtonVisible
        menuToggleButton.BackgroundTransparency = 0.12
        mobileCorner.CornerRadius = UDim.new(0, 6)
        mobileShadow.Visible = true
        rectStroke.Transparency = 0.64

        lockBtnHolder.Parent = screenGui
        lockBtnHolder.Position = UDim2.fromOffset(baseX, baseY + UI_BTN_H)
        lockBtnHolder.Visible = state.MobileButtonVisible
        lockToggleButton.BackgroundTransparency = 0.14
        lockCorner.CornerRadius = UDim.new(0, 6)
        lockShadow.Visible = true
        lockRectStroke.Transparency = 0.72

        dockHolder.Visible = false
        dockSeam.Visible = false
        syncMobileSnow()
    end

    local function dockButtons()
        if buttonsPaired then
            return
        end
        buttonsPaired = true
        local baseX, baseY = clampTopLeftButton(menuBtnHolder.Position.X.Offset, menuBtnHolder.Position.Y.Offset, UI_BTN_W, DOCK_H)

        dockHolder.Position = UDim2.fromOffset(baseX, baseY)
        dockHolder.Visible = state.MobileButtonVisible
        dockSeam.Visible = true

        menuToggleButton.BackgroundTransparency = 1
        mobileCorner.CornerRadius = UDim.new(0, 0)
        mobileShadow.Visible = false
        rectStroke.Transparency = 1
        menuBtnHolder.Parent = dockFrame
        menuBtnHolder.Position = UDim2.fromOffset(0, 0)
        menuBtnHolder.Visible = true

        lockToggleButton.BackgroundTransparency = 1
        lockCorner.CornerRadius = UDim.new(0, 0)
        lockShadow.Visible = false
        lockRectStroke.Transparency = 1
        lockBtnHolder.Parent = dockFrame
        lockBtnHolder.Position = UDim2.fromOffset(0, UI_BTN_H)
        lockBtnHolder.Visible = true
        syncMobileSnow()
    end

    local PREVIEW_W = 232
    local PREVIEW_H = 342
    local previewInitializedPos = false
    local previewDragging = false

    local previewHolder = create("Frame", {
        Name = "FrostPlayerPreviewRoot",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(math.floor(initViewport.X * 0.5), math.floor(initViewport.Y * 0.5)),
        Size = UDim2.fromOffset(PREVIEW_W, PREVIEW_H),
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 120,
        Parent = screenGui,
    })

    local previewScale = create("UIScale", {
        Name = "PreviewScale",
        Scale = state.Scale,
        Parent = previewHolder,
    })

    addShadow(previewHolder, Color3.fromRGB(0, 0, 0), 16, 0.74, 118)

    local previewFrame = create("Frame", {
        Name = "PreviewCard",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Theme.WindowTop,
        BackgroundTransparency = 0.06,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 120,
        Parent = previewHolder,
    }, {
        create("UICorner", { CornerRadius = UDim.new(0, 10) }),
        create("UIGradient", {
            Rotation = 160,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.0, Theme.WindowTop),
                ColorSequenceKeypoint.new(1.0, Theme.WindowBottom),
            }),
        }),
    })
    addGlassBorder(previewFrame, 0.72)

    local previewSnow = createSmallSnowfall(previewFrame, 121, {
        DustCount = 14,
        MidCount = 8,
        BokehCount = 3,
        CrystalCount = 4,
        CrystalMinSize = 8,
        CrystalMaxSize = 11,
        Seed = 7331,
        TimeOffset = 9.6,
        SpeedScale = 1.65,
    })
    previewSnow:SetWindowVisible(false)

    local previewHeader = create("Frame", {
        Name = "PreviewHeader",
        Size = UDim2.new(1, 0, 0, 28),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 123,
        Parent = previewFrame,
    })

    local previewIcon = makeSnowflake(previewHeader, 12, 0.06, false, 124)
    previewIcon.Position = UDim2.new(0, 15, 0.5, 0)

    create("TextLabel", {
        Name = "PreviewTitle",
        Position = UDim2.fromOffset(26, 0),
        Size = UDim2.new(1, -72, 1, 0),
        BackgroundTransparency = 1,
        Font = Theme.FontMedium,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = Theme.Text,
        TextTransparency = 0.04,
        Text = "Preview",
        ZIndex = 124,
        Parent = previewHeader,
    })

    local previewResetButton = create("TextButton", {
        Name = "ResetOrbitBtn",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(36, 18),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Theme.FontRegular,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextColor3 = Theme.Text,
        TextTransparency = 0.44,
        Text = "Reset",
        ZIndex = 125,
        Parent = previewHeader,
    })

    create("Frame", {
        Name = "PreviewHeaderLine",
        Position = UDim2.new(0, 10, 1, -1),
        Size = UDim2.new(1, -20, 0, 1),
        BackgroundColor3 = Theme.Hairline,
        BackgroundTransparency = 0.88,
        BorderSizePixel = 0,
        ZIndex = 124,
        Parent = previewHeader,
    }, {
        create("UIGradient", {
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0.00, 1.00),
                NumberSequenceKeypoint.new(0.18, 0.00),
                NumberSequenceKeypoint.new(0.82, 0.00),
                NumberSequenceKeypoint.new(1.00, 1.00),
            }),
        }),
    })

    local previewStage = create("Frame", {
        Name = "PreviewStageBox",
        Position = UDim2.fromOffset(8, 34),
        Size = UDim2.new(1, -16, 1, -56),
        BackgroundColor3 = Theme.TrackBg,
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 122,
        Parent = previewFrame,
    }, {
        create("UICorner", { CornerRadius = UDim.new(0, 6) }),
        create("UIGradient", {
            Rotation = 90,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.0, Theme.GroupBottom),
                ColorSequenceKeypoint.new(1.0, Theme.TrackBg),
            }),
        }),
    })
    addGlassBorder(previewStage, 0.80)

    local previewViewport = create("ViewportFrame", {
        Name = "CharacterViewport",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        LightColor = Color3.fromRGB(224, 234, 248),
        Ambient = Color3.fromRGB(168, 178, 194),
        LightDirection = Vector3.new(-0.55, -1, -0.75),
        ZIndex = 123,
        Parent = previewStage,
    })

    local previewWorld = create("WorldModel", {
        Name = "PreviewWorld",
        Parent = previewViewport,
    })

    local previewCamera = create("Camera", {
        Name = "PreviewCamera",
        FieldOfView = 34,
        Parent = previewViewport,
    })
    previewViewport.CurrentCamera = previewCamera

    local previewOrbitHit = create("TextButton", {
        Name = "OrbitHit",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        Active = true,
        ZIndex = 124,
        Parent = previewStage,
    })

    create("Frame", {
        Name = "ESPOverlay",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 125,
        Parent = previewStage,
    })

    local previewFooter = create("Frame", {
        Name = "PreviewFooter",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 10, 1, -3),
        Size = UDim2.new(1, -20, 0, 17),
        BackgroundTransparency = 1,
        ZIndex = 123,
        Parent = previewFrame,
    })

    local previewNameLabel = create("TextLabel", {
        Name = "PreviewPlayerName",
        Size = UDim2.new(0.56, 0, 1, 0),
        BackgroundTransparency = 1,
        Font = Theme.FontMedium,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextColor3 = Theme.Text,
        TextTransparency = 0.16,
        Text = if LocalPlayer then LocalPlayer.DisplayName else "Player",
        ZIndex = 124,
        Parent = previewFooter,
    })

    create("TextLabel", {
        Name = "PreviewHint",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0.44, 0, 1, 0),
        BackgroundTransparency = 1,
        Font = Theme.FontRegular,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextColor3 = Theme.Text,
        TextTransparency = 0.48,
        Text = "Drag to spin",
        ZIndex = 124,
        Parent = previewFooter,
    })

    local previewRig: Model? = nil
    local previewCamDist = 6.2
    local previewYaw = 0
    local previewPitch = 0.08
    local previewYawVel = 0
    local orbiting = false

    local function updatePreviewCamera()
        local cosP = math.cos(previewPitch)
        local camOffset = Vector3.new(
            math.sin(previewYaw) * cosP * previewCamDist,
            math.sin(previewPitch) * previewCamDist + 0.08,
            math.cos(previewYaw) * cosP * previewCamDist
        )
        previewCamera.CFrame = CFrame.lookAt(camOffset, Vector3.new(0, 0, 0))
        local hook = state.PreviewHook
        if hook then
            hook()
        end
    end
    updatePreviewCamera()

    local function sanitizePreviewRig(rig: Model)
        for _, desc in ipairs(rig:GetDescendants()) do
            if desc:IsA("Script")
                or desc:IsA("LocalScript")
                or desc:IsA("ModuleScript")
                or desc:IsA("Sound")
                or desc:IsA("ForceField")
                or desc:IsA("BillboardGui")
                or desc:IsA("SurfaceGui")
                or desc:IsA("ParticleEmitter")
                or desc:IsA("Beam")
                or desc:IsA("Trail")
                or desc:IsA("Highlight")
                or desc:IsA("Animator")
            then
                desc:Destroy()
            elseif desc:IsA("Humanoid") then
                desc.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
                desc.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
            elseif desc:IsA("BasePart") then
                desc.Anchored = true
                desc.CanCollide = false
                pcall(function()
                    desc.AssemblyLinearVelocity = Vector3.zero
                    desc.AssemblyAngularVelocity = Vector3.zero
                end)
            end
        end
    end

    local function rebuildPreviewCharacter()
        if destroyed or not LocalPlayer then
            return
        end
        previewNameLabel.Text = LocalPlayer.DisplayName

        if previewRig then
            previewRig:Destroy()
            previewRig = nil
        end

        local clone: Model? = nil
        local liveChar = LocalPlayer.Character
        if liveChar then
            local prevArch = liveChar.Archivable
            local okClone, result = pcall(function()
                liveChar.Archivable = true
                local c = liveChar:Clone()
                liveChar.Archivable = prevArch
                return c
            end)
            pcall(function()
                liveChar.Archivable = prevArch
            end)
            if okClone and typeof(result) == "Instance" and result:IsA("Model") then
                clone = result
            end
        end

        if not clone then
            local okDesc, model = pcall(Players.CreateHumanoidModelFromUserId, Players, LocalPlayer.UserId)
            if okDesc and typeof(model) == "Instance" and model:IsA("Model") then
                clone = model
            end
        end

        if not clone then
            return
        end

        sanitizePreviewRig(clone)
        clone.Parent = previewWorld

        local root = clone:FindFirstChild("HumanoidRootPart") or clone.PrimaryPart
        if root and root:IsA("BasePart") then
            clone.PrimaryPart = root
            clone:PivotTo(CFrame.Angles(0, math.pi, 0))
        end

        local bbCF, bbSize = clone:GetBoundingBox()
        clone:PivotTo(clone:GetPivot() - bbCF.Position)

        local halfFovTan = math.tan(math.rad(previewCamera.FieldOfView * 0.5))
        local fitSpan = math.max(bbSize.Y, bbSize.X * 1.35, 3.2)
        previewCamDist = math.clamp((fitSpan * 0.5) / math.max(halfFovTan, 0.1) * 1.75, 3.8, 40)
        previewRig = clone
        updatePreviewCamera()
    end

    if LocalPlayer then
        addConnection(LocalPlayer.CharacterAdded:Connect(function()
            task.delay(0.8, function()
                if not destroyed and state.PreviewVisible then
                    rebuildPreviewCharacter()
                end
            end)
        end))
    end

    addConnection(RunService.RenderStepped:Connect(function(dt)
        LPH_ATTRIBUTES(VM(NONE))
        if not previewHolder.Visible then
            return
        end
        if not orbiting and math.abs(previewYawVel) > 0.0005 then
            local cdt = math.min(dt, 0.05)
            previewYaw += previewYawVel * cdt
            previewYawVel *= math.exp(-6.5 * cdt)
            updatePreviewCamera()
        end
    end))

    do
        local orbitInput: InputObject? = nil
        local lastX = 0
        local lastY = 0

        addConnection(previewOrbitHit.InputBegan:Connect(function(input)
            if isPointerBegin(input) then
                orbiting = true
                orbitInput = input
                previewYawVel = 0
                lastX = input.Position.X
                lastY = input.Position.Y
            end
        end))

        addConnection(UserInputService.InputChanged:Connect(function(input)
            if not orbiting or not isPointerMove(input) then
                return
            end
            if input.UserInputType == Enum.UserInputType.Touch and orbitInput ~= nil and input ~= orbitInput then
                return
            end
            local dx = input.Position.X - lastX
            local dy = input.Position.Y - lastY
            lastX = input.Position.X
            lastY = input.Position.Y
            previewYaw -= dx * 0.014
            previewPitch = math.clamp(previewPitch + dy * 0.010, -0.52, 0.52)
            previewYawVel = -dx * 0.36
            updatePreviewCamera()
        end))

        addConnection(UserInputService.InputEnded:Connect(function(input)
            if not orbiting then
                return
            end
            if input == orbitInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                orbiting = false
                orbitInput = nil
            end
        end))
    end

    addConnection(previewResetButton.MouseEnter:Connect(function()
        tween(previewResetButton, TweenMicro, { TextTransparency = 0.04 })
    end))
    addConnection(previewResetButton.MouseLeave:Connect(function()
        tween(previewResetButton, TweenMicro, { TextTransparency = 0.44 })
    end))
    addConnection(previewResetButton.MouseButton1Click:Connect(function()
        previewYaw = 0
        previewPitch = 0.08
        previewYawVel = 0
        updatePreviewCamera()
    end))

    local function clampPreviewPosition(x: number, y: number): (number, number)
        local vp = getViewportSize()
        local inset = GuiService:GetGuiInset()
        local halfW = (PREVIEW_W * state.Scale) * 0.5
        local halfH = (PREVIEW_H * state.Scale) * 0.5
        local pad = 8
        local minX = math.min(vp.X * 0.5, halfW + pad)
        local maxX = math.max(vp.X * 0.5, vp.X - halfW - pad)
        local minY = math.min(vp.Y * 0.5, math.floor(inset.Y) + halfH + pad)
        local maxY = math.max(vp.Y * 0.5, vp.Y - halfH - pad)
        return math.clamp(x, minX, maxX), math.clamp(y, minY, maxY)
    end

    local function positionPreviewBesideWindow()
        local vp = getViewportSize()
        local mainHalfW = (BASE_WIDTH * state.Scale) * 0.5
        local prevHalfW = (PREVIEW_W * state.Scale) * 0.5
        local desiredX = windowRoot.Position.X.Offset + mainHalfW + prevHalfW + 10
        if desiredX + prevHalfW > vp.X - 8 then
            local leftCandidate = windowRoot.Position.X.Offset - mainHalfW - prevHalfW - 10
            if leftCandidate - prevHalfW >= 8 then
                desiredX = leftCandidate
            end
        end
        local cx, cy = clampPreviewPosition(desiredX, windowRoot.Position.Y.Offset)
        previewHolder.Position = UDim2.fromOffset(math.floor(cx), math.floor(cy))
    end

    do
        local dragInput: InputObject? = nil
        local startPtr = Vector2.zero
        local startPos = Vector2.zero

        addConnection(previewHeader.InputBegan:Connect(function(input)
            if state.Locked then
                return
            end
            if isPointerBegin(input) then
                previewDragging = true
                dragInput = input
                startPtr = Vector2.new(input.Position.X, input.Position.Y)
                startPos = Vector2.new(previewHolder.Position.X.Offset, previewHolder.Position.Y.Offset)
            end
        end))

        addConnection(UserInputService.InputChanged:Connect(function(input)
            if not previewDragging or state.Locked or not isPointerMove(input) then
                return
            end
            if input.UserInputType == Enum.UserInputType.Touch and dragInput ~= nil and input ~= dragInput then
                return
            end
            local delta = Vector2.new(input.Position.X, input.Position.Y) - startPtr
            local cx, cy = clampPreviewPosition(startPos.X + delta.X, startPos.Y + delta.Y)
            previewHolder.Position = UDim2.fromOffset(math.floor(cx), math.floor(cy))
        end))

        addConnection(UserInputService.InputEnded:Connect(function(input)
            if not previewDragging then
                return
            end
            if input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                previewDragging = false
                dragInput = nil
            end
        end))
    end

    local function syncPreviewVisibility()
        local shouldShow = state.PreviewVisible and state.Open
        previewSnow:SetWindowVisible(shouldShow)
        if shouldShow then
            if not previewInitializedPos then
                previewInitializedPos = true
                positionPreviewBesideWindow()
            else
                local cx, cy = clampPreviewPosition(previewHolder.Position.X.Offset, previewHolder.Position.Y.Offset)
                previewHolder.Position = UDim2.fromOffset(math.floor(cx), math.floor(cy))
            end
            if not previewRig then
                task.spawn(rebuildPreviewCharacter)
            end
            previewHolder.Visible = true
            previewScale.Scale = math.max(0.1, state.Scale * 0.92)
            tween(previewScale, TweenOpen, { Scale = state.Scale })
        else
            previewDragging = false
            tween(previewScale, TweenClose, { Scale = math.max(0.1, state.Scale * 0.92) })
            task.delay(0.18, function()
                if not (state.PreviewVisible and state.Open) and previewHolder.Parent then
                    previewHolder.Visible = false
                end
            end)
        end
    end

    local function setPlayerPreviewVisible(visible: boolean)
        local b = visible == true
        if state.PreviewVisible == b then
            return
        end
        state.PreviewVisible = b
        if b then
            task.spawn(rebuildPreviewCharacter)
        end
        syncPreviewVisibility()
        local prevFlag = flags["Visuals_ShowPreview"]
        if prevFlag and prevFlag.Get() ~= b then
            prevFlag.Set(b, true)
        end
    end

    local cogHooks = {
        Close = function() end,
        SetSnowfall = function(_b: boolean) end,
        SetScale = function(_s: number) end,
        Destroy = function() end,
    }

    local function setOpen(open: boolean)
        if destroyed or state.Open == open then
            return
        end
        state.Open = open
        snowEngine:SetWindowVisible(open)
        syncPreviewVisibility()

        if open then
            windowRoot.Visible = true
            windowScale.Scale = math.max(0.1, state.Scale * 0.93)
            tween(windowScale, TweenOpen, { Scale = state.Scale })
            tween(mobileSnowflake, TweenSmooth, { Rotation = 0 })
        else
            cogHooks.Close()
            state.DraggingWindow = false
            tween(windowScale, TweenClose, { Scale = math.max(0.1, state.Scale * 0.93) })
            tween(mobileSnowflake, TweenSmooth, { Rotation = 60 })
            task.delay(0.18, function()
                if not state.Open and windowRoot.Parent then
                    windowRoot.Visible = false
                end
            end)
        end
    end

    local function setLocked(locked: boolean)
        state.Locked = locked
        if locked then
            state.DraggingWindow = false
        end
        lockIcon.SetLocked(locked)
        tween(lockButtonLabel, TweenFast, { TextTransparency = if locked then 0.0 else 0.26 })
        lockButtonLabel.Text = if locked then "Locked" else "Lock Ui"
    end

    addConnection(minimizeButton.MouseButton1Click:Connect(function()
        setOpen(false)
    end))

    do
        local dragging = false
        local moved = false
        local activeInput: InputObject? = nil
        local startPtr = Vector2.zero
        local startPos = Vector2.zero

        addConnection(menuToggleButton.InputBegan:Connect(function(input)
            if isPointerBegin(input) then
                dragging = true
                moved = false
                activeInput = input
                startPtr = Vector2.new(input.Position.X, input.Position.Y)
                if buttonsPaired then
                    startPos = Vector2.new(dockHolder.Position.X.Offset, dockHolder.Position.Y.Offset)
                    tween(dockScale, TweenMicro, { Scale = 0.96 })
                    tween(dockStroke, TweenMicro, { Transparency = 0.42 })
                else
                    startPos = Vector2.new(menuBtnHolder.Position.X.Offset, menuBtnHolder.Position.Y.Offset)
                    tween(mobileScale, TweenMicro, { Scale = 0.95 })
                    tween(rectStroke, TweenMicro, { Transparency = 0.40 })
                end
            end
        end))

        addConnection(UserInputService.InputChanged:Connect(function(input)
            if not dragging or not isPointerMove(input) then
                return
            end
            if input.UserInputType == Enum.UserInputType.Touch and activeInput ~= nil and input ~= activeInput then
                return
            end
            local delta = Vector2.new(input.Position.X, input.Position.Y) - startPtr
            if delta.Magnitude > 8 then
                moved = true
            end
            if moved then
                if buttonsPaired then
                    local cx, cy = clampTopLeftButton(startPos.X + delta.X, startPos.Y + delta.Y, UI_BTN_W, DOCK_H)
                    dockHolder.Position = UDim2.fromOffset(cx, cy)
                else
                    local cx, cy = clampTopLeftButton(startPos.X + delta.X, startPos.Y + delta.Y, UI_BTN_W, UI_BTN_H)
                    menuBtnHolder.Position = UDim2.fromOffset(cx, cy)
                end
            end
        end))

        addConnection(UserInputService.InputEnded:Connect(function(input)
            if not dragging then
                return
            end
            if input == activeInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                local wasDrag = moved
                dragging = false
                moved = false
                activeInput = nil
                if buttonsPaired then
                    tween(dockScale, TweenFast, { Scale = 1 })
                    tween(dockStroke, TweenFast, { Transparency = 0.68 })
                else
                    tween(mobileScale, TweenFast, { Scale = 1 })
                    tween(rectStroke, TweenFast, { Transparency = 0.64 })

                    local targetDist = (Vector2.new(menuBtnHolder.Position.X.Offset, menuBtnHolder.Position.Y.Offset + UI_BTN_H)
                        - Vector2.new(lockBtnHolder.Position.X.Offset, lockBtnHolder.Position.Y.Offset)).Magnitude
                    if wasDrag and targetDist <= SNAP_RADIUS then
                        dockButtons()
                    end
                end
                if not wasDrag then
                    playShineEffect(menuToggleButton, 154)
                    setOpen(not state.Open)
                end
            end
        end))
    end

    do
        local dragging = false
        local moved = false
        local activeInput: InputObject? = nil
        local startPtr = Vector2.zero
        local startPos = Vector2.zero

        addConnection(lockToggleButton.InputBegan:Connect(function(input)
            if isPointerBegin(input) then
                dragging = true
                moved = false
                activeInput = input
                startPtr = Vector2.new(input.Position.X, input.Position.Y)
                if buttonsPaired then
                    startPos = Vector2.new(dockHolder.Position.X.Offset, dockHolder.Position.Y.Offset + UI_BTN_H)
                    tween(dockScale, TweenMicro, { Scale = 0.96 })
                else
                    startPos = Vector2.new(lockBtnHolder.Position.X.Offset, lockBtnHolder.Position.Y.Offset)
                    tween(lockScale, TweenMicro, { Scale = 0.95 })
                end
            end
        end))

        addConnection(UserInputService.InputChanged:Connect(function(input)
            if not dragging or not isPointerMove(input) then
                return
            end
            if input.UserInputType == Enum.UserInputType.Touch and activeInput ~= nil and input ~= activeInput then
                return
            end
            local delta = Vector2.new(input.Position.X, input.Position.Y) - startPtr
            if buttonsPaired then
                if delta.Magnitude >= DETACH_THRESHOLD then
                    moved = true
                    tween(dockScale, TweenFast, { Scale = 1 })
                    separateButtons()
                    local cx, cy = clampTopLeftButton(startPos.X + delta.X, startPos.Y + delta.Y, LOCK_BTN_W, LOCK_BTN_H)
                    lockBtnHolder.Position = UDim2.fromOffset(cx, cy)
                end
            else
                if delta.Magnitude > 8 then
                    moved = true
                end
                if moved then
                    local cx, cy = clampTopLeftButton(startPos.X + delta.X, startPos.Y + delta.Y, LOCK_BTN_W, LOCK_BTN_H)
                    lockBtnHolder.Position = UDim2.fromOffset(cx, cy)
                end
            end
        end))

        addConnection(UserInputService.InputEnded:Connect(function(input)
            if not dragging then
                return
            end
            if input == activeInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                local wasDrag = moved
                dragging = false
                moved = false
                activeInput = nil
                tween(dockScale, TweenFast, { Scale = 1 })
                tween(lockScale, TweenFast, { Scale = 1 })
                if not buttonsPaired and wasDrag then

                    local dockTarget = Vector2.new(menuBtnHolder.Position.X.Offset, menuBtnHolder.Position.Y.Offset + UI_BTN_H)
                    local curPos = Vector2.new(lockBtnHolder.Position.X.Offset, lockBtnHolder.Position.Y.Offset)
                    if (curPos - dockTarget).Magnitude <= SNAP_RADIUS then
                        dockButtons()
                    end
                end
                if not wasDrag then
                    setLocked(not state.Locked)
                    notify(titleText, if state.Locked then "Ui position locked." else "Ui position unlocked.", 2.0)
                end
            end
        end))
    end

    type KeybindEntry = {
        Name: string,
        GetBind: () -> EnumItem?,
        GetMode: () -> string,
        GetActive: () -> boolean,
        Row: Frame?,
        KeyLbl: TextLabel?,
        NameLbl: TextLabel?,
        ModeLbl: TextLabel?,
    }

    local keybindEntries: { KeybindEntry } = {}
    local KEYBIND_LIST_WIDTH = 154

    local function computeKeybindListScale(): number
        local vp = getViewportSize()
        if vp.X < 700 or vp.Y < 460 then
            return math.clamp(state.Scale * 0.92, 0.70, 0.92)
        end
        return math.clamp(state.Scale * 0.92, 0.76, 1.02)
    end

    local keybindPanel = create("Frame", {
        Name = "FrostKeybindListRoot",
        AnchorPoint = Vector2.new(0, 0),
        Position = UDim2.fromOffset(12, math.floor(initInset.Y) + 70),
        Size = UDim2.fromOffset(KEYBIND_LIST_WIDTH, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        Visible = false,
        ZIndex = 140,
        Parent = screenGui,
    })

    local keybindScale = create("UIScale", {
        Name = "KeybindListScale",
        Scale = computeKeybindListScale(),
        Parent = keybindPanel,
    })

    addShadow(keybindPanel, Color3.fromRGB(0, 0, 0), 10, 0.74, 138)

    local keybindFrame = create("Frame", {
        Name = "KeybindListCard",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = Theme.WindowTop,
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        ZIndex = 140,
        Parent = keybindPanel,
    }, {
        create("UICorner", { CornerRadius = UDim.new(0, 7) }),
        create("UIGradient", {
            Rotation = 160,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.0, Theme.WindowTop),
                ColorSequenceKeypoint.new(1.0, Theme.WindowBottom),
            }),
        }),
    })
    addGlassBorder(keybindFrame, 0.56)

    create("Frame", {
        Name = "KeybindTopAccent",
        Position = UDim2.fromOffset(0, 0),
        Size = UDim2.new(1, 0, 0, 2),
        BackgroundColor3 = Theme.IceBlue,
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        ZIndex = 142,
        Parent = keybindFrame,
    }, {
        create("UIGradient", {
            Rotation = 0,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.00, Theme.IceDeep),
                ColorSequenceKeypoint.new(0.50, Theme.IcePale),
                ColorSequenceKeypoint.new(1.00, Theme.IceBlue),
            }),
        }),
    })

    local keybindInner = create("Frame", {
        Name = "KeybindListInner",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        ZIndex = 141,
        Parent = keybindFrame,
    }, {
        create("UIListLayout", {
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 0),
        }),
    })

    local keybindHeader = create("Frame", {
        Name = "KeybindHeader",
        Size = UDim2.new(1, 0, 0, 24),
        BackgroundTransparency = 1,
        LayoutOrder = 1,
        ZIndex = 142,
        Parent = keybindInner,
    })

    create("TextLabel", {
        Name = "KeybindTitle",
        Position = UDim2.fromOffset(0, 2),
        Size = UDim2.new(1, 0, 1, -3),
        BackgroundTransparency = 1,
        Font = Theme.FontMedium,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextColor3 = Theme.Text,
        TextTransparency = 0.02,
        Text = "Keybinds",
        ZIndex = 143,
        Parent = keybindHeader,
    })

    create("Frame", {
        Name = "KeybindHeaderLine",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 8, 1, 0),
        Size = UDim2.new(1, -16, 0, 1),
        BackgroundColor3 = Theme.Hairline,
        BackgroundTransparency = 0.86,
        BorderSizePixel = 0,
        ZIndex = 143,
        Parent = keybindHeader,
    }, {
        create("UIGradient", {
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0.00, 1.00),
                NumberSequenceKeypoint.new(0.18, 0.00),
                NumberSequenceKeypoint.new(0.82, 0.00),
                NumberSequenceKeypoint.new(1.00, 1.00),
            }),
        }),
    })

    local keybindBody = create("Frame", {
        Name = "KeybindListBody",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        LayoutOrder = 2,
        ZIndex = 142,
        Parent = keybindInner,
    }, {
        create("UIPadding", {
            PaddingTop = UDim.new(0, 5),
            PaddingBottom = UDim.new(0, 7),
            PaddingLeft = UDim.new(0, 9),
            PaddingRight = UDim.new(0, 9),
        }),
        create("UIListLayout", {
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 3),
        }),
    })

    local keybindEmptyLabel = create("TextLabel", {
        Name = "EmptyBinds",
        Size = UDim2.new(1, 0, 0, 15),
        BackgroundTransparency = 1,
        Font = Theme.FontRegular,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextColor3 = Theme.Text,
        TextTransparency = 0.50,
        Text = "No active binds",
        LayoutOrder = 0,
        ZIndex = 143,
        Parent = keybindBody,
    })

    local function clampKeybindListPosition(x: number, y: number): (number, number)
        local vp = getViewportSize()
        local inset = GuiService:GetGuiInset()
        local sc = keybindScale.Scale
        local scaledW = KEYBIND_LIST_WIDTH * sc
        local scaledH = math.max(keybindPanel.AbsoluteSize.Y, 44 * sc)
        local pad = 6
        return math.clamp(x, pad, math.max(pad, vp.X - scaledW - pad)),
               math.clamp(y, math.floor(inset.Y) + pad, math.max(math.floor(inset.Y) + pad, vp.Y - scaledH - pad))
    end

    local function refreshKeybindList()
        local activeCount = 0
        for idx, entry in ipairs(keybindEntries) do
            local isActive = entry.GetActive()
            if not entry.Row then
                local r = create("Frame", {
                    Name = "BindRow_" .. tostring(idx),
                    Size = UDim2.new(1, 0, 0, 16),
                    BackgroundTransparency = 1,
                    Visible = false,
                    LayoutOrder = idx,
                    ZIndex = 143,
                    Parent = keybindBody,
                })
                local keyLbl = create("TextLabel", {
                    Name = "KeyTag",
                    Position = UDim2.fromOffset(0, 0),
                    AutomaticSize = Enum.AutomaticSize.X,
                    Size = UDim2.new(0, 0, 1, 0),
                    BackgroundTransparency = 1,
                    Font = Theme.FontMono,
                    TextSize = 10,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextColor3 = Theme.Text,
                    TextTransparency = 0.24,
                    Text = "[...]",
                    ZIndex = 144,
                    Parent = r,
                })
                local nameLbl = create("TextLabel", {
                    Name = "BindName",
                    Position = UDim2.fromOffset(34, 0),
                    Size = UDim2.new(1, -78, 1, 0),
                    BackgroundTransparency = 1,
                    Font = Theme.FontRegular,
                    TextSize = 10,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    TextColor3 = Theme.Text,
                    TextTransparency = 0.04,
                    Text = entry.Name,
                    ZIndex = 144,
                    Parent = r,
                })
                local modeLbl = create("TextLabel", {
                    Name = "ModeTag",
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.fromScale(1, 0),
                    Size = UDim2.fromOffset(44, 16),
                    BackgroundTransparency = 1,
                    Font = Theme.FontRegular,
                    TextSize = 10,
                    TextXAlignment = Enum.TextXAlignment.Right,
                    TextColor3 = Theme.Text,
                    TextTransparency = 0.34,
                    Text = "(Toggle)",
                    ZIndex = 144,
                    Parent = r,
                })
                entry.Row = r
                entry.KeyLbl = keyLbl
                entry.NameLbl = nameLbl
                entry.ModeLbl = modeLbl
            end

            local row = entry.Row :: Frame
            if isActive then
                activeCount += 1
                local bind = entry.GetBind()
                local bindText = if bind ~= nil then ("[" .. formatBindName(bind) .. "]") else "[...]"
                local modeText = "(" .. entry.GetMode() .. ")"
                local keyLbl = entry.KeyLbl :: TextLabel
                local nameLbl = entry.NameLbl :: TextLabel
                local modeLbl = entry.ModeLbl :: TextLabel
                keyLbl.Text = bindText
                nameLbl.Text = entry.Name
                modeLbl.Text = modeText
                local tagPad = math.clamp(#bindText * 6 + 4, 26, 48)
                nameLbl.Position = UDim2.fromOffset(tagPad, 0)
                nameLbl.Size = UDim2.new(1, -(tagPad + 44), 1, 0)
                row.Visible = true
            else
                row.Visible = false
            end
        end
        keybindEmptyLabel.Visible = (activeCount == 0)
    end

    do
        local draggingKeybindList = false
        local keybindDragInput: InputObject? = nil
        local startPtr = Vector2.zero
        local startPos = Vector2.zero

        addConnection(keybindFrame.InputBegan:Connect(function(input)
            if state.Locked then
                return
            end
            if isPointerBegin(input) then
                draggingKeybindList = true
                keybindDragInput = input
                startPtr = Vector2.new(input.Position.X, input.Position.Y)
                startPos = Vector2.new(keybindPanel.Position.X.Offset, keybindPanel.Position.Y.Offset)
            end
        end))

        addConnection(UserInputService.InputChanged:Connect(function(input)
            if not draggingKeybindList or state.Locked or not isPointerMove(input) then
                return
            end
            if input.UserInputType == Enum.UserInputType.Touch and keybindDragInput ~= nil and input ~= keybindDragInput then
                return
            end
            local delta = Vector2.new(input.Position.X, input.Position.Y) - startPtr
            local cx, cy = clampKeybindListPosition(startPos.X + delta.X, startPos.Y + delta.Y)
            keybindPanel.Position = UDim2.fromOffset(math.floor(cx), math.floor(cy))
        end))

        addConnection(UserInputService.InputEnded:Connect(function(input)
            if not draggingKeybindList then
                return
            end
            if input == keybindDragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggingKeybindList = false
                keybindDragInput = nil
            end
        end))
    end

    local function matchesMenuBind(input: InputObject): boolean
        if toggleKey == nil then
            return false
        end
        if toggleKey.EnumType == Enum.KeyCode then
            return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == toggleKey
        elseif toggleKey.EnumType == Enum.UserInputType then
            return input.UserInputType == toggleKey
        end
        return false
    end

    addConnection(UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed or destroyed then
            return
        end
        if activeKeybindListeners > 0 or os.clock() < suppressMenuToggleUntil then
            return
        end
        if matchesMenuBind(input) then
            local bindEntry = flags["Settings_MenuBind"]
            local raw = if bindEntry then bindEntry.Get() else nil
            local mode = if type(raw) == "table" and type(raw.mode) == "string" then raw.mode else "Toggle"
            if mode == "Hold" or mode == "Always" then
                setOpen(true)
            else
                setOpen(not state.Open)
            end
        end
    end))

    addConnection(UserInputService.InputEnded:Connect(function(input)
        if destroyed or activeKeybindListeners > 0 or os.clock() < suppressMenuToggleUntil then
            return
        end
        if matchesMenuBind(input) then
            local bindEntry = flags["Settings_MenuBind"]
            local raw = if bindEntry then bindEntry.Get() else nil
            local mode = if type(raw) == "table" and type(raw.mode) == "string" then raw.mode else "Toggle"
            if mode == "Hold" then
                setOpen(false)
            end
        end
    end))

    local cam = workspace.CurrentCamera
    if cam then
        addConnection(cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            local wx, wy = clampWindowPosition(windowRoot.Position.X.Offset, windowRoot.Position.Y.Offset)
            windowRoot.Position = UDim2.fromOffset(wx, wy)
            local px, py = clampPreviewPosition(previewHolder.Position.X.Offset, previewHolder.Position.Y.Offset)
            previewHolder.Position = UDim2.fromOffset(math.floor(px), math.floor(py))
            keybindScale.Scale = computeKeybindListScale()
            local kx, ky = clampKeybindListPosition(keybindPanel.Position.X.Offset, keybindPanel.Position.Y.Offset)
            keybindPanel.Position = UDim2.fromOffset(math.floor(kx), math.floor(ky))
            applyToastPlacement()
            if buttonsPaired then
                local dx, dy = clampTopLeftButton(dockHolder.Position.X.Offset, dockHolder.Position.Y.Offset, UI_BTN_W, DOCK_H)
                dockHolder.Position = UDim2.fromOffset(dx, dy)
            else
                local mx, my = clampTopLeftButton(menuBtnHolder.Position.X.Offset, menuBtnHolder.Position.Y.Offset, UI_BTN_W, UI_BTN_H)
                menuBtnHolder.Position = UDim2.fromOffset(mx, my)
                local lx, ly = clampTopLeftButton(lockBtnHolder.Position.X.Offset, lockBtnHolder.Position.Y.Offset, LOCK_BTN_W, LOCK_BTN_H)
                lockBtnHolder.Position = UDim2.fromOffset(lx, ly)
            end
        end))
    end

    local function setScale(newScale: number)
        local clamped = clampSliderExact(newScale, 0.60, 1.40)
        state.Scale = clamped
        if state.Open then
            tween(windowScale, TweenFast, { Scale = clamped })
        end
        if state.PreviewVisible and state.Open then
            tween(previewScale, TweenFast, { Scale = clamped })
        else
            previewScale.Scale = clamped
        end
        local targetKbScale = computeKeybindListScale()
        if state.KeybindListVisible then
            tween(keybindScale, TweenFast, { Scale = targetKbScale })
        else
            keybindScale.Scale = targetKbScale
        end
        local cx, cy = clampWindowPosition(windowRoot.Position.X.Offset, windowRoot.Position.Y.Offset)
        windowRoot.Position = UDim2.fromOffset(cx, cy)
        if previewInitializedPos then
            local px, py = clampPreviewPosition(previewHolder.Position.X.Offset, previewHolder.Position.Y.Offset)
            previewHolder.Position = UDim2.fromOffset(math.floor(px), math.floor(py))
        end
        local kx, ky = clampKeybindListPosition(keybindPanel.Position.X.Offset, keybindPanel.Position.Y.Offset)
        keybindPanel.Position = UDim2.fromOffset(math.floor(kx), math.floor(ky))
        local scaleFlag = flags["Settings_UISize"]
        if scaleFlag and scaleFlag.Get() ~= clamped then
            scaleFlag.Set(clamped, true)
        end
        cogHooks.SetScale(clamped)
    end

    local function setMenuBind(newBind: EnumItem?)
        toggleKey = newBind
        suppressMenuToggleUntil = os.clock() + 0.14
        local bindFlag = flags["Settings_MenuBind"]
        if bindFlag then
            local cur = bindFlag.Get()
            local curName = if type(cur) == "table" then cur.name else ""
            local curMode = if type(cur) == "table" and (cur.mode == "Toggle" or cur.mode == "Hold" or cur.mode == "Always")
                then cur.mode
                else "Toggle"
            local targetName = if newBind ~= nil then newBind.Name else ""
            if curName ~= targetName then
                bindFlag.Set({
                    __type = "Keybind",
                    enumType = if newBind == nil then "" elseif newBind.EnumType == Enum.UserInputType then "UserInputType" else "KeyCode",
                    name = targetName,
                    mode = curMode,
                }, true)
            end
        end
    end

    local function setKeybindListVisible(visible: boolean)
        local b = visible == true
        state.KeybindListVisible = b
        refreshKeybindList()
        local targetScale = computeKeybindListScale()
        if b then
            local kx, ky = clampKeybindListPosition(keybindPanel.Position.X.Offset, keybindPanel.Position.Y.Offset)
            keybindPanel.Position = UDim2.fromOffset(math.floor(kx), math.floor(ky))
            keybindPanel.Visible = true
            keybindScale.Scale = math.max(0.1, targetScale * 0.92)
            tween(keybindScale, TweenOpen, { Scale = targetScale })
        else
            tween(keybindScale, TweenClose, { Scale = math.max(0.1, targetScale * 0.92) })
            task.delay(0.18, function()
                if not state.KeybindListVisible and keybindPanel.Parent then
                    keybindPanel.Visible = false
                end
            end)
        end
        local kbFlag = flags["Settings_KeybindList"]
        if kbFlag and kbFlag.Get() ~= b then
            kbFlag.Set(b, true)
        end
    end

    local function setNotificationPosition(_posName: string)
        state.NotificationPosition = "Bottom Center"
        applyToastPlacement()
    end

    local function setNotificationsDisabled(disabled: boolean)
        local b = disabled == true
        state.DisableNotifications = b
        if b then
            for _, child in ipairs(notifyBox:GetChildren()) do
                if child:IsA("GuiObject") then
                    child:Destroy()
                end
            end
        end
        local notifFlag = flags["Settings_DisableNotifications"]
        if notifFlag and notifFlag.Get() ~= b then
            notifFlag.Set(b, true)
        end
    end

    local function setMobileButtonVisible(visible: boolean)
        local b = visible == true
        state.MobileButtonVisible = b
        syncMobileSnow()
        if b then
            if buttonsPaired then
                dockHolder.Visible = true
                dockScale.Scale = 0.86
                tween(dockScale, TweenOpen, { Scale = 1 })
            else
                menuBtnHolder.Visible = true
                lockBtnHolder.Visible = true
                mobileScale.Scale = 0.86
                lockScale.Scale = 0.86
                tween(mobileScale, TweenOpen, { Scale = 1 })
                tween(lockScale, TweenOpen, { Scale = 1 })
            end
        else
            if buttonsPaired then
                tween(dockScale, TweenFast, { Scale = 0.86 })
            else
                tween(mobileScale, TweenFast, { Scale = 0.86 })
                tween(lockScale, TweenFast, { Scale = 0.86 })
            end
            task.delay(0.18, function()
                if not state.MobileButtonVisible then
                    if dockHolder.Parent then dockHolder.Visible = false end
                    if not buttonsPaired then
                        if menuBtnHolder.Parent then menuBtnHolder.Visible = false end
                        if lockBtnHolder.Parent then lockBtnHolder.Visible = false end
                    end
                end
            end)
        end
        local mobFlag = flags["Settings_MobileButton"]
        if mobFlag and mobFlag.Get() ~= b then
            mobFlag.Set(b, true)
        end
    end

    local function setSnowfallEnabled(enabled: boolean)
        local b = enabled == true
        state.Snowfall = b
        snowEngine:SetEnabled(b)
        dockSnow:SetEnabled(b)
        mobileSoloSnow:SetEnabled(b)
        lockSoloSnow:SetEnabled(b)
        previewSnow:SetEnabled(b)
        cogHooks.SetSnowfall(b)
        local snowFlag = flags["Settings_Snowfall"]
        if snowFlag and snowFlag.Get() ~= b then
            snowFlag.Set(b, true)
        end
    end

    local activeConfigName = ""
    local autoLoadName = ""
    local autoSaveEnabled = false
    local autoSaveToken = 0
    local configSyncCallback: (() -> ())? = nil

    local function triggerConfigSync()
        if configSyncCallback then
            task.spawn(configSyncCallback)
        end
    end

    local function saveConfigMeta()
        local metaPayload = {
            autoLoad = autoLoadName,
            autoSave = autoSaveEnabled,
            lastActive = activeConfigName,
        }
        local okEnc, encoded = pcall(HttpService.JSONEncode, HttpService, metaPayload)
        if okEnc and type(encoded) == "string" then
            storage:WriteMeta(encoded)
        end
    end

    local function loadConfigMeta()
        local okRead, raw = storage:ReadMeta()
        if not okRead or type(raw) ~= "string" then
            return
        end
        local okDec, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
        if not okDec or type(decoded) ~= "table" then
            return
        end
        if type(decoded.autoLoad) == "string" then
            autoLoadName = sanitizeConfigName(decoded.autoLoad)
        end
        if type(decoded.autoSave) == "boolean" then
            autoSaveEnabled = decoded.autoSave
        end
        if type(decoded.lastActive) == "string" then
            activeConfigName = sanitizeConfigName(decoded.lastActive)
        end
    end

    local function captureConfigPayload(): string
        local payload: { [string]: any } = {
            _meta = {
                library = "frost.cc",
                version = FrostCC.Version,
                savedAt = os.time(),
            },
            flags = {},
        }
        for flagName, entry in pairs(flags) do
            local serialized = serializeValue(entry.Get())
            if serialized ~= nil then
                payload.flags[flagName] = serialized
            end
        end
        return HttpService:JSONEncode(payload)
    end

    local function applyConfigPayload(rawJson: string): (boolean, string)
        local okDecode, decoded = pcall(HttpService.JSONDecode, HttpService, rawJson)
        if not okDecode or type(decoded) ~= "table" then
            return false, "Invalid config data."
        end
        local flagTable = if type(decoded.flags) == "table" then decoded.flags else decoded
        local applied = 0
        loadingConfig = true

        if flagTable["Settings_DisableNotifications"] ~= nil and flags["Settings_DisableNotifications"] then
            pcall(flags["Settings_DisableNotifications"].Set, flagTable["Settings_DisableNotifications"], false)
            applied += 1
        end
        for flagName, rawVal in pairs(flagTable) do
            if flagName ~= "Settings_DisableNotifications" and flagName ~= "RB_ragebot" then
                local entry = flags[flagName]
                if entry and rawVal ~= nil then
                    pcall(entry.Set, rawVal, false)
                    applied += 1
                end
            end
        end
        loadingConfig = false
        refreshKeybindList()
        return true, string.format("Loaded %d settings.", applied)
    end

    local function resolveAutoSaveTarget(): string
        if #activeConfigName > 0 then
            return activeConfigName
        end
        if #autoLoadName > 0 then
            return autoLoadName
        end
        return "Default"
    end

    local function flushAutoSaveNow()
        if destroyed or not autoSaveEnabled or loadingConfig then
            return
        end
        local target = resolveAutoSaveTarget()
        local ok = storage:Write(target, captureConfigPayload())
        if ok then
            if activeConfigName ~= target then
                activeConfigName = target
                saveConfigMeta()
            end
            triggerConfigSync()
        end
    end

    onSettingChanged = function(_flagName: string?)
        if destroyed or loadingConfig or not autoSaveEnabled then
            return
        end
        autoSaveToken += 1
        local myToken = autoSaveToken
        task.delay(0.75, function()
            if destroyed or myToken ~= autoSaveToken or not autoSaveEnabled or loadingConfig then
                return
            end
            flushAutoSaveNow()
        end)
    end

    local configAPI = {
        Storage = storage,
        Create = function(rawName: string): (boolean, string)
            local name = sanitizeConfigName(rawName)
            if #name == 0 then
                return false, "Enter a config name first."
            end
            if storage:Exists(name) then
                return false, "'" .. name .. "' already exists. Use save."
            end
            local ok, err = storage:Write(name, captureConfigPayload())
            if not ok then
                return false, "Write failed: " .. tostring(err)
            end
            activeConfigName = name
            saveConfigMeta()
            triggerConfigSync()
            return true, "Created '" .. name .. "'."
        end,
        Save = function(rawName: string): (boolean, string)
            local name = sanitizeConfigName(rawName)
            if #name == 0 then
                name = activeConfigName
            end
            if #name == 0 then
                return false, "Select or enter a config name."
            end
            local existed = storage:Exists(name)
            local ok, err = storage:Write(name, captureConfigPayload())
            if not ok then
                return false, "Save failed: " .. tostring(err)
            end
            activeConfigName = name
            saveConfigMeta()
            triggerConfigSync()
            return true, (if existed then "Saved '" else "Created '") .. name .. "'."
        end,
        Load = function(rawName: string, _silent: boolean?): (boolean, string)
            local name = sanitizeConfigName(rawName)
            if #name == 0 then
                return false, "Select or enter a config name."
            end
            local okRead, content = storage:Read(name)
            if not okRead then
                return false, content
            end
            local okApply, msg = applyConfigPayload(content)
            if not okApply then
                return false, msg
            end
            activeConfigName = name
            saveConfigMeta()
            triggerConfigSync()
            return true, "'" .. name .. "' — " .. msg
        end,
        Overwrite = function(rawName: string): (boolean, string)
            local name = sanitizeConfigName(rawName)
            if #name == 0 then
                name = activeConfigName
            end
            if #name == 0 then
                return false, "Select or enter a config name."
            end
            local ok, err = storage:Write(name, captureConfigPayload())
            if not ok then
                return false, "Overwrite failed: " .. tostring(err)
            end
            activeConfigName = name
            saveConfigMeta()
            triggerConfigSync()
            return true, "Saved '" .. name .. "'."
        end,
        Delete = function(rawName: string): (boolean, string)
            local name = sanitizeConfigName(rawName)
            if #name == 0 then
                return false, "Select or enter a config name."
            end
            local ok, err = storage:Delete(name)
            if not ok then
                return false, tostring(err)
            end
            if autoLoadName == name then
                autoLoadName = ""
            end
            if activeConfigName == name then
                activeConfigName = ""
            end
            saveConfigMeta()
            triggerConfigSync()
            return true, "Deleted '" .. name .. "'."
        end,
        Reset = function(): (boolean, string)
            local resetCount = 0
            loadingConfig = true
            for _, entry in pairs(flags) do
                if entry.Default ~= nil then
                    pcall(entry.Set, entry.Default, false)
                    resetCount += 1
                end
            end
            loadingConfig = false
            refreshKeybindList()
            if autoSaveEnabled and #activeConfigName > 0 then
                flushAutoSaveNow()
            end
            triggerConfigSync()
            return true, string.format("Reset %d settings to defaults.", resetCount)
        end,
        Refresh = function(): { string }
            return storage:List()
        end,
        GetActive = function(): string
            return activeConfigName
        end,
        SetActive = function(rawName: string)
            local name = sanitizeConfigName(rawName)
            if activeConfigName ~= name then
                activeConfigName = name
                saveConfigMeta()
                triggerConfigSync()
            end
        end,
        GetAutoLoad = function(): string
            return autoLoadName
        end,
        SetAutoLoad = function(rawName: string): (boolean, string)
            local name = sanitizeConfigName(rawName)
            if #name == 0 then
                name = activeConfigName
            end
            if #name == 0 then
                return false, "Select or enter a config first."
            end
            if not storage:Exists(name) then
                local okWrite, err = storage:Write(name, captureConfigPayload())
                if not okWrite then
                    return false, "Failed to create config: " .. tostring(err)
                end
            end
            autoLoadName = name
            activeConfigName = name
            saveConfigMeta()
            triggerConfigSync()
            return true, "Auto load set to '" .. name .. "'."
        end,
        ClearAutoLoad = function(): (boolean, string)
            if #autoLoadName == 0 then
                return true, "Auto load is already cleared."
            end
            autoLoadName = ""
            saveConfigMeta()
            triggerConfigSync()
            return true, "Cleared auto load config."
        end,
        IsAutoSaveEnabled = function(): boolean
            return autoSaveEnabled
        end,
        SetAutoSaveEnabled = function(enabled: boolean)
            local b = enabled == true
            if autoSaveEnabled == b then
                return
            end
            autoSaveEnabled = b
            saveConfigMeta()
            if b then
                flushAutoSaveNow()
            else
                triggerConfigSync()
            end
        end,
        SetSyncCallback = function(fn: (() -> ())?)
            configSyncCallback = fn
        end,
        RunAutoLoad = function(): (boolean, string?)
            loadConfigMeta()
            if #autoLoadName > 0 then
                if storage:Exists(autoLoadName) then
                    local okRead, content = storage:Read(autoLoadName)
                    if okRead then
                        local okApply, msg = applyConfigPayload(content)
                        if okApply then
                            activeConfigName = autoLoadName
                            saveConfigMeta()
                            triggerConfigSync()
                            return true, "Auto-loaded '" .. autoLoadName .. "' — " .. msg
                        end
                    end
                else
                    autoLoadName = ""
                    saveConfigMeta()
                end
            end
            triggerConfigSync()
            return false, nil
        end,
    }

    type TabRecord = {
        Name: string,
        Button: TextButton,
        ActiveBg: Frame,
        Stroke: UIStroke,
        Label: TextLabel,
        Page: Frame,
    }

    local tabs: { TabRecord } = {}
    local tabOrder = 0

    local function selectTab(targetName: string, instant: boolean?)
        if state.ActiveTabName == targetName then
            return
        end
        cogHooks.Close()
        state.ActiveTabName = targetName
        for _, tab in ipairs(tabs) do
            local active = (tab.Name == targetName)
            if active then
                tab.Page.Visible = true
                if not instant then
                    tab.Page.Position = UDim2.fromOffset(0, 5)
                    tween(tab.Page, TweenSmooth, { Position = UDim2.fromOffset(0, 0) })
                end
                tween(tab.ActiveBg, TweenFast, { BackgroundTransparency = 0.24 })
                tween(tab.Stroke, TweenFast, { Transparency = 0.62 })
                tween(tab.Label, TweenFast, { TextTransparency = 0.0 })
            else
                tab.Page.Visible = false
                tween(tab.ActiveBg, TweenFast, { BackgroundTransparency = 1 })
                tween(tab.Stroke, TweenFast, { Transparency = 1 })
                tween(tab.Label, TweenFast, { TextTransparency = 0.46 })
            end
        end
    end

    local windowAPI = {} :: WindowAPI
    windowAPI.ScreenGui = screenGui
    windowAPI.Flags = flags
    windowAPI.Notify = function(_, t, m, d) notify(t, m, d) end
    windowAPI.SetOpen = function(_, o) setOpen(o) end
    windowAPI.IsOpen = function(_) return state.Open end
    windowAPI.GetScale = function(_) return state.Scale end
    windowAPI.SetScale = function(_, s) setScale(s) end
    windowAPI.GetNotificationPosition = function(_) return state.NotificationPosition end
    windowAPI.SetNotificationPosition = function(_, p) setNotificationPosition(p) end
    windowAPI.IsNotificationsDisabled = function(_) return state.DisableNotifications end
    windowAPI.SetNotificationsDisabled = function(_, d) setNotificationsDisabled(d) end
    windowAPI.SetMobileButtonVisible = function(_, v) setMobileButtonVisible(v) end
    windowAPI.SetSnowfallEnabled = function(_, e) setSnowfallEnabled(e) end
    windowAPI.SetPlayerPreviewVisible = function(_, v) setPlayerPreviewVisible(v) end
    windowAPI.IsPlayerPreviewVisible = function(_) return state.PreviewVisible end
    windowAPI.SetKeybindListVisible = function(_, v) setKeybindListVisible(v) end
    windowAPI.IsKeybindListVisible = function(_) return state.KeybindListVisible end
    windowAPI.GetMenuBind = function(_) return toggleKey end
    windowAPI.SetMenuBind = function(_, b) setMenuBind(b) end
    windowAPI.GetPreview = function(_)
        return {
            Overlay = previewStage:FindFirstChild("ESPOverlay"),
            World = previewWorld,
            Camera = previewCamera,
            Width = PREVIEW_W - 16,
            Height = PREVIEW_H - 56,
            GetRig = function() return previewRig end,
            IsVisible = function() return previewHolder.Visible and state.PreviewVisible and state.Open end,
            SetHook = function(fn) state.PreviewHook = fn end,
        }
    end
    windowAPI.SetLocked = function(_, l) setLocked(l) end
    windowAPI.Config = configAPI

    local destroyHooks: { () -> () } = {}

    function windowAPI:OnDestroy(fn: () -> ())
        table.insert(destroyHooks, fn)
    end

    function windowAPI:Destroy()
        if destroyed then
            return
        end
        destroyed = true
        for _, fn in ipairs(destroyHooks) do
            pcall(fn)
        end
        table.clear(destroyHooks)
        snowEngine:Destroy()
        dockSnow:Destroy()
        mobileSoloSnow:Destroy()
        lockSoloSnow:Destroy()
        previewSnow:Destroy()
        cogHooks.Destroy()
        for _, c in ipairs(connections) do
            c:Disconnect()
        end
        table.clear(connections)
        if screenGui.Parent then
            screenGui:Destroy()
        end
    end

    type ColorPickerConfig = {
        Name: string?,
        Flag: string?,
        Default: Color3?,
        Callback: ((Color3) -> ())?,
    }

    local openColorPopover: (GuiObject, string, Color3, (Color3) -> ()) -> ()
    do
    local activeColorApply: ((Color3) -> ())? = nil
    local activeColorSource: GuiObject? = nil
    local pickerHue, pickerSat, pickerVal = 0.58, 0.35, 1.0

    local colorBackdrop = create("TextButton", {
        Name = "ColorPickerDismiss",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "",
        Visible = false,
        ZIndex = 188,
        Parent = screenGui,
    })

    local colorPopup = create("Frame", {
        Name = "FrostColorPopover",
        Size = UDim2.fromOffset(186, 158),
        Position = UDim2.fromOffset(0, 0),
        BackgroundColor3 = Theme.ChromeBg,
        BackgroundTransparency = 0.06,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 190,
        Parent = screenGui,
    }, {
        create("UICorner", { CornerRadius = UDim.new(0, 7) }),
        create("UIGradient", {
            Rotation = 155,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.0, Theme.ControlTop),
                ColorSequenceKeypoint.new(1.0, Theme.WindowBottom),
            }),
        }),
    })
    addGlassBorder(colorPopup, 0.70)
    addShadow(colorPopup, Color3.fromRGB(0, 0, 0), 12, 0.72, 189)

    local colorTitle = create("TextLabel", {
        Position = UDim2.fromOffset(10, 6),
        Size = UDim2.new(1, -76, 0, 14),
        BackgroundTransparency = 1,
        Font = Theme.FontMedium,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextColor3 = Theme.Text,
        TextTransparency = 0.08,
        Text = "Color",
        ZIndex = 191,
        Parent = colorPopup,
    })

    local colorHexLabel = create("TextLabel", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -10, 0, 6),
        Size = UDim2.fromOffset(58, 14),
        BackgroundTransparency = 1,
        Font = Theme.FontMono,
        TextSize = 10,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextColor3 = Theme.Text,
        TextTransparency = 0.28,
        Text = "#ffffff",
        ZIndex = 191,
        Parent = colorPopup,
    })

    local colorSquare = create("TextButton", {
        Name = "SVPlane",
        Position = UDim2.fromOffset(10, 26),
        Size = UDim2.fromOffset(142, 120),
        BackgroundColor3 = Color3.fromHSV(pickerHue, 1, 1),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ClipsDescendants = true,
        ZIndex = 191,
        Parent = colorPopup,
    }, {
        create("UICorner", { CornerRadius = UDim.new(0, 4) }),
        create("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.fromRGB(255, 255, 255),
            BorderSizePixel = 0,
            ZIndex = 192,
        }, {
            create("UIGradient", {
                Rotation = 0,
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0.0, 0.0),
                    NumberSequenceKeypoint.new(1.0, 1.0),
                }),
            }),
        }),
        create("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.fromRGB(0, 0, 0),
            BorderSizePixel = 0,
            ZIndex = 193,
        }, {
            create("UIGradient", {
                Rotation = 90,
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0.0, 1.0),
                    NumberSequenceKeypoint.new(1.0, 0.0),
                }),
            }),
        }),
    })
    create("UIStroke", { Color = Theme.Hairline, Thickness = 1, Transparency = 0.80, Parent = colorSquare })

    local colorCursor = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(pickerSat, 1 - pickerVal),
        Size = UDim2.fromOffset(8, 8),
        BackgroundColor3 = Theme.FrostWhite,
        BackgroundTransparency = 0.1,
        BorderSizePixel = 0,
        ZIndex = 195,
        Parent = colorSquare,
    }, {
        create("UICorner", { CornerRadius = UDim.new(1, 0) }),
        create("UIStroke", { Color = Color3.fromRGB(0, 0, 0), Thickness = 1.2, Transparency = 0.15 }),
    })

    local hueBar = create("TextButton", {
        Name = "HueBar",
        Position = UDim2.fromOffset(160, 26),
        Size = UDim2.fromOffset(16, 120),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        ClipsDescendants = true,
        ZIndex = 191,
        Parent = colorPopup,
    }, {
        create("UICorner", { CornerRadius = UDim.new(0, 4) }),
        create("UIGradient", {
            Rotation = 90,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 0, 0)),
                ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
                ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)),
                ColorSequenceKeypoint.new(0.50, Color3.fromRGB(0, 255, 255)),
                ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 0, 255)),
                ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
                ColorSequenceKeypoint.new(1.00, Color3.fromRGB(255, 0, 0)),
            }),
        }),
    })
    create("UIStroke", { Color = Theme.Hairline, Thickness = 1, Transparency = 0.80, Parent = hueBar })

    local hueCursor = create("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, pickerHue),
        Size = UDim2.new(1, 2, 0, 3),
        BackgroundColor3 = Theme.FrostWhite,
        BorderSizePixel = 0,
        ZIndex = 195,
        Parent = hueBar,
    }, {
        create("UICorner", { CornerRadius = UDim.new(1, 0) }),
        create("UIStroke", { Color = Color3.fromRGB(0, 0, 0), Thickness = 1, Transparency = 0.2 }),
    })

    local function syncColorPopoverVisuals()
        local col = Color3.fromHSV(pickerHue, pickerSat, pickerVal)
        colorSquare.BackgroundColor3 = Color3.fromHSV(pickerHue, 1, 1)
        colorCursor.Position = UDim2.fromScale(math.clamp(pickerSat, 0, 1), math.clamp(1 - pickerVal, 0, 1))
        hueCursor.Position = UDim2.fromScale(0.5, math.clamp(pickerHue, 0, 1))
        colorHexLabel.Text = string.format("#%02x%02x%02x", math.floor(col.R * 255 + 0.5), math.floor(col.G * 255 + 0.5), math.floor(col.B * 255 + 0.5))
        if activeColorApply then
            activeColorApply(col)
        end
    end

    local function closeColorPopover()
        colorPopup.Visible = false
        colorBackdrop.Visible = false
        activeColorApply = nil
        activeColorSource = nil
    end

    openColorPopover = function(source: GuiObject, title: string, initialColor: Color3, onApply: (Color3) -> ())
        if colorPopup.Visible and activeColorSource == source then
            closeColorPopover()
            return
        end
        activeColorSource = source
        activeColorApply = nil
        colorTitle.Text = title
        pickerHue, pickerSat, pickerVal = initialColor:ToHSV()
        syncColorPopoverVisuals()
        activeColorApply = onApply

        local vp = getViewportSize()
        local absPos = source.AbsolutePosition
        local absSz = source.AbsoluteSize
        local popW, popH = 186, 158
        local px = absPos.X + absSz.X + 8
        if px + popW > vp.X - 8 then
            px = absPos.X - popW - 8
        end
        px = math.clamp(px, 8, math.max(8, vp.X - popW - 8))
        local py = math.clamp(absPos.Y - 12, 12, math.max(12, vp.Y - popH - 12))
        colorPopup.Position = UDim2.fromOffset(math.floor(px), math.floor(py))
        colorBackdrop.Visible = true
        colorPopup.Visible = true
    end

    addConnection(colorBackdrop.MouseButton1Click:Connect(closeColorPopover))

    do
        local draggingSV = false
        local draggingHue = false
        local dragInput: InputObject? = nil

        local function updateSV(x: number, y: number)
            local p = colorSquare.AbsolutePosition
            local s = colorSquare.AbsoluteSize
            if s.X <= 1 or s.Y <= 1 then return end
            pickerSat = math.clamp((x - p.X) / s.X, 0, 1)
            pickerVal = math.clamp(1 - ((y - p.Y) / s.Y), 0, 1)
            syncColorPopoverVisuals()
        end

        local function updateHue(y: number)
            local p = hueBar.AbsolutePosition
            local s = hueBar.AbsoluteSize
            if s.Y <= 1 then return end
            pickerHue = math.clamp((y - p.Y) / s.Y, 0, 0.999)
            syncColorPopoverVisuals()
        end

        addConnection(colorSquare.InputBegan:Connect(function(input)
            if isPointerBegin(input) then
                draggingSV = true
                dragInput = input
                updateSV(input.Position.X, input.Position.Y)
            end
        end))

        addConnection(hueBar.InputBegan:Connect(function(input)
            if isPointerBegin(input) then
                draggingHue = true
                dragInput = input
                updateHue(input.Position.Y)
            end
        end))

        addConnection(UserInputService.InputChanged:Connect(function(input)
            if not (draggingSV or draggingHue) or not isPointerMove(input) then
                return
            end
            if input.UserInputType == Enum.UserInputType.Touch and dragInput ~= nil and input ~= dragInput then
                return
            end
            if draggingSV then
                updateSV(input.Position.X, input.Position.Y)
            elseif draggingHue then
                updateHue(input.Position.Y)
            end
        end))

        addConnection(UserInputService.InputEnded:Connect(function(input)
            if not (draggingSV or draggingHue) then
                return
            end
            if input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                draggingSV = false
                draggingHue = false
                dragInput = nil
            end
        end))
    end
    end

    local function buildColorSwatch(parent: Instance, position: UDim2, anchorPoint: Vector2, zIndex: number, cpCfg: ColorPickerConfig)
        LPH_ATTRIBUTES(VM(NONE))
        local defaultColor: Color3 = cpCfg.Default or Theme.FrostWhite
        local currentColor: Color3 = defaultColor

        local swatch = create("TextButton", {
            Name = "ColorSwatch",
            AnchorPoint = anchorPoint,
            Position = position,
            Size = UDim2.fromOffset(20, 12),
            BackgroundColor3 = currentColor,
            BackgroundTransparency = 0.04,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            ZIndex = zIndex,
            Parent = parent,
        }, {
            create("UICorner", { CornerRadius = UDim.new(0, 3) }),
        })

        local swStroke = create("UIStroke", {
            Color = Theme.Hairline,
            Thickness = 1,
            Transparency = 0.62,
            Parent = swatch,
        })

        local function setColor(col: Color3, silent: boolean?)
            currentColor = col
            swatch.BackgroundColor3 = col
            if not silent then
                if cpCfg.Callback then
                    task.spawn(cpCfg.Callback, col)
                end
                if cpCfg.Flag then
                    onSettingChanged(cpCfg.Flag)
                end
            end
        end

        addConnection(swatch.MouseEnter:Connect(function()
            tween(swStroke, TweenMicro, { Transparency = 0.24 })
        end))
        addConnection(swatch.MouseLeave:Connect(function()
            tween(swStroke, TweenMicro, { Transparency = 0.62 })
        end))
        addConnection(swatch.MouseButton1Click:Connect(function()
            openColorPopover(swatch, cpCfg.Name or "Color", currentColor, function(newCol)
                setColor(newCol, false)
            end)
        end))

        if cpCfg.Flag then
            flags[cpCfg.Flag] = {
                Kind = "Color",
                Default = defaultColor,
                Get = function() return currentColor end,
                Set = function(v, silent)
                    local col = deserializeColor(v)
                    if col then
                        setColor(col, silent)
                    end
                end,
            }
        end

        return {
            Get = function() return currentColor end,
            Set = function(_, col: Color3, silent: boolean?) setColor(col, silent) end,
        }
    end

    local closeModePopover: () -> ()
    local openModePopover: (GuiObject, string, (string) -> ()) -> ()
    do
    local activeModeApply: ((string) -> ())? = nil
    local activeModeSource: GuiObject? = nil

    local modeBackdrop = create("TextButton", {
        Name = "KeybindModeDismiss",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "",
        Visible = false,
        ZIndex = 191,
        Parent = screenGui,
    })

    local modePopup = create("Frame", {
        Name = "FrostKeybindModePopover",
        Size = UDim2.fromOffset(88, 76),
        Position = UDim2.fromOffset(0, 0),
        BackgroundColor3 = Theme.WindowTop,
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 193,
        Parent = screenGui,
    }, {
        create("UICorner", { CornerRadius = UDim.new(0, 6) }),
        create("UIGradient", {
            Rotation = 160,
            Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.0, Theme.WindowTop),
                ColorSequenceKeypoint.new(1.0, Theme.WindowBottom),
            }),
        }),
        create("UIPadding", {
            PaddingTop = UDim.new(0, 4),
            PaddingBottom = UDim.new(0, 4),
            PaddingLeft = UDim.new(0, 4),
            PaddingRight = UDim.new(0, 4),
        }),
        create("UIListLayout", {
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 2),
        }),
    })
    addGlassBorder(modePopup, 0.62)
    addShadow(modePopup, Color3.fromRGB(0, 0, 0), 10, 0.72, 192)

    type ModeOptionWidgets = {
        Name: string,
        Button: TextButton,
        Dot: Frame,
        Label: TextLabel,
    }
    local modeOptionWidgets: { ModeOptionWidgets } = {}

    closeModePopover = function()
        modePopup.Visible = false
        modeBackdrop.Visible = false
        activeModeApply = nil
        activeModeSource = nil
    end

    for idx, modeName in ipairs({ "Hold", "Toggle", "Always" }) do
        local optionButton = create("TextButton", {
            Name = "ModeOpt_" .. modeName,
            Size = UDim2.new(1, 0, 0, 21),
            BackgroundColor3 = Theme.IceDeep,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            LayoutOrder = idx,
            ZIndex = 194,
            Parent = modePopup,
        }, {
            create("UICorner", { CornerRadius = UDim.new(0, 4) }),
        })

        local dot = create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 5, 0.5, 0),
            Size = UDim2.fromOffset(2, 10),
            BackgroundColor3 = Theme.FrostWhite,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 195,
            Parent = optionButton,
        }, {
            create("UICorner", { CornerRadius = UDim.new(1, 0) }),
        })

        local optionLabel = create("TextLabel", {
            Position = UDim2.fromOffset(12, 0),
            Size = UDim2.new(1, -14, 1, 0),
            BackgroundTransparency = 1,
            Font = Theme.FontRegular,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextColor3 = Theme.Text,
            TextTransparency = 0.34,
            Text = modeName,
            ZIndex = 195,
            Parent = optionButton,
        })

        addConnection(optionButton.MouseEnter:Connect(function()
            tween(optionButton, TweenMicro, { BackgroundTransparency = 0.55 })
            tween(optionLabel, TweenMicro, { TextTransparency = 0.0 })
        end))
        addConnection(optionButton.MouseLeave:Connect(function()
            local isSel = (dot.BackgroundTransparency < 0.5)
            tween(optionButton, TweenMicro, { BackgroundTransparency = if isSel then 0.42 else 1 })
            tween(optionLabel, TweenMicro, { TextTransparency = if isSel then 0.0 else 0.34 })
        end))
        addConnection(optionButton.MouseButton1Click:Connect(function()
            local apply = activeModeApply
            closeModePopover()
            if apply then
                apply(modeName)
            end
        end))

        table.insert(modeOptionWidgets, {
            Name = modeName,
            Button = optionButton,
            Dot = dot,
            Label = optionLabel,
        })
    end

    openModePopover = function(source: GuiObject, currentMode: string, onSelect: (string) -> ())
        if modePopup.Visible and activeModeSource == source then
            closeModePopover()
            return
        end
        activeModeSource = source
        activeModeApply = onSelect

        for _, w in ipairs(modeOptionWidgets) do
            local isSel = (w.Name == currentMode)
            w.Button.BackgroundTransparency = if isSel then 0.42 else 1
            w.Dot.BackgroundTransparency = if isSel then 0.06 else 1
            w.Label.TextTransparency = if isSel then 0.0 else 0.34
        end

        local vp = getViewportSize()
        local absPos = source.AbsolutePosition
        local absSz = source.AbsoluteSize
        local popW, popH = 88, 76
        local px = absPos.X + absSz.X + 6
        if px + popW > vp.X - 8 then
            px = absPos.X - popW - 6
        end
        px = math.clamp(px, 8, math.max(8, vp.X - popW - 8))
        local py = math.clamp(absPos.Y - 4, 12, math.max(12, vp.Y - popH - 12))
        modePopup.Position = UDim2.fromOffset(math.floor(px), math.floor(py))
        modeBackdrop.Visible = true
        modePopup.Visible = true
    end

    addConnection(modeBackdrop.MouseButton1Click:Connect(closeModePopover))
    end

    type KeybindConfig = {
        Name: string?,
        Flag: string?,
        Default: EnumItem?,
        Mode: string?,
        NoList: boolean?,
        NoMode: boolean?,
        GetLinkedActive: (() -> boolean)?,
        Callback: ((boolean) -> ())?,
        ChangedCallback: ((EnumItem?) -> ())?,
        ModeChangedCallback: ((string) -> ())?,
    }

    local function buildKeycapChip(
        parent: Instance,
        position: UDim2,
        anchorPoint: Vector2,
        zIndex: number,
        cfg: KeybindConfig
    )
        LPH_ATTRIBUTES(VM(NONE))
        local currentBind: EnumItem? = cfg.Default
        local currentMode: string = if cfg.NoMode then "Toggle" else (cfg.Mode or "Toggle")
        local activeState = (currentMode == "Always")
        local listening = false
        local listenTimestamp = 0

        local function isEntryActive(): boolean
            if cfg.GetLinkedActive then
                return cfg.GetLinkedActive() == true
            end
            return if currentMode == "Always" then true else activeState
        end

        local cluster = create("Frame", {
            Name = "KeybindCluster",
            AnchorPoint = anchorPoint,
            Position = position,
            AutomaticSize = Enum.AutomaticSize.X,
            Size = UDim2.fromOffset(0, 19),
            BackgroundTransparency = 1,
            ZIndex = zIndex,
            Parent = parent,
        }, {
            create("UIListLayout", {
                FillDirection = Enum.FillDirection.Horizontal,
                HorizontalAlignment = Enum.HorizontalAlignment.Right,
                VerticalAlignment = Enum.VerticalAlignment.Center,
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 4),
            }),
        })

        local modeButton: TextButton? = nil
        local modeButtonStroke: UIStroke? = nil
        local modeButtonLabel: TextLabel? = nil

        if not cfg.NoMode then
            local btn = create("TextButton", {
                Name = "KeybindModeChip",
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.fromOffset(0, 19),
                BackgroundColor3 = Theme.FieldBg,
                BackgroundTransparency = 0.28,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Text = "",
                LayoutOrder = 1,
                ZIndex = zIndex,
                Parent = cluster,
            }, {
                create("UICorner", { CornerRadius = UDim.new(0, 4) }),
                create("UIPadding", {
                    PaddingLeft = UDim.new(0, 6),
                    PaddingRight = UDim.new(0, 6),
                }),
            })
            modeButton = btn
            modeButtonStroke = addGlassBorder(btn, 0.80)
            modeButtonLabel = create("TextLabel", {
                AutomaticSize = Enum.AutomaticSize.X,
                Size = UDim2.new(0, 0, 1, -1),
                BackgroundTransparency = 1,
                Font = Theme.FontRegular,
                TextSize = 9,
                TextColor3 = Theme.Text,
                TextTransparency = 0.28,
                Text = currentMode,
                ZIndex = zIndex + 2,
                Parent = btn,
            })
        end

        local chip = create("TextButton", {
            Name = "KeybindChip",
            AutomaticSize = Enum.AutomaticSize.X,
            Size = UDim2.fromOffset(0, 19),
            BackgroundColor3 = Theme.FieldBg,
            BackgroundTransparency = 0.22,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            LayoutOrder = 2,
            ZIndex = zIndex,
            Parent = cluster,
        }, {
            create("UICorner", { CornerRadius = UDim.new(0, 4) }),
            create("UIPadding", {
                PaddingLeft = UDim.new(0, 7),
                PaddingRight = UDim.new(0, 7),
            }),
            create("Frame", {
                Position = UDim2.fromOffset(-5, 0),
                Size = UDim2.new(1, 10, 0, 1),
                BackgroundColor3 = Theme.FrostWhite,
                BackgroundTransparency = 0.72,
                BorderSizePixel = 0,
                ZIndex = zIndex + 1,
            }),
            create("Frame", {
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.new(0, -5, 1, 0),
                Size = UDim2.new(1, 10, 0, 2),
                BackgroundColor3 = Color3.fromRGB(4, 6, 9),
                BackgroundTransparency = 0.45,
                BorderSizePixel = 0,
                ZIndex = zIndex + 1,
            }),
        })

        local chipStroke = addGlassBorder(chip, 0.78)

        local keyLabel = create("TextLabel", {
            AutomaticSize = Enum.AutomaticSize.X,
            Size = UDim2.new(0, 0, 1, -1),
            BackgroundTransparency = 1,
            Font = Theme.FontMono,
            TextSize = 10,
            TextColor3 = Theme.Text,
            TextTransparency = 0.16,
            Text = formatBindName(currentBind),
            ZIndex = zIndex + 2,
            Parent = chip,
        })

        local function setListening(on: boolean)
            if listening == on then
                return
            end
            listening = on
            if on then
                activeKeybindListeners += 1
                listenTimestamp = os.clock()
            else
                activeKeybindListeners = math.max(0, activeKeybindListeners - 1)
                suppressMenuToggleUntil = os.clock() + 0.12
            end
        end

        local function refreshChipVisuals()
            local isOn = isEntryActive()
            if listening then
                keyLabel.Text = "..."
                tween(chip, TweenMicro, { BackgroundColor3 = Theme.IceDeep, BackgroundTransparency = 0.14 })
                tween(chipStroke, TweenMicro, { Transparency = 0.35 })
                tween(keyLabel, TweenMicro, { TextTransparency = 0.0 })
            else
                keyLabel.Text = formatBindName(currentBind)
                tween(chip, TweenFast, {
                    BackgroundColor3 = if isOn then Theme.IceDeep else Theme.FieldBg,
                    BackgroundTransparency = 0.22,
                })
                tween(chipStroke, TweenFast, { Transparency = if isOn then 0.54 else 0.78 })
                tween(keyLabel, TweenFast, { TextTransparency = if currentBind ~= nil then 0.12 else 0.48 })
            end
            if modeButton and modeButtonLabel and modeButtonStroke then
                modeButtonLabel.Text = currentMode
                local modeBg = if currentMode == "Always"
                    then Theme.IceMid
                    elseif currentMode == "Hold" then Theme.IceDeep
                    else Theme.FieldBg
                local modeBgAlpha = if currentMode == "Toggle" then 0.28 else 0.22
                local modeStrokeAlpha = if currentMode == "Always"
                    then 0.52
                    elseif currentMode == "Hold" then 0.62
                    else 0.80
                tween(modeButton, TweenFast, { BackgroundColor3 = modeBg, BackgroundTransparency = modeBgAlpha })
                tween(modeButtonStroke, TweenFast, { Transparency = modeStrokeAlpha })
                tween(modeButtonLabel, TweenFast, { TextTransparency = if currentMode == "Toggle" then 0.24 else 0.06 })
            end
            if not cfg.NoList then
                refreshKeybindList()
            end
        end

        local function setMode(newMode: string, silent: boolean?)
            if cfg.NoMode then
                return
            end
            if newMode ~= "Toggle" and newMode ~= "Hold" and newMode ~= "Always" then
                return
            end
            currentMode = newMode
            if newMode == "Always" then
                activeState = true
                if not silent and cfg.Callback then
                    task.spawn(cfg.Callback, true)
                end
            elseif newMode == "Hold" then
                activeState = false
                if not silent and cfg.Callback then
                    task.spawn(cfg.Callback, false)
                end
            end
            if not silent and cfg.ModeChangedCallback then
                task.spawn(cfg.ModeChangedCallback, currentMode)
            end
            refreshChipVisuals()
            if not silent then
                if cfg.Flag then
                    onSettingChanged(cfg.Flag)
                end
                notify(cfg.Name or "Keybind", "Mode set to " .. string.lower(currentMode) .. ".", 1.8)
            end
        end

        local function setBind(newBind: EnumItem?, newMode: string?, silent: boolean?)
            currentBind = newBind
            local modeChanged = false
            if not cfg.NoMode and (newMode == "Toggle" or newMode == "Hold" or newMode == "Always") then
                modeChanged = (currentMode ~= newMode)
                currentMode = newMode
            end
            if currentMode == "Always" then
                activeState = true
                if not silent and cfg.Callback then
                    task.spawn(cfg.Callback, true)
                end
            elseif currentMode == "Hold" and modeChanged then
                activeState = false
                if not silent and cfg.Callback then
                    task.spawn(cfg.Callback, false)
                end
            end
            if modeChanged and cfg.ModeChangedCallback then
                task.spawn(cfg.ModeChangedCallback, currentMode)
            end
            refreshChipVisuals()
            if not silent then
                if cfg.ChangedCallback then
                    task.spawn(cfg.ChangedCallback, currentBind)
                end
                if cfg.Flag then
                    onSettingChanged(cfg.Flag)
                end
            end
        end

        if not cfg.NoList then
            table.insert(keybindEntries, {
                Name = cfg.Name or "Keybind",
                GetBind = function() return currentBind end,
                GetMode = function() return currentMode end,
                GetActive = isEntryActive,
                Row = nil,
                KeyLbl = nil,
                NameLbl = nil,
                ModeLbl = nil,
            })
        end

        if modeButton and modeButtonStroke and modeButtonLabel then
            addConnection(modeButton.MouseEnter:Connect(function()
                tween(modeButtonStroke, TweenMicro, { Transparency = 0.48 })
                tween(modeButtonLabel, TweenMicro, { TextTransparency = 0.0 })
            end))
            addConnection(modeButton.MouseLeave:Connect(function()
                refreshChipVisuals()
            end))
            addConnection(modeButton.MouseButton1Click:Connect(function()
                if listening then
                    setListening(false)
                    refreshChipVisuals()
                end
                openModePopover(modeButton, currentMode, function(chosenMode)
                    setMode(chosenMode, false)
                end)
            end))
        end

        addConnection(chip.MouseEnter:Connect(function()
            if not listening then
                tween(chipStroke, TweenMicro, { Transparency = 0.55 })
                tween(keyLabel, TweenMicro, { TextTransparency = 0.0 })
            end
        end))
        addConnection(chip.MouseLeave:Connect(function()
            if not listening then
                refreshChipVisuals()
            end
        end))

        local holdToken = 0
        local longPressOpened = false

        addConnection(chip.InputBegan:Connect(function(input)
            if listening or cfg.NoMode then
                return
            end
            if isPointerBegin(input) then
                holdToken += 1
                local myToken = holdToken
                longPressOpened = false
                task.delay(0.35, function()
                    if holdToken == myToken and not listening and not destroyed then
                        longPressOpened = true
                        openModePopover(chip, currentMode, function(chosenMode)
                            setMode(chosenMode, false)
                        end)
                    end
                end)
            end
        end))

        addConnection(chip.InputEnded:Connect(function(input)
            if isPointerBegin(input) then
                holdToken += 1
            end
        end))

        addConnection(chip.MouseButton1Click:Connect(function()
            if longPressOpened then
                longPressOpened = false
                return
            end
            if listening then
                return
            end
            closeModePopover()
            setListening(true)
            refreshChipVisuals()
        end))

        addConnection(chip.MouseButton2Click:Connect(function()
            if listening or cfg.NoMode then
                return
            end
            openModePopover(chip, currentMode, function(chosenMode)
                setMode(chosenMode, false)
            end)
        end))

        local function matchesBind(input: InputObject): boolean
            if currentBind == nil then
                return false
            end
            if currentBind.EnumType == Enum.KeyCode then
                return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == currentBind
            elseif currentBind.EnumType == Enum.UserInputType then
                return input.UserInputType == currentBind
            end
            return false
        end

        addConnection(UserInputService.InputBegan:Connect(function(input, gameProcessed)
            if destroyed then
                return
            end
            if listening then
                if os.clock() - listenTimestamp < 0.06 then
                    return
                end
                if input.UserInputType == Enum.UserInputType.Keyboard then
                    setListening(false)
                    if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
                        setBind(nil, nil, false)
                    elseif input.KeyCode ~= Enum.KeyCode.Unknown then
                        setBind(input.KeyCode, nil, false)
                    else
                        refreshChipVisuals()
                    end
                    return
                elseif input.UserInputType == Enum.UserInputType.MouseButton1
                    or input.UserInputType == Enum.UserInputType.MouseButton2
                    or input.UserInputType == Enum.UserInputType.MouseButton3
                then
                    setListening(false)
                    setBind(input.UserInputType, nil, false)
                    return
                end
                return
            end

            if gameProcessed then
                return
            end
            if matchesBind(input) then
                if currentMode == "Toggle" then
                    local nextState = not isEntryActive()
                    activeState = nextState
                    if cfg.Callback then
                        task.spawn(cfg.Callback, nextState)
                    end
                    refreshChipVisuals()
                elseif currentMode == "Hold" then
                    activeState = true
                    if cfg.Callback then
                        task.spawn(cfg.Callback, true)
                    end
                    refreshChipVisuals()
                end
            end
        end))

        addConnection(UserInputService.InputEnded:Connect(function(input)
            if destroyed or listening then
                return
            end
            if currentMode == "Hold" and matchesBind(input) then
                activeState = false
                if cfg.Callback then
                    task.spawn(cfg.Callback, false)
                end
                refreshChipVisuals()
            end
        end))

        refreshChipVisuals()

        if cfg.Flag then
            local defaultBindObj = {
                __type = "Keybind",
                enumType = if cfg.Default == nil then "" elseif cfg.Default.EnumType == Enum.UserInputType then "UserInputType" else "KeyCode",
                name = if cfg.Default ~= nil then cfg.Default.Name else "",
                mode = if cfg.NoMode then "Toggle" else (cfg.Mode or "Toggle"),
            }
            flags[cfg.Flag] = {
                Kind = "Keybind",
                Default = defaultBindObj,
                Get = function()
                    return {
                        __type = "Keybind",
                        enumType = if currentBind == nil then "" elseif currentBind.EnumType == Enum.UserInputType then "UserInputType" else "KeyCode",
                        name = if currentBind ~= nil then currentBind.Name else "",
                        mode = currentMode,
                    }
                end,
                Set = function(raw, silent)
                    local b, m = deserializeBind(raw)
                    setBind(b, m, silent)
                end,
            }
        end

        return {
            Chip = chip,
            ModeChip = modeButton,
            Get = function() return currentBind end,
            GetMode = function() return currentMode end,
            SetMode = function(_, mode: string, silent: boolean?) setMode(mode, silent) end,
            GetState = isEntryActive,
            SyncState = function(v: boolean)
                activeState = (v == true)
                refreshChipVisuals()
            end,
            Set = function(_, newBind: EnumItem?, newMode: string?, silent: boolean?)
                setBind(newBind, newMode, silent)
            end,
        }
    end

    local attachControls: any = nil
    local attachCogTrigger: (Instance, UDim2, Vector2, number, string) -> any
    do
        local COG_W = 236
        local COG_HDR_H = 28
        local COG_MAX_H = 296
        local activePage: ScrollingFrame? = nil
        local activeSource: GuiObject? = nil
        local activeSetLit: ((boolean) -> ())? = nil
        local activeTitle = ""

        local cogBackdrop = create("TextButton", {
            Name = "FrostCogDismiss",
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "",
            Visible = false,
            ZIndex = 160,
            Parent = screenGui,
        })

        local cogHolder = create("Frame", {
            Name = "FrostCogPopoverRoot",
            AnchorPoint = Vector2.new(0, 0),
            Position = UDim2.fromOffset(0, 0),
            Size = UDim2.fromOffset(COG_W, 120),
            BackgroundTransparency = 1,
            Visible = false,
            ZIndex = 161,
            Parent = screenGui,
        })

        local cogScale = create("UIScale", { Scale = state.Scale, Parent = cogHolder })
        addShadow(cogHolder, Color3.fromRGB(0, 0, 0), 14, 0.72, 161)

        local cogPopup = create("Frame", {
            Name = "FrostCogCard",
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Theme.WindowTop,
            BackgroundTransparency = 0.04,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            Active = true,
            ZIndex = 162,
            Parent = cogHolder,
        }, {
            create("UICorner", { CornerRadius = UDim.new(0, 8) }),
            create("UIGradient", {
                Rotation = 165,
                Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0.0, Theme.WindowTop),
                    ColorSequenceKeypoint.new(1.0, Theme.WindowBottom),
                }),
            }),
        })
        addGlassBorder(cogPopup, 0.58)

        local cogSnow = createSmallSnowfall(cogPopup, 163, {
            DustCount = 18,
            MidCount = 10,
            BokehCount = 4,
            CrystalCount = 5,
            CrystalMinSize = 7,
            CrystalMaxSize = 11,
            Seed = 4096,
            TimeOffset = 1.9,
            SpeedScale = 3.2,
        })
        cogSnow:SetEnabled(state.Snowfall)
        cogSnow:SetWindowVisible(false)

        local cogHeader = create("Frame", {
            Name = "CogHeader",
            Size = UDim2.new(1, 0, 0, COG_HDR_H),
            BackgroundTransparency = 1,
            ZIndex = 165,
            Parent = cogPopup,
        }, {
            create("Frame", {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 11, 0.5, 0),
                Size = UDim2.fromOffset(2, 10),
                BackgroundColor3 = Theme.IcePale,
                BackgroundTransparency = 0.16,
                BorderSizePixel = 0,
                ZIndex = 166,
            }, {
                create("UICorner", { CornerRadius = UDim.new(1, 0) }),
            }),
            create("Frame", {
                AnchorPoint = Vector2.new(0.5, 1),
                Position = UDim2.new(0.5, 0, 1, 0),
                Size = UDim2.new(1, -20, 0, 1),
                BackgroundColor3 = Theme.Hairline,
                BackgroundTransparency = 0.88,
                BorderSizePixel = 0,
                ZIndex = 166,
            }, {
                create("UIGradient", {
                    Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0.0, 0.85),
                        NumberSequenceKeypoint.new(0.15, 0.0),
                        NumberSequenceKeypoint.new(0.85, 0.0),
                        NumberSequenceKeypoint.new(1.0, 0.85),
                    }),
                }),
            }),
        })

        local cogTitleLabel = create("TextLabel", {
            Name = "CogTitle",
            Position = UDim2.fromOffset(19, 0),
            Size = UDim2.new(1, -44, 1, 0),
            BackgroundTransparency = 1,
            Font = Theme.FontMedium,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextColor3 = Theme.Text,
            TextTransparency = 0.08,
            Text = "Settings",
            ZIndex = 166,
            Parent = cogHeader,
        })

        local cogCloseBtn = create("TextButton", {
            Name = "CogCloseBtn",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -6, 0.5, 0),
            Size = UDim2.fromOffset(20, 20),
            BackgroundTransparency = 1,
            AutoButtonColor = false,
            Font = Theme.FontMedium,
            TextSize = 13,
            TextColor3 = Theme.Text,
            TextTransparency = 0.42,
            Text = "×",
            ZIndex = 166,
            Parent = cogHeader,
        })

        local cogContentHost = create("Frame", {
            Name = "CogPages",
            Position = UDim2.fromOffset(0, COG_HDR_H),
            Size = UDim2.new(1, 0, 1, -COG_HDR_H),
            BackgroundTransparency = 1,
            ClipsDescendants = true,
            ZIndex = 165,
            Parent = cogPopup,
        })

        local function positionAndSizeCog(instant: boolean?)
            if not activePage or not activeSource or not cogHolder.Visible then
                return
            end
            local layout = activePage:FindFirstChildOfClass("UIListLayout")
            local scale = math.max(state.Scale, 0.4)
            local rawContentY = if layout then (layout.AbsoluteContentSize.Y / scale) else 60
            local innerH = math.max(rawContentY + 20, 34)
            local targetH = math.clamp(math.ceil(COG_HDR_H + innerH), 66, COG_MAX_H)
            activePage.CanvasSize = UDim2.fromOffset(0, math.ceil(rawContentY + 20))
            cogHolder.Size = UDim2.fromOffset(COG_W, targetH)

            local vp = getViewportSize()
            local scaledW = COG_W * scale
            local scaledH = targetH * scale
            local absPos = activeSource.AbsolutePosition
            local absSz = activeSource.AbsoluteSize

            local px = absPos.X + absSz.X + 8
            if px + scaledW > vp.X - 10 then
                px = absPos.X - scaledW - 8
            end
            if px < 10 then
                px = math.clamp(absPos.X + absSz.X - scaledW, 10, math.max(10, vp.X - scaledW - 10))
            end
            local py = absPos.Y - 6
            if py + scaledH > vp.Y - 12 then
                py = vp.Y - scaledH - 12
            end
            py = math.clamp(py, 12, math.max(12, vp.Y - scaledH - 12))
            cogHolder.Position = UDim2.fromOffset(math.floor(px), math.floor(py))
            if instant then
                cogScale.Scale = scale
            end
        end

        local function closeCogPopover()
            if not cogHolder.Visible and activePage == nil then
                return
            end
            if activeSetLit then
                activeSetLit(false)
            end
            if activePage then
                activePage.Visible = false
            end
            activePage = nil
            activeSource = nil
            activeSetLit = nil
            cogBackdrop.Visible = false
            cogHolder.Visible = false
            cogSnow:SetWindowVisible(false)
        end

        cogHooks.Close = closeCogPopover
        cogHooks.SetSnowfall = function(b: boolean)
            cogSnow:SetEnabled(b)
        end
        cogHooks.SetScale = function(s: number)
            if cogHolder.Visible then
                tween(cogScale, TweenFast, { Scale = s })
                positionAndSizeCog(false)
            else
                cogScale.Scale = s
            end
        end
        cogHooks.Destroy = function()
            closeCogPopover()
            cogSnow:Destroy()
        end

        addConnection(cogBackdrop.MouseButton1Click:Connect(closeCogPopover))
        addConnection(cogCloseBtn.MouseEnter:Connect(function()
            tween(cogCloseBtn, TweenMicro, { TextTransparency = 0.0 })
        end))
        addConnection(cogCloseBtn.MouseLeave:Connect(function()
            tween(cogCloseBtn, TweenMicro, { TextTransparency = 0.42 })
        end))
        addConnection(cogCloseBtn.MouseButton1Click:Connect(closeCogPopover))

        local function makeCogButton(parent: Instance, position: UDim2, anchorPoint: Vector2, zIndex: number)
            local btn = create("TextButton", {
                Name = "CogButton",
                AnchorPoint = anchorPoint,
                Position = position,
                Size = UDim2.fromOffset(18, 18),
                BackgroundColor3 = Theme.IceDeep,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Text = "",
                ZIndex = zIndex,
                Parent = parent,
            }, {
                create("UICorner", { CornerRadius = UDim.new(0, 4) }),
            })

            local btnStroke = create("UIStroke", {
                Color = Theme.IcePale,
                Thickness = 1,
                Transparency = 1,
                Parent = btn,
            })

            local gearRoot = create("Frame", {
                Name = "Gear",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(12, 12),
                BackgroundTransparency = 1,
                ZIndex = zIndex + 1,
                Parent = btn,
            })

            local gearParts: { Frame } = {}
            for _, rot in ipairs({ 0, 45, 90, 135 }) do
                local tooth = create("Frame", {
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.fromScale(0.5, 0.5),
                    Size = UDim2.fromOffset(2, 11),
                    Rotation = rot,
                    BackgroundColor3 = Theme.IcePale,
                    BackgroundTransparency = 0.44,
                    BorderSizePixel = 0,
                    ZIndex = zIndex + 1,
                    Parent = gearRoot,
                }, {
                    create("UICorner", { CornerRadius = UDim.new(0, 1) }),
                })
                table.insert(gearParts, tooth)
            end

            local outerRing = create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(8, 8),
                BackgroundColor3 = Theme.IcePale,
                BackgroundTransparency = 0.44,
                BorderSizePixel = 0,
                ZIndex = zIndex + 2,
                Parent = gearRoot,
            }, {
                create("UICorner", { CornerRadius = UDim.new(1, 0) }),
            })
            table.insert(gearParts, outerRing)

            create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(4, 4),
                BackgroundColor3 = Theme.GroupTop,
                BackgroundTransparency = 0,
                BorderSizePixel = 0,
                ZIndex = zIndex + 3,
                Parent = gearRoot,
            }, {
                create("UICorner", { CornerRadius = UDim.new(1, 0) }),
            })

            local isLit = false
            local function setVisual(lit: boolean, hovered: boolean)
                isLit = lit
                local targetColor = if lit or hovered then Theme.FrostWhite else Theme.IcePale
                local targetAlpha = if lit then 0.04 elseif hovered then 0.16 else 0.44
                local targetRot = if lit then 60 elseif hovered then 24 else 0
                for _, part in ipairs(gearParts) do
                    tween(part, TweenFast, { BackgroundColor3 = targetColor, BackgroundTransparency = targetAlpha })
                end
                tween(gearRoot, TweenFast, { Rotation = targetRot })
                tween(btn, TweenFast, { BackgroundTransparency = if lit then 0.46 elseif hovered then 0.78 else 1 })
                tween(btnStroke, TweenFast, { Transparency = if lit then 0.56 elseif hovered then 0.80 else 1 })
            end

            addConnection(btn.MouseEnter:Connect(function()
                if not isLit then
                    setVisual(false, true)
                end
            end))
            addConnection(btn.MouseLeave:Connect(function()
                if not isLit then
                    setVisual(false, false)
                end
            end))

            return btn, function(lit: boolean)
                setVisual(lit, false)
            end
        end

        attachCogTrigger = function(parent: Instance, position: UDim2, anchorPoint: Vector2, zIndex: number, title: string)
            local cogBtn, setLit = makeCogButton(parent, position, anchorPoint, zIndex)

            local page = create("ScrollingFrame", {
                Name = "CogPage_" .. title,
                Size = UDim2.fromScale(1, 1),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                CanvasSize = UDim2.fromOffset(0, 0),
                ScrollBarThickness = 2,
                ScrollBarImageColor3 = Theme.IcePale,
                ScrollBarImageTransparency = 0.62,
                TopImage = "rbxasset://textures/ui/Scroll/scroll-middle.png",
                BottomImage = "rbxasset://textures/ui/Scroll/scroll-middle.png",
                ClipsDescendants = true,
                Visible = false,
                ZIndex = 165,
                Parent = cogContentHost,
            }, {
                create("UIPadding", {
                    PaddingTop = UDim.new(0, 9),
                    PaddingBottom = UDim.new(0, 11),
                    PaddingLeft = UDim.new(0, 11),
                    PaddingRight = UDim.new(0, 11),
                }),
            })

            local pageLayout = create("UIListLayout", {
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 9),
                Parent = page,
            })

            local function onLayoutDirty()
                if activePage == page and cogHolder.Visible then
                    positionAndSizeCog(false)
                end
            end

            addConnection(pageLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(onLayoutDirty))

            addConnection(cogBtn.MouseButton1Click:Connect(function()
                if activePage == page and cogHolder.Visible then
                    closeCogPopover()
                    return
                end
                closeModePopover()
                closeCogPopover()
                activePage = page
                activeSource = cogBtn
                activeSetLit = setLit
                activeTitle = title
                cogTitleLabel.Text = title
                page.CanvasPosition = Vector2.zero
                page.Visible = true
                setLit(true)
                cogBackdrop.Visible = true
                cogHolder.Visible = true
                cogSnow:SetWindowVisible(true)
                positionAndSizeCog(true)
                cogScale.Scale = math.max(0.1, state.Scale * 0.94)
                tween(cogScale, TweenOpen, { Scale = state.Scale })
                task.defer(function()
                    if activePage == page and cogHolder.Visible then
                        positionAndSizeCog(false)
                    end
                end)
            end))

            return attachControls(page, page, 166, onLayoutDirty)
        end
    end

    attachControls = function(box: Instance, column: ScrollingFrame, zBase: number, onContentChanged: (() -> ())?)
        local itemOrder = 0
        local function nextOrder(): number
            itemOrder += 1
            return itemOrder
        end

        local function notifyLayout()
            if onContentChanged then
                task.defer(onContentChanged)
            end
        end

        local groupAPI = {}

        function groupAPI:AddToggle(cfg: {
            Name: string,
            Flag: string?,
            Default: boolean?,
            Callback: ((boolean) -> ())?,
        })
            local defaultVal = cfg.Default == true
            local value = defaultVal
            local hasKeybind = false
            local hasSettings = false
            local colorCount = 0

            local row = create("TextButton", {
                Name = "Toggle_" .. cfg.Name,
                Size = UDim2.new(1, 0, 0, 26),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Text = "",
                LayoutOrder = nextOrder(),
                ZIndex = zBase,
                Parent = box,
            })

            local activeGlow = create("Frame", {
                Name = "ToggleLineGlow",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0, 3, 0.5, 0),
                Size = if value then UDim2.fromOffset(6, 18) else UDim2.fromOffset(2, 4),
                BackgroundColor3 = Theme.IceBlue,
                BackgroundTransparency = if value then 0.68 else 1,
                BorderSizePixel = 0,
                ZIndex = zBase,
                Parent = row,
            }, {
                create("UICorner", { CornerRadius = UDim.new(1, 0) }),
                create("UIGradient", {
                    Rotation = 90,
                    Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0.00, 1.00),
                        NumberSequenceKeypoint.new(0.24, 0.28),
                        NumberSequenceKeypoint.new(0.50, 0.00),
                        NumberSequenceKeypoint.new(0.76, 0.28),
                        NumberSequenceKeypoint.new(1.00, 1.00),
                    }),
                }),
            })

            local activeBar = create("Frame", {
                Name = "ToggleActiveLine",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.new(0, 3, 0.5, 0),
                Size = if value then UDim2.fromOffset(2, 12) else UDim2.fromOffset(2, 4),
                BackgroundColor3 = Theme.FrostWhite,
                BackgroundTransparency = if value then 0.04 else 1,
                BorderSizePixel = 0,
                ZIndex = zBase + 1,
                Parent = row,
            }, {
                create("UICorner", { CornerRadius = UDim.new(1, 0) }),
                create("UIGradient", {
                    Rotation = 90,
                    Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0.0, Theme.FrostWhite),
                        ColorSequenceKeypoint.new(0.5, Theme.IcePale),
                        ColorSequenceKeypoint.new(1.0, Theme.IceBlue),
                    }),
                }),
            })

            local housing = create("Frame", {
                Name = "IceCellHousing",
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, 0, 0.5, 0),
                Size = UDim2.fromOffset(32, 16),
                BackgroundColor3 = Theme.TrackBg,
                BackgroundTransparency = 0.08,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                ZIndex = zBase + 1,
                Parent = row,
            }, {
                create("UICorner", { CornerRadius = UDim.new(0, 4) }),
            })

            local housingStroke = addGlassBorder(housing, if value then 0.52 else 0.85)

            local iceFill = create("Frame", {
                Name = "IceFill",
                Size = UDim2.fromScale(1, 1),
                BackgroundColor3 = Theme.IceMid,
                BackgroundTransparency = if value then 0.16 else 1,
                BorderSizePixel = 0,
                ZIndex = zBase + 1,
                Parent = housing,
            }, {
                create("UIGradient", {
                    Rotation = 90,
                    Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0.0, Theme.IceBlue),
                        ColorSequenceKeypoint.new(1.0, Theme.IceDeep),
                    }),
                }),
            })

            local crystalThumb = create("Frame", {
                Name = "CrystalThumb",
                AnchorPoint = Vector2.new(0, 0.5),
                Position = if value then UDim2.new(1, -13, 0.5, 0) else UDim2.new(0, 3, 0.5, 0),
                Size = UDim2.fromOffset(10, 10),
                BackgroundColor3 = Theme.FrostWhite,
                BackgroundTransparency = if value then 0.04 else 0.50,
                BorderSizePixel = 0,
                ZIndex = zBase + 3,
                Parent = housing,
            }, {
                create("UICorner", { CornerRadius = UDim.new(0, 2) }),
            })

            local keybindHolder: GuiObject? = nil
            local swatchRefs: { GuiObject } = {}

            local function getRightOffsetBase(): number
                return if hasSettings then 22 else 0
            end

            local function getLabelLayout(active: boolean): (UDim2, UDim2)
                local leftPad = if active then 10 else 0
                local rightReserve = 42 + getRightOffsetBase() + (if hasKeybind then 106 else 0) + (colorCount * 24)
                return UDim2.fromOffset(leftPad, 0), UDim2.new(1, -(rightReserve + leftPad), 1, 0)
            end

            local initLabelPos, initLabelSize = getLabelLayout(value)

            local label = create("TextLabel", {
                Position = initLabelPos,
                Size = initLabelSize,
                BackgroundTransparency = 1,
                Font = Theme.FontRegular,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextColor3 = Theme.Text,
                TextTransparency = if value then 0.0 else 0.30,
                Text = cfg.Name,
                ZIndex = zBase + 1,
                Parent = row,
            })

            local function reflowRowRight()
                local base = getRightOffsetBase()
                housing.Position = UDim2.new(1, -base, 0.5, 0)
                if keybindHolder then
                    keybindHolder.Position = UDim2.new(1, -(base + 38), 0.5, 0)
                end
                for idx, sw in ipairs(swatchRefs) do
                    local xOff = base + 38 + (if hasKeybind then 106 else 0) + ((idx - 1) * 24)
                    sw.Position = UDim2.new(1, -xOff, 0.5, 0)
                end
                local pos, sz = getLabelLayout(value)
                label.Position = pos
                label.Size = sz
            end

            local linkedKeybind: any = nil

            local function setValue(newVal: boolean, silent: boolean?)
                local b = newVal == true
                value = b
                local targetPos, targetSize = getLabelLayout(b)
                tween(label, TweenFast, {
                    TextTransparency = if b then 0.0 else 0.30,
                    Position = targetPos,
                    Size = targetSize,
                })
                tween(activeBar, TweenFast, {
                    BackgroundTransparency = if b then 0.04 else 1,
                    Size = if b then UDim2.fromOffset(2, 12) else UDim2.fromOffset(2, 4),
                })
                tween(activeGlow, TweenFast, {
                    BackgroundTransparency = if b then 0.68 else 1,
                    Size = if b then UDim2.fromOffset(6, 18) else UDim2.fromOffset(2, 4),
                })
                tween(iceFill, TweenFast, { BackgroundTransparency = if b then 0.16 else 1 })
                tween(housingStroke, TweenFast, { Transparency = if b then 0.52 else 0.85 })
                tween(crystalThumb, TweenSmooth, {
                    Position = if b then UDim2.new(1, -13, 0.5, 0) else UDim2.new(0, 3, 0.5, 0),
                    BackgroundTransparency = if b then 0.04 else 0.50,
                })
                if linkedKeybind and linkedKeybind.SyncState then
                    linkedKeybind.SyncState(b)
                end
                if not silent then
                    if cfg.Callback then
                        task.spawn(cfg.Callback, b)
                    end
                    if cfg.Flag then
                        onSettingChanged(cfg.Flag)
                    end
                end
            end

            addConnection(row.MouseEnter:Connect(function()
                if not value then
                    tween(label, TweenMicro, { TextTransparency = 0.14 })
                    tween(housingStroke, TweenMicro, { Transparency = 0.72 })
                end
            end))
            addConnection(row.MouseLeave:Connect(function()
                if not value then
                    tween(label, TweenMicro, { TextTransparency = 0.30 })
                    tween(housingStroke, TweenMicro, { Transparency = 0.85 })
                end
            end))
            addConnection(row.MouseButton1Click:Connect(function()
                setValue(not value, false)
            end))

            if cfg.Flag then
                flags[cfg.Flag] = {
                    Kind = "Toggle",
                    Default = defaultVal,
                    Get = function() return value end,
                    Set = function(v, silent)
                        if type(v) == "boolean" then
                            setValue(v, silent)
                        end
                    end,
                }
            end

            local settingsContainer: any = nil

            local toggleAPI = {
                Get = function() return value end,
                Set = function(_, v: boolean, silent: boolean?) setValue(v, silent) end,
                SetVisible = function(_, vis: boolean)
                    row.Visible = vis == true
                    notifyLayout()
                end,
            }

            function toggleAPI:AddSettings(title: string?)
                if settingsContainer then
                    return settingsContainer
                end
                hasSettings = true
                reflowRowRight()
                settingsContainer = attachCogTrigger(
                    row,
                    UDim2.new(1, 0, 0.5, 0),
                    Vector2.new(1, 0.5),
                    zBase + 3,
                    title or cfg.Name
                )
                return settingsContainer
            end

            function toggleAPI:AddKeybind(kbCfg: KeybindConfig)
                hasKeybind = true
                local base = getRightOffsetBase()
                local kb = buildKeycapChip(
                    row,
                    UDim2.new(1, -(base + 38), 0.5, 0),
                    Vector2.new(1, 0.5),
                    zBase + 3,
                    {
                        Name = kbCfg.Name or cfg.Name,
                        Flag = kbCfg.Flag,
                        Default = kbCfg.Default,
                        Mode = kbCfg.Mode,
                        NoList = kbCfg.NoList,
                        NoMode = kbCfg.NoMode,
                        GetLinkedActive = function()
                            return value
                        end,
                        ChangedCallback = kbCfg.ChangedCallback,
                        ModeChangedCallback = kbCfg.ModeChangedCallback,
                        Callback = function(kbState)
                            setValue(kbState, false)
                            if kbCfg.Callback then
                                kbCfg.Callback(kbState)
                            end
                        end,
                    }
                )
                keybindHolder = if kb.Chip and kb.Chip.Parent and kb.Chip.Parent:IsA("GuiObject") then kb.Chip.Parent else nil
                reflowRowRight()
                linkedKeybind = kb
                if kb.GetMode and kb.GetMode() == "Always" and not value then
                    setValue(true, true)
                elseif kb.SyncState then
                    kb.SyncState(value)
                end
                return kb
            end

            function toggleAPI:AddColorPicker(cpCfg: ColorPickerConfig)
                colorCount += 1
                local base = getRightOffsetBase()
                local xOff = base + 38 + (if hasKeybind then 106 else 0) + ((colorCount - 1) * 24)
                local cp = buildColorSwatch(
                    row,
                    UDim2.new(1, -xOff, 0.5, 0),
                    Vector2.new(1, 0.5),
                    zBase + 3,
                    {
                        Name = cpCfg.Name or cfg.Name,
                        Flag = cpCfg.Flag,
                        Default = cpCfg.Default,
                        Callback = cpCfg.Callback,
                    }
                )
                local children = row:GetChildren()
                for i = #children, 1, -1 do
                    if children[i].Name == "ColorSwatch" and children[i]:IsA("GuiObject") then
                        table.insert(swatchRefs, children[i] :: GuiObject)
                        break
                    end
                end
                reflowRowRight()
                return cp
            end

            return toggleAPI
        end

        function groupAPI:AddColorPickerRow(cpCfg: ColorPickerConfig)
            local row = create("Frame", {
                Name = "ColorRow_" .. (cpCfg.Name or "Color"),
                Size = UDim2.new(1, 0, 0, 22),
                BackgroundTransparency = 1,
                LayoutOrder = nextOrder(),
                ZIndex = zBase,
                Parent = box,
            })

            create("TextLabel", {
                Size = UDim2.new(1, -28, 1, 0),
                BackgroundTransparency = 1,
                Font = Theme.FontRegular,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextColor3 = Theme.Text,
                TextTransparency = 0.20,
                Text = cpCfg.Name or "Color",
                ZIndex = zBase + 1,
                Parent = row,
            })

            local cp = buildColorSwatch(
                row,
                UDim2.new(1, 0, 0.5, 0),
                Vector2.new(1, 0.5),
                zBase + 2,
                cpCfg
            )

            return {
                Get = cp.Get,
                Set = cp.Set,
                SetVisible = function(_, vis: boolean)
                    row.Visible = vis == true
                    notifyLayout()
                end,
            }
        end

        function groupAPI:AddSettingsRow(name: string, title: string?)
            local row = create("Frame", {
                Name = "SettingsRow_" .. name,
                Size = UDim2.new(1, 0, 0, 24),
                BackgroundTransparency = 1,
                LayoutOrder = nextOrder(),
                ZIndex = zBase,
                Parent = box,
            })

            create("TextLabel", {
                Size = UDim2.new(1, -24, 1, 0),
                BackgroundTransparency = 1,
                Font = Theme.FontRegular,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextColor3 = Theme.Text,
                TextTransparency = 0.16,
                Text = name,
                ZIndex = zBase + 1,
                Parent = row,
            })

            local settingsContainer: any = nil
            local rowAPI = {
                SetVisible = function(_, vis: boolean)
                    row.Visible = vis == true
                    notifyLayout()
                end,
            }

            function rowAPI:AddSettings(customTitle: string?)
                if settingsContainer then
                    return settingsContainer
                end
                settingsContainer = attachCogTrigger(
                    row,
                    UDim2.new(1, 0, 0.5, 0),
                    Vector2.new(1, 0.5),
                    zBase + 2,
                    customTitle or title or name
                )
                return settingsContainer
            end

            return rowAPI
        end

        function groupAPI:AddKeybind(cfg: KeybindConfig)
            local row = create("Frame", {
                Name = "Keybind_" .. (cfg.Name or "Bind"),
                Size = UDim2.new(1, 0, 0, 26),
                BackgroundTransparency = 1,
                LayoutOrder = nextOrder(),
                ZIndex = zBase,
                Parent = box,
            })

            create("TextLabel", {
                Size = UDim2.new(1, if cfg.NoMode then -76 else -116, 1, 0),
                BackgroundTransparency = 1,
                Font = Theme.FontRegular,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextColor3 = Theme.Text,
                TextTransparency = 0.14,
                Text = cfg.Name or "Keybind",
                ZIndex = zBase + 1,
                Parent = row,
            })

            local kb = buildKeycapChip(
                row,
                UDim2.new(1, 0, 0.5, 0),
                Vector2.new(1, 0.5),
                zBase + 2,
                cfg
            )
            kb.SetVisible = function(_, vis: boolean)
                row.Visible = vis == true
                notifyLayout()
            end
            return kb
        end

        function groupAPI:AddSlider(cfg: {
            Name: string,
            Flag: string?,
            Min: number,
            Max: number,
            Step: number?,
            Default: number?,
            Suffix: string?,
            MinText: string?,
            MaxText: string?,
            JujuStyle: boolean?,
            Callback: ((number) -> ())?,
        })
            local minVal = cfg.Min
            local maxVal = cfg.Max
            local step = cfg.Step or 1
            local suffix = cfg.Suffix or ""
            local minText = cfg.MinText
            local maxText = cfg.MaxText
            local jujuStyle = cfg.JujuStyle == true
            local value = clampSliderExact(cfg.Default or minVal, minVal, maxVal)
            local editingValue = false
            local hasSettings = false

            local function displayText(v: number): string
                if minText and math.abs(v - minVal) <= 1e-6 then
                    return minText
                end
                if maxText and math.abs(v - maxVal) <= 1e-6 then
                    return maxText
                end
                return formatSliderValue(v, step, suffix)
            end

            local holder = create("Frame", {
                Name = "Slider_" .. cfg.Name,
                Size = UDim2.new(1, 0, 0, if jujuStyle then 38 else 36),
                BackgroundTransparency = 1,
                ClipsDescendants = false,
                LayoutOrder = nextOrder(),
                ZIndex = zBase,
                Parent = box,
            })

            local titleLabel: TextLabel
            local valueChip: Frame
            local valueStroke: UIStroke
            local valueBox: TextBox

            if jujuStyle then

                local headerRow = create("Frame", {
                    Name = "InlineHeader",
                    Position = UDim2.fromOffset(0, 0),
                    Size = UDim2.new(1, -24, 0, 18),
                    BackgroundTransparency = 1,
                    ZIndex = zBase + 1,
                    Parent = holder,
                }, {
                    create("UIListLayout", {
                        FillDirection = Enum.FillDirection.Horizontal,
                        VerticalAlignment = Enum.VerticalAlignment.Center,
                        SortOrder = Enum.SortOrder.LayoutOrder,
                        Padding = UDim.new(0, 6),
                    }),
                })

                titleLabel = create("TextLabel", {
                    AutomaticSize = Enum.AutomaticSize.X,
                    Size = UDim2.new(0, 0, 1, 0),
                    BackgroundTransparency = 1,
                    Font = Theme.FontRegular,
                    TextSize = 12,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextColor3 = Theme.Text,
                    TextTransparency = 0.12,
                    Text = cfg.Name,
                    LayoutOrder = 1,
                    ZIndex = zBase + 1,
                    Parent = headerRow,
                })

                create("Frame", {
                    Name = "InlinePipe",
                    Size = UDim2.fromOffset(1, 11),
                    BackgroundColor3 = Theme.IcePale,
                    BackgroundTransparency = 0.58,
                    BorderSizePixel = 0,
                    LayoutOrder = 2,
                    ZIndex = zBase + 1,
                    Parent = headerRow,
                })

                valueChip = create("Frame", {
                    Name = "ValueChip",
                    AutomaticSize = Enum.AutomaticSize.X,
                    Size = UDim2.fromOffset(42, 17),
                    BackgroundColor3 = Theme.FieldBg,
                    BackgroundTransparency = 0.72,
                    BorderSizePixel = 0,
                    LayoutOrder = 3,
                    ZIndex = zBase + 1,
                    Parent = headerRow,
                }, {
                    create("UICorner", { CornerRadius = UDim.new(0, 4) }),
                    create("UIPadding", {
                        PaddingLeft = UDim.new(0, 6),
                        PaddingRight = UDim.new(0, 6),
                    }),
                })

                valueStroke = create("UIStroke", {
                    Color = Theme.Hairline,
                    Thickness = 1,
                    Transparency = 0.90,
                    Parent = valueChip,
                })

                valueBox = create("TextBox", {
                    Name = "ValueInput",
                    AutomaticSize = Enum.AutomaticSize.X,
                    Size = UDim2.new(0, 28, 1, 0),
                    BackgroundTransparency = 1,
                    ClearTextOnFocus = false,
                    Font = Theme.FontMono,
                    TextSize = 11,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextColor3 = Theme.FrostWhite,
                    PlaceholderColor3 = Theme.Text,
                    TextTransparency = 0.08,
                    Text = displayText(value),
                    ZIndex = zBase + 2,
                    Parent = valueChip,
                })
            else
                titleLabel = create("TextLabel", {
                    Position = UDim2.fromOffset(0, 0),
                    Size = UDim2.new(1, -64, 0, 17),
                    BackgroundTransparency = 1,
                    Font = Theme.FontRegular,
                    TextSize = 12,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    TextColor3 = Theme.Text,
                    TextTransparency = 0.12,
                    Text = cfg.Name,
                    ZIndex = zBase + 1,
                    Parent = holder,
                })

                valueChip = create("Frame", {
                    Name = "ValueChip",
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.fromScale(1, 0),
                    Size = UDim2.fromOffset(58, 17),
                    BackgroundColor3 = Theme.FieldBg,
                    BackgroundTransparency = 0.54,
                    BorderSizePixel = 0,
                    ZIndex = zBase + 1,
                    Parent = holder,
                }, {
                    create("UICorner", { CornerRadius = UDim.new(0, 4) }),
                })

                valueStroke = create("UIStroke", {
                    Color = Theme.Hairline,
                    Thickness = 1,
                    Transparency = 0.88,
                    Parent = valueChip,
                })

                valueBox = create("TextBox", {
                    Name = "ValueInput",
                    Position = UDim2.fromOffset(4, 0),
                    Size = UDim2.new(1, -8, 1, 0),
                    BackgroundTransparency = 1,
                    ClearTextOnFocus = false,
                    Font = Theme.FontMono,
                    TextSize = 11,
                    TextXAlignment = Enum.TextXAlignment.Right,
                    TextColor3 = Theme.Text,
                    PlaceholderColor3 = Theme.Text,
                    TextTransparency = 0.20,
                    Text = displayText(value),
                    ZIndex = zBase + 2,
                    Parent = valueChip,
                })
            end

            local trackHit = create("TextButton", {
                Name = "SliderHit",
                Position = UDim2.fromOffset(0, if jujuStyle then 20 else 18),
                Size = UDim2.new(1, 0, 0, 18),
                BackgroundTransparency = 1,
                AutoButtonColor = false,
                Text = "",
                Active = true,
                ClipsDescendants = false,
                ZIndex = zBase + 1,
                Parent = holder,
            })

            local trackGroove = create("Frame", {
                Name = "Track",
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 0, 0.5, 0),
                Size = UDim2.new(1, 0, 0, if jujuStyle then 8 else 4),
                BackgroundColor3 = Theme.TrackBg,
                BackgroundTransparency = 0.06,
                BorderSizePixel = 0,
                ClipsDescendants = jujuStyle,
                ZIndex = zBase + 2,
                Parent = trackHit,
            }, {
                create("UICorner", { CornerRadius = UDim.new(1, 0) }),
                create("UIStroke", {
                    Color = Theme.Hairline,
                    Thickness = 1,
                    Transparency = if jujuStyle then 0.82 else 0.88,
                }),
            })

            local fillRail = create("Frame", {
                Name = "IceFill",
                Size = UDim2.fromScale(0, 1),
                BackgroundColor3 = Theme.IceMid,
                BackgroundTransparency = 0.08,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                ZIndex = zBase + 3,
                Parent = trackGroove,
            }, {
                create("UICorner", { CornerRadius = UDim.new(1, 0) }),
                create("UIGradient", {
                    Rotation = 0,
                    Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0.00, Theme.IceDeep),
                        ColorSequenceKeypoint.new(0.55, Theme.IceBlue),
                        ColorSequenceKeypoint.new(1.00, Theme.IcePale),
                    }),
                }),
                create("Frame", {
                    Position = UDim2.fromOffset(1, 0),
                    Size = UDim2.new(1, -2, 0, 1),
                    BackgroundColor3 = Theme.FrostWhite,
                    BackgroundTransparency = 0.68,
                    BorderSizePixel = 0,
                    ZIndex = zBase + 4,
                }),
            })

            local thumbGlow: ImageLabel? = nil
            local thumb: Frame? = nil
            local thumbStroke: UIStroke? = nil
            local thumbScale: UIScale? = nil

            if not jujuStyle then
                thumbGlow = create("ImageLabel", {
                    Name = "ThumbGlow",
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.new(0, 5, 0.5, 0),
                    Size = UDim2.fromOffset(18, 18),
                    BackgroundTransparency = 1,
                    Image = SHADOW_IMAGE,
                    ImageColor3 = Theme.IceBlue,
                    ImageTransparency = 0.84,
                    ScaleType = Enum.ScaleType.Slice,
                    SliceCenter = Rect.new(10, 10, 118, 118),
                    ZIndex = zBase + 4,
                    Parent = trackGroove,
                })

                thumb = create("Frame", {
                    Name = "SliderThumb",
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.new(0, 5, 0.5, 0),
                    Size = UDim2.fromOffset(10, 10),
                    BackgroundColor3 = Theme.FrostWhite,
                    BackgroundTransparency = 0.02,
                    BorderSizePixel = 0,
                    ZIndex = zBase + 6,
                    Parent = trackGroove,
                }, {
                    create("UICorner", { CornerRadius = UDim.new(1, 0) }),
                })

                thumbStroke = create("UIStroke", {
                    Color = Theme.WindowTop,
                    Thickness = 1.5,
                    Transparency = 0.22,
                    Parent = thumb,
                })

                thumbScale = create("UIScale", { Scale = 1, Parent = thumb })
            end

            local function applyVisuals(pct: number, instant: boolean?)
                local p = math.clamp(pct, 0, 1)
                fillRail.Visible = (p > 0.002)
                if instant then
                    fillRail.Size = UDim2.fromScale(p, 1)
                    if thumb and thumbGlow then
                        local thumbPos = UDim2.new(p, 5 - (10 * p), 0.5, 0)
                        thumb.Position = thumbPos
                        thumbGlow.Position = thumbPos
                    end
                else
                    local slideTween = TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
                    tween(fillRail, slideTween, { Size = UDim2.fromScale(p, 1) })
                    if thumb and thumbGlow then
                        local thumbPos = UDim2.new(p, 5 - (10 * p), 0.5, 0)
                        tween(thumb, slideTween, { Position = thumbPos })
                        tween(thumbGlow, slideTween, { Position = thumbPos })
                    end
                end

                if not editingValue then
                    valueBox.Text = displayText(value)
                end
            end

            local function setValue(newVal: number, silent: boolean?, instant: boolean?, exact: boolean?)
                local resolved = if exact
                    then clampSliderExact(newVal, minVal, maxVal)
                    else roundToStep(newVal, minVal, maxVal, step)
                value = resolved
                local denom = maxVal - minVal
                local pct = if denom > 0 then (resolved - minVal) / denom else 0
                applyVisuals(pct, instant)
                if not silent then
                    if cfg.Callback then
                        task.spawn(cfg.Callback, resolved)
                    end
                    if cfg.Flag then
                        onSettingChanged(cfg.Flag)
                    end
                end
            end

            setValue(value, true, true, true)
            local defaultVal = value

            local sliding = false
            local slideInputObj: InputObject? = nil
            local idleChipAlpha = if jujuStyle then 0.72 else 0.54
            local idleStrokeAlpha = if jujuStyle then 0.90 else 0.88
            local idleBoxAlpha = if jujuStyle then 0.08 else 0.20

            addConnection(valueChip.MouseEnter:Connect(function()
                if not editingValue and not sliding then
                    tween(valueChip, TweenMicro, { BackgroundTransparency = 0.22 })
                    tween(valueStroke, TweenMicro, { Transparency = 0.62 })
                    tween(valueBox, TweenMicro, { TextTransparency = 0.0 })
                end
            end))

            addConnection(valueChip.MouseLeave:Connect(function()
                if not editingValue and not sliding then
                    tween(valueChip, TweenMicro, { BackgroundTransparency = idleChipAlpha })
                    tween(valueStroke, TweenMicro, { Transparency = idleStrokeAlpha })
                    tween(valueBox, TweenMicro, { TextTransparency = idleBoxAlpha })
                end
            end))

            addConnection(valueBox.Focused:Connect(function()
                editingValue = true
                valueBox.Text = formatSliderRaw(value, step)
                tween(titleLabel, TweenMicro, { TextTransparency = 0.0 })
                tween(valueChip, TweenMicro, { BackgroundTransparency = 0.10 })
                tween(valueStroke, TweenMicro, { Color = Theme.IcePale, Transparency = 0.36 })
                tween(valueBox, TweenMicro, { TextTransparency = 0.0 })
            end))

            addConnection(valueBox.FocusLost:Connect(function()
                editingValue = false
                local raw = valueBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
                local lowerRaw = string.lower(raw)
                if minText and lowerRaw == string.lower(minText) then
                    setValue(minVal, false, false, true)
                elseif maxText and lowerRaw == string.lower(maxText) then
                    setValue(maxVal, false, false, true)
                else
                    if #suffix > 0 and #raw >= #suffix and string.lower(raw:sub(-#suffix)) == string.lower(suffix) then
                        raw = raw:sub(1, #raw - #suffix):gsub("%s+$", "")
                    end
                    local parsed = tonumber(raw)
                    if parsed ~= nil and parsed == parsed and parsed ~= math.huge and parsed ~= -math.huge then
                        setValue(parsed, false, false, true)
                    else
                        valueBox.Text = displayText(value)
                    end
                end
                tween(titleLabel, TweenFast, { TextTransparency = 0.12 })
                tween(valueChip, TweenFast, { BackgroundTransparency = idleChipAlpha })
                tween(valueStroke, TweenFast, { Color = Theme.Hairline, Transparency = idleStrokeAlpha })
                tween(valueBox, TweenFast, { TextTransparency = idleBoxAlpha })
            end))

            local function updateFromScreenX(screenX: number)
                local absW = trackGroove.AbsoluteSize.X
                if absW <= 1 then
                    return
                end
                local pct: number
                if jujuStyle then
                    pct = math.clamp((screenX - trackGroove.AbsolutePosition.X) / absW, 0, 1)
                else
                    local travel = math.max(absW - 10, 1)
                    pct = math.clamp((screenX - (trackGroove.AbsolutePosition.X + 5)) / travel, 0, 1)
                end
                local snapped = roundToStep(minVal + (maxVal - minVal) * pct, minVal, maxVal, step)
                if snapped ~= value then
                    setValue(snapped, false, false, false)
                end
            end

            addConnection(trackHit.MouseEnter:Connect(function()
                if not sliding and thumbGlow and thumbScale then
                    tween(thumbGlow, TweenMicro, { ImageTransparency = 0.60 })
                    tween(thumbScale, TweenMicro, { Scale = 1.08 })
                end
            end))

            addConnection(trackHit.MouseLeave:Connect(function()
                if not sliding and thumbGlow and thumbScale then
                    tween(thumbGlow, TweenFast, { ImageTransparency = 0.84 })
                    tween(thumbScale, TweenFast, { Scale = 1 })
                end
            end))

            addConnection(trackHit.InputBegan:Connect(function(input)
                if isPointerBegin(input) then
                    if valueBox:IsFocused() then
                        valueBox:ReleaseFocus(false)
                    end
                    sliding = true
                    slideInputObj = input
                    column.ScrollingEnabled = false
                    tween(titleLabel, TweenMicro, { TextTransparency = 0.0 })
                    if thumbScale and thumbStroke and thumbGlow then
                        tween(thumbScale, TweenMicro, { Scale = 1.18 })
                        tween(thumbStroke, TweenMicro, { Color = Theme.IceDeep, Transparency = 0.08 })
                        tween(thumbGlow, TweenMicro, { ImageTransparency = 0.44 })
                    end
                    tween(valueChip, TweenMicro, { BackgroundTransparency = 0.22 })
                    tween(valueStroke, TweenMicro, { Transparency = 0.62 })
                    tween(valueBox, TweenMicro, { TextTransparency = 0.0 })
                    updateFromScreenX(input.Position.X)
                end
            end))

            addConnection(UserInputService.InputChanged:Connect(function(input)
                if not sliding or not isPointerMove(input) then
                    return
                end
                if input.UserInputType == Enum.UserInputType.Touch and slideInputObj ~= nil and input ~= slideInputObj then
                    return
                end
                updateFromScreenX(input.Position.X)
            end))

            addConnection(UserInputService.InputEnded:Connect(function(input)
                if not sliding then
                    return
                end
                if input == slideInputObj or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                    sliding = false
                    slideInputObj = nil
                    column.ScrollingEnabled = true
                    tween(titleLabel, TweenFast, { TextTransparency = 0.12 })
                    if thumbScale and thumbStroke and thumbGlow then
                        tween(thumbScale, TweenFast, { Scale = 1 })
                        tween(thumbStroke, TweenFast, { Color = Theme.WindowTop, Transparency = 0.22 })
                        tween(thumbGlow, TweenFast, { ImageTransparency = 0.84 })
                    end
                    if not editingValue then
                        tween(valueChip, TweenFast, { BackgroundTransparency = idleChipAlpha })
                        tween(valueStroke, TweenFast, { Transparency = idleStrokeAlpha })
                        tween(valueBox, TweenFast, { TextTransparency = idleBoxAlpha })
                    end
                end
            end))

            if cfg.Flag then
                flags[cfg.Flag] = {
                    Kind = "Slider",
                    Default = defaultVal,
                    Get = function() return value end,
                    Set = function(v, silent)
                        local num = tonumber(v)
                        if num then
                            setValue(num, silent, false, true)
                        end
                    end,
                }
            end

            local settingsContainer: any = nil
            local sliderAPI = {
                Get = function() return value end,
                Set = function(_, v: number, silent: boolean?) setValue(v, silent, false, true) end,
                SetVisible = function(_, vis: boolean)
                    holder.Visible = vis == true
                    notifyLayout()
                end,
            }

            function sliderAPI:AddSettings(title: string?)
                if settingsContainer then
                    return settingsContainer
                end
                hasSettings = true
                if not jujuStyle then
                    valueChip.Position = UDim2.new(1, -22, 0, 0)
                    titleLabel.Size = UDim2.new(1, -86, 0, 17)
                end
                settingsContainer = attachCogTrigger(
                    holder,
                    UDim2.new(1, 0, 0, 9),
                    Vector2.new(1, 0.5),
                    zBase + 4,
                    title or cfg.Name
                )
                return settingsContainer
            end

            return sliderAPI
        end

        local function makeButton(parent: Instance, cfg: { Name: string, Callback: (() -> ())? }, order: number, size: UDim2?): TextButton
            local btn = create("TextButton", {
                Name = "FrostBtn_" .. cfg.Name,
                Size = size or UDim2.new(1, 0, 0, 29),
                BackgroundColor3 = Theme.ControlTop,
                BackgroundTransparency = 0.22,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Text = "",
                LayoutOrder = order,
                ZIndex = zBase + 1,
                Parent = parent,
            }, {
                create("UICorner", { CornerRadius = UDim.new(0, 5) }),
                create("UIGradient", {
                    Rotation = 90,
                    Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0.0, Theme.ControlTop),
                        ColorSequenceKeypoint.new(1.0, Theme.ControlBottom),
                    }),
                }),
            })

            local stroke = addGlassBorder(btn, 0.80)
            local buttonScale = create("UIScale", { Scale = 1, Parent = btn })

            local iceHover = create("Frame", {
                Size = UDim2.fromScale(1, 1),
                BackgroundColor3 = Theme.IceMid,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ZIndex = zBase + 1,
                Parent = btn,
            }, {
                create("UICorner", { CornerRadius = UDim.new(0, 5) }),
            })

            local topCatch = create("Frame", {
                Position = UDim2.fromOffset(6, 0),
                Size = UDim2.new(1, -12, 0, 1),
                BackgroundColor3 = Theme.FrostWhite,
                BackgroundTransparency = 0.72,
                BorderSizePixel = 0,
                ZIndex = zBase + 2,
                Parent = btn,
            }, {
                create("UIGradient", {
                    Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0.0, 1.0),
                        NumberSequenceKeypoint.new(0.5, 0.0),
                        NumberSequenceKeypoint.new(1.0, 1.0),
                    }),
                }),
            })

            local buttonLabel = create("TextLabel", {
                Size = UDim2.fromScale(1, 1),
                BackgroundTransparency = 1,
                Font = Theme.FontMedium,
                TextSize = 11,
                TextColor3 = Theme.Text,
                TextTransparency = 0.08,
                Text = cfg.Name,
                ZIndex = zBase + 3,
                Parent = btn,
            })

            addConnection(btn.MouseEnter:Connect(function()
                tween(buttonLabel, TweenMicro, { TextTransparency = 0.0 })
                tween(iceHover, TweenMicro, { BackgroundTransparency = 0.78 })
                tween(stroke, TweenMicro, { Transparency = 0.58 })
                tween(topCatch, TweenMicro, { BackgroundTransparency = 0.34 })
            end))
            addConnection(btn.MouseLeave:Connect(function()
                tween(buttonLabel, TweenFast, { TextTransparency = 0.08 })
                tween(iceHover, TweenFast, { BackgroundTransparency = 1 })
                tween(stroke, TweenFast, { Transparency = 0.80 })
                tween(topCatch, TweenFast, { BackgroundTransparency = 0.72 })
            end))
            addConnection(btn.MouseButton1Click:Connect(function()
                playShineEffect(btn, zBase + 4)
                tween(buttonScale, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 0.97 })
                task.delay(0.07, function()
                    if btn.Parent then
                        tween(buttonScale, TweenFast, { Scale = 1 })
                    end
                end)
                if cfg.Callback then
                    task.spawn(cfg.Callback)
                end
            end))

            return btn
        end

        function groupAPI:AddButton(cfg: { Name: string, Callback: (() -> ())? })
            return makeButton(box, cfg, nextOrder(), UDim2.new(1, 0, 0, 29))
        end

        function groupAPI:AddButtonRow(buttons: { { Name: string, Callback: (() -> ())? } })
            local count = math.max(#buttons, 1)
            local row = create("Frame", {
                Name = "ButtonRow",
                Size = UDim2.new(1, 0, 0, 29),
                BackgroundTransparency = 1,
                LayoutOrder = nextOrder(),
                ZIndex = zBase,
                Parent = box,
            }, {
                create("UIGridLayout", {
                    CellPadding = UDim2.fromOffset(6, 0),
                    CellSize = UDim2.new(1 / count, -((count - 1) * 6) / count, 1, 0),
                    SortOrder = Enum.SortOrder.LayoutOrder,
                }),
            })

            for i, cfg in ipairs(buttons) do
                makeButton(row, cfg, i, nil)
            end

            return row
        end

        function groupAPI:AddInput(cfg: {
            Name: string,
            Flag: string?,
            Placeholder: string?,
            Default: string?,
            Callback: ((string) -> ())?,
        })
            local defaultVal = cfg.Default or ""
            local value = defaultVal

            local wrap = create("Frame", {
                Name = "Input_" .. cfg.Name,
                Size = UDim2.new(1, 0, 0, 44),
                BackgroundTransparency = 1,
                LayoutOrder = nextOrder(),
                ZIndex = zBase,
                Parent = box,
            })

            create("TextLabel", {
                Size = UDim2.new(1, 0, 0, 14),
                BackgroundTransparency = 1,
                Font = Theme.FontRegular,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = Theme.Text,
                TextTransparency = 0.28,
                Text = cfg.Name,
                ZIndex = zBase + 1,
                Parent = wrap,
            })

            local field = create("Frame", {
                Position = UDim2.fromOffset(0, 18),
                Size = UDim2.new(1, 0, 0, 26),
                BackgroundColor3 = Theme.FieldBg,
                BackgroundTransparency = 0.22,
                BorderSizePixel = 0,
                ZIndex = zBase + 1,
                Parent = wrap,
            }, {
                create("UICorner", { CornerRadius = UDim.new(0, 5) }),
            })

            local fieldStroke = addGlassBorder(field, 0.84)

            local textBox = create("TextBox", {
                Position = UDim2.fromOffset(9, 0),
                Size = UDim2.new(1, -18, 1, 0),
                BackgroundTransparency = 1,
                ClearTextOnFocus = false,
                Font = Theme.FontRegular,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = Theme.Text,
                TextTransparency = 0.04,
                PlaceholderColor3 = Theme.Text,
                PlaceholderText = cfg.Placeholder or "Enter name...",
                Text = value,
                ZIndex = zBase + 2,
                Parent = field,
            })

            local function setValue(v: string, silent: boolean?)
                value = v
                textBox.Text = v
                if not silent then
                    if cfg.Callback then
                        task.spawn(cfg.Callback, v)
                    end
                    if cfg.Flag then
                        onSettingChanged(cfg.Flag)
                    end
                end
            end

            addConnection(textBox.Focused:Connect(function()
                tween(fieldStroke, TweenMicro, { Transparency = 0.50 })
            end))
            addConnection(textBox.FocusLost:Connect(function()
                tween(fieldStroke, TweenFast, { Transparency = 0.84 })
                value = textBox.Text
                if cfg.Callback then
                    task.spawn(cfg.Callback, value)
                end
                if cfg.Flag then
                    onSettingChanged(cfg.Flag)
                end
            end))

            if cfg.Flag then
                flags[cfg.Flag] = {
                    Kind = "Input",
                    Default = defaultVal,
                    Get = function() return textBox.Text end,
                    Set = function(v, silent)
                        if type(v) == "string" then
                            setValue(v, silent)
                        end
                    end,
                }
            end

            return {
                Get = function() return textBox.Text end,
                Set = function(_, v: string, silent: boolean?) setValue(v, silent) end,
                SetVisible = function(_, vis: boolean)
                    wrap.Visible = vis == true
                    notifyLayout()
                end,
            }
        end

        function groupAPI:AddList(cfg: {
            Name: string,
            Height: number?,
            Options: { string },
            EmptyText: string?,
            Callback: ((string) -> ())?,
        })
            local items: { string } = table.clone(cfg.Options)
            local selected = items[1] or ""
            local emptyText = cfg.EmptyText or "No configs found"
            local listH = cfg.Height or 110

            local wrap = create("Frame", {
                Name = "List_" .. cfg.Name,
                Size = UDim2.new(1, 0, 0, listH + 18),
                BackgroundTransparency = 1,
                LayoutOrder = nextOrder(),
                ZIndex = zBase,
                Parent = box,
            })

            create("TextLabel", {
                Size = UDim2.new(1, 0, 0, 14),
                BackgroundTransparency = 1,
                Font = Theme.FontRegular,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = Theme.Text,
                TextTransparency = 0.28,
                Text = cfg.Name,
                ZIndex = zBase + 1,
                Parent = wrap,
            })

            local scroller = create("ScrollingFrame", {
                Position = UDim2.fromOffset(0, 18),
                Size = UDim2.new(1, 0, 0, listH),
                BackgroundColor3 = Theme.FieldBg,
                BackgroundTransparency = 0.20,
                BorderSizePixel = 0,
                CanvasSize = UDim2.fromOffset(0, 0),
                ScrollBarThickness = 2,
                ScrollBarImageColor3 = Theme.IcePale,
                ScrollBarImageTransparency = 0.62,
                ZIndex = zBase + 1,
                Parent = wrap,
            }, {
                create("UICorner", { CornerRadius = UDim.new(0, 5) }),
                create("UIPadding", {
                    PaddingTop = UDim.new(0, 4),
                    PaddingBottom = UDim.new(0, 4),
                    PaddingLeft = UDim.new(0, 4),
                    PaddingRight = UDim.new(0, 4),
                }),
            })
            addGlassBorder(scroller, 0.84)

            local listLayout = create("UIListLayout", {
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 3),
                Parent = scroller,
            })

            addConnection(listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
                scroller.CanvasSize = UDim2.fromOffset(0, listLayout.AbsoluteContentSize.Y + 8)
            end))

            local rebuild: () -> ()
            local function selectItem(name: string, silent: boolean?)
                selected = name
                rebuild()
                if not silent and cfg.Callback then
                    task.spawn(cfg.Callback, name)
                end
            end

            rebuild = function()
                for _, child in ipairs(scroller:GetChildren()) do
                    if child:IsA("TextButton") or child:IsA("TextLabel") then
                        child:Destroy()
                    end
                end
                if #items == 0 then
                    create("TextLabel", {
                        Size = UDim2.new(1, 0, 0, 26),
                        BackgroundTransparency = 1,
                        Font = Theme.FontRegular,
                        TextSize = 11,
                        TextColor3 = Theme.Text,
                        TextTransparency = 0.56,
                        Text = emptyText,
                        ZIndex = zBase + 2,
                        Parent = scroller,
                    })
                    return
                end
                for idx, itemName in ipairs(items) do
                    local isSel = (itemName == selected)
                    local rowBtn = create("TextButton", {
                        Size = UDim2.new(1, 0, 0, 24),
                        BackgroundColor3 = Theme.IceMid,
                        BackgroundTransparency = if isSel then 0.72 else 1,
                        BorderSizePixel = 0,
                        AutoButtonColor = false,
                        Text = "",
                        LayoutOrder = idx,
                        ZIndex = zBase + 2,
                        Parent = scroller,
                    }, {
                        create("UICorner", { CornerRadius = UDim.new(0, 4) }),
                    })

                    local bar = create("Frame", {
                        AnchorPoint = Vector2.new(0, 0.5),
                        Position = UDim2.new(0, 5, 0.5, 0),
                        Size = UDim2.fromOffset(2, 11),
                        BackgroundColor3 = Theme.IcePale,
                        BackgroundTransparency = if isSel then 0.08 else 1,
                        BorderSizePixel = 0,
                        ZIndex = zBase + 3,
                        Parent = rowBtn,
                    }, {
                        create("UICorner", { CornerRadius = UDim.new(1, 0) }),
                    })

                    local lbl = create("TextLabel", {
                        Position = UDim2.fromOffset(if isSel then 12 else 7, 0),
                        Size = UDim2.new(1, -16, 1, 0),
                        BackgroundTransparency = 1,
                        Font = if isSel then Theme.FontMedium else Theme.FontRegular,
                        TextSize = 11,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        TextColor3 = Theme.Text,
                        TextTransparency = if isSel then 0.0 else 0.34,
                        Text = itemName,
                        ZIndex = zBase + 3,
                        Parent = rowBtn,
                    })

                    rowBtn.MouseEnter:Connect(function()
                        if selected ~= itemName then
                            tween(rowBtn, TweenMicro, { BackgroundTransparency = 0.88 })
                            tween(lbl, TweenMicro, { TextTransparency = 0.10 })
                        end
                    end)
                    rowBtn.MouseLeave:Connect(function()
                        if selected ~= itemName then
                            tween(rowBtn, TweenMicro, { BackgroundTransparency = 1 })
                            tween(lbl, TweenMicro, { TextTransparency = 0.34 })
                        end
                    end)
                    rowBtn.MouseButton1Click:Connect(function()
                        selectItem(itemName, false)
                    end)
                    local _ = bar
                end
            end

            rebuild()

            return {
                Get = function() return selected end,
                Set = function(_, v: string, silent: boolean?) selectItem(v, silent) end,
                Refresh = function(_, newItems: { string }, keepSel: boolean?)
                    items = table.clone(newItems)
                    if not keepSel or not table.find(items, selected) then
                        selected = items[1] or ""
                    end
                    rebuild()
                end,
                SetVisible = function(_, vis: boolean)
                    wrap.Visible = vis == true
                    notifyLayout()
                end,
            }
        end

        function groupAPI:AddDropdown(cfg: {
            Name: string,
            Flag: string?,
            Options: { string },
            Default: any?,
            Multi: boolean?,
            RequiresOne: boolean?,
            Callback: ((any) -> ())?,
        })
            local optionsList: { string } = table.clone(cfg.Options)
            local isMulti = cfg.Multi == true
            local requiresOne = cfg.RequiresOne == true
            local selected: string = if not isMulti then (cfg.Default or optionsList[1] or "") else ""
            local multiSet: { [string]: boolean } = {}
            local expanded = false

            if isMulti then
                if type(cfg.Default) == "table" then
                    for _, opt in ipairs(cfg.Default) do
                        if table.find(optionsList, opt) then
                            multiSet[opt] = true
                        end
                    end
                elseif type(cfg.Default) == "string" and table.find(optionsList, cfg.Default) then
                    multiSet[cfg.Default] = true
                end
            end

            local function getMultiArray(): { string }
                local out = {}
                for _, opt in ipairs(optionsList) do
                    if multiSet[opt] then
                        table.insert(out, opt)
                    end
                end
                return out
            end

            local function getTriggerText(): string
                if not isMulti then
                    return selected
                end
                local arr = getMultiArray()
                if #arr == 0 then
                    return "none"
                end
                return table.concat(arr, ", ")
            end

            local wrap = create("Frame", {
                Name = "Dropdown_" .. cfg.Name,
                Size = UDim2.new(1, 0, 0, 44),
                BackgroundTransparency = 1,
                ClipsDescendants = true,
                LayoutOrder = nextOrder(),
                ZIndex = zBase,
                Parent = box,
            })

            local ddTitle = create("TextLabel", {
                Size = UDim2.new(1, 0, 0, 14),
                BackgroundTransparency = 1,
                Font = Theme.FontRegular,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextColor3 = Theme.Text,
                TextTransparency = 0.28,
                Text = cfg.Name,
                ZIndex = zBase + 1,
                Parent = wrap,
            })

            local trigger = create("TextButton", {
                Position = UDim2.fromOffset(0, 18),
                Size = UDim2.new(1, 0, 0, 26),
                BackgroundColor3 = Theme.FieldBg,
                BackgroundTransparency = 0.22,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Text = "",
                ZIndex = zBase + 1,
                Parent = wrap,
            }, {
                create("UICorner", { CornerRadius = UDim.new(0, 5) }),
            })

            local triggerBorder = addGlassBorder(trigger, 0.84)

            local selectedLabel = create("TextLabel", {
                Position = UDim2.fromOffset(9, 0),
                Size = UDim2.new(1, -28, 1, 0),
                BackgroundTransparency = 1,
                Font = Theme.FontRegular,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextColor3 = Theme.Text,
                TextTransparency = 0.06,
                Text = getTriggerText(),
                ZIndex = zBase + 2,
                Parent = trigger,
            })

            local arrowIcon = create("Frame", {
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -9, 0.5, 0),
                Size = UDim2.fromOffset(10, 10),
                BackgroundTransparency = 1,
                ZIndex = zBase + 2,
                Parent = trigger,
            }, {
                create("Frame", {
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.new(0.32, 0, 0.54, 0),
                    Size = UDim2.fromOffset(5, 1.2),
                    Rotation = 42,
                    BackgroundColor3 = Theme.IcePale,
                    BackgroundTransparency = 0.25,
                    BorderSizePixel = 0,
                    ZIndex = zBase + 3,
                }),
                create("Frame", {
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.new(0.68, 0, 0.54, 0),
                    Size = UDim2.fromOffset(5, 1.2),
                    Rotation = -42,
                    BackgroundColor3 = Theme.IcePale,
                    BackgroundTransparency = 0.25,
                    BorderSizePixel = 0,
                    ZIndex = zBase + 3,
                }),
            })

            local menu = create("ScrollingFrame", {
                Position = UDim2.fromOffset(0, 48),
                Size = UDim2.new(1, 0, 0, 0),
                BackgroundColor3 = Theme.FieldBg,
                BackgroundTransparency = 0.16,
                BorderSizePixel = 0,
                CanvasSize = UDim2.fromOffset(0, 0),
                ScrollBarThickness = 2,
                ScrollBarImageColor3 = Theme.IcePale,
                ScrollBarImageTransparency = 0.62,
                ZIndex = zBase + 1,
                Parent = wrap,
            }, {
                create("UICorner", { CornerRadius = UDim.new(0, 5) }),
                create("UIPadding", {
                    PaddingTop = UDim.new(0, 3),
                    PaddingBottom = UDim.new(0, 3),
                    PaddingLeft = UDim.new(0, 3),
                    PaddingRight = UDim.new(0, 3),
                }),
            })
            addGlassBorder(menu, 0.84)

            local menuLayout = create("UIListLayout", {
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 2),
                Parent = menu,
            })
            addConnection(menuLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
                menu.CanvasSize = UDim2.fromOffset(0, menuLayout.AbsoluteContentSize.Y + 6)
            end))

            local function menuH(): number
                return math.min(math.max(#optionsList, 1) * 25 + 6, 108)
            end

            local function setOpenMenu(o: boolean)
                expanded = o
                local h = menuH()
                if o then
                    tween(wrap, TweenSmooth, { Size = UDim2.new(1, 0, 0, 50 + h) })
                    tween(menu, TweenSmooth, { Size = UDim2.new(1, 0, 0, h) })
                    tween(arrowIcon, TweenFast, { Rotation = 180 })
                    tween(triggerBorder, TweenFast, { Transparency = 0.56 })
                else
                    tween(wrap, TweenSmooth, { Size = UDim2.new(1, 0, 0, 44) })
                    tween(menu, TweenSmooth, { Size = UDim2.new(1, 0, 0, 0) })
                    tween(arrowIcon, TweenFast, { Rotation = 0 })
                    tween(triggerBorder, TweenFast, { Transparency = 0.84 })
                end
                notifyLayout()
            end

            local defaultVal: any = if isMulti then { __type = "Multi", items = getMultiArray() } else selected
            local rebuildMenu: () -> ()

            local function setSingleValue(v: string, silent: boolean?)
                if #optionsList > 0 and not table.find(optionsList, v) then
                    return
                end
                selected = v
                selectedLabel.Text = v
                rebuildMenu()
                if not silent then
                    if cfg.Callback then
                        task.spawn(cfg.Callback, v)
                    end
                    if cfg.Flag then
                        onSettingChanged(cfg.Flag)
                    end
                end
            end

            local function setMultiValues(arr: { string }, silent: boolean?)
                table.clear(multiSet)
                for _, opt in ipairs(arr) do
                    if table.find(optionsList, opt) then
                        multiSet[opt] = true
                    end
                end
                if requiresOne and #getMultiArray() == 0 and optionsList[1] then
                    multiSet[optionsList[1]] = true
                end
                local snap = getMultiArray()
                selectedLabel.Text = getTriggerText()
                rebuildMenu()
                if not silent then
                    if cfg.Callback then
                        task.spawn(cfg.Callback, snap)
                    end
                    if cfg.Flag then
                        onSettingChanged(cfg.Flag)
                    end
                end
            end

            rebuildMenu = function()
                for _, c in ipairs(menu:GetChildren()) do
                    if c:IsA("TextButton") then
                        c:Destroy()
                    end
                end
                for idx, opt in ipairs(optionsList) do
                    local isSel = if isMulti then (multiSet[opt] == true) else (opt == selected)
                    local ob = create("TextButton", {
                        Size = UDim2.new(1, 0, 0, 23),
                        BackgroundColor3 = Theme.IceMid,
                        BackgroundTransparency = if isSel then 0.72 else 1,
                        BorderSizePixel = 0,
                        AutoButtonColor = false,
                        Font = if isSel then Theme.FontMedium else Theme.FontRegular,
                        TextSize = 11,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        TextColor3 = Theme.Text,
                        TextTransparency = if isSel then 0.0 else 0.36,
                        Text = if isMulti then ((if isSel then "  • " else "    ") .. opt) else ("  " .. opt),
                        LayoutOrder = idx,
                        ZIndex = zBase + 2,
                        Parent = menu,
                    }, {
                        create("UICorner", { CornerRadius = UDim.new(0, 4) }),
                    })
                    ob.MouseButton1Click:Connect(function()
                        if isMulti then
                            if multiSet[opt] then
                                if requiresOne and #getMultiArray() <= 1 then
                                    return
                                end
                                multiSet[opt] = nil
                            else
                                multiSet[opt] = true
                            end
                            local snap = getMultiArray()
                            selectedLabel.Text = getTriggerText()
                            rebuildMenu()
                            if cfg.Callback then
                                task.spawn(cfg.Callback, snap)
                            end
                            if cfg.Flag then
                                onSettingChanged(cfg.Flag)
                            end
                        else
                            setSingleValue(opt, false)
                            setOpenMenu(false)
                        end
                    end)
                end
            end

            rebuildMenu()
            addConnection(trigger.MouseButton1Click:Connect(function()
                setOpenMenu(not expanded)
            end))

            if cfg.Flag then
                if isMulti then
                    flags[cfg.Flag] = {
                        Kind = "MultiDropdown",
                        Default = defaultVal,
                        Get = function()
                            return { __type = "Multi", items = getMultiArray() }
                        end,
                        Set = function(v, silent)
                            if type(v) == "table" then
                                local list = if v.__type == "Multi" and type(v.items) == "table" then v.items else v
                                setMultiValues(list, silent)
                            end
                        end,
                    }
                else
                    flags[cfg.Flag] = {
                        Kind = "Dropdown",
                        Default = defaultVal,
                        Get = function() return selected end,
                        Set = function(v, silent)
                            if type(v) == "string" then
                                setSingleValue(v, silent)
                            end
                        end,
                    }
                end
            end

            local settingsContainer: any = nil
            local ddAPI = {
                Get = function(): any
                    return if isMulti then getMultiArray() else selected
                end,
                Set = function(_, v: any, silent: boolean?)
                    if isMulti and type(v) == "table" then
                        setMultiValues(v, silent)
                    elseif not isMulti and type(v) == "string" then
                        setSingleValue(v, silent)
                    end
                end,
                Refresh = function(_, newOpts: { string })
                    optionsList = table.clone(newOpts)
                    rebuildMenu()
                end,
                SetVisible = function(_, vis: boolean)
                    wrap.Visible = vis == true
                    if not vis and expanded then
                        setOpenMenu(false)
                    end
                    notifyLayout()
                end,
            }

            function ddAPI:AddSettings(title: string?)
                if settingsContainer then
                    return settingsContainer
                end
                ddTitle.Size = UDim2.new(1, -22, 0, 14)
                settingsContainer = attachCogTrigger(
                    wrap,
                    UDim2.new(1, 0, 0, 7),
                    Vector2.new(1, 0.5),
                    zBase + 4,
                    title or cfg.Name
                )
                return settingsContainer
            end

            return ddAPI
        end

        function groupAPI:AddLabel(text: string)
            local lbl = create("TextLabel", {
                Name = "Caption",
                Size = UDim2.new(1, 0, 0, 16),
                BackgroundTransparency = 1,
                Font = Theme.FontRegular,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = Theme.Text,
                TextTransparency = 0.44,
                Text = text,
                LayoutOrder = nextOrder(),
                ZIndex = zBase + 1,
                Parent = box,
            })
            return lbl
        end

        function groupAPI:AddCustom(height: number): (Frame, ScrollingFrame)
            local slot = create("Frame", {
                Name = "CustomSlot",
                Size = UDim2.new(1, 0, 0, height),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ClipsDescendants = false,
                LayoutOrder = nextOrder(),
                ZIndex = zBase,
                Parent = box,
            })
            return slot, column
        end

        return groupAPI
    end

    function windowAPI:CreateTab(tabName: string)
        tabOrder += 1

        local tabButton = create("TextButton", {
            Name = "Tab_" .. tabName,
            AutomaticSize = Enum.AutomaticSize.X,
            Size = UDim2.fromOffset(0, 22),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            ClipsDescendants = true,
            LayoutOrder = tabOrder,
            ZIndex = 24,
            Parent = navRow,
        }, {
            create("UICorner", { CornerRadius = UDim.new(0, 4) }),
            create("UIPadding", {
                PaddingLeft = UDim.new(0, 11),
                PaddingRight = UDim.new(0, 11),
            }),
        })

        local activeBg = create("Frame", {
            Name = "ActiveSegment",
            Position = UDim2.fromOffset(-11, 0),
            Size = UDim2.new(1, 22, 1, 0),
            BackgroundColor3 = Theme.IceDeep,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 24,
            Parent = tabButton,
        }, {
            create("UICorner", { CornerRadius = UDim.new(0, 4) }),
            create("UIGradient", {
                Rotation = 90,
                Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0.0, Theme.IceMid),
                    ColorSequenceKeypoint.new(0.6, Theme.IceDeep),
                    ColorSequenceKeypoint.new(1.0, Theme.ControlTop),
                }),
            }),
        })

        local tabStroke = addGlassBorder(tabButton, 1)

        local tabLabel = create("TextLabel", {
            Name = "Label",
            AutomaticSize = Enum.AutomaticSize.X,
            Size = UDim2.new(0, 0, 1, 0),
            BackgroundTransparency = 1,
            Font = Theme.FontMedium,
            TextSize = 11,
            TextColor3 = Theme.Text,
            TextTransparency = 0.46,
            Text = tabName,
            ZIndex = 26,
            Parent = tabButton,
        })

        local page = create("Frame", {
            Name = "Page_" .. tabName,
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Visible = false,
            ZIndex = 17,
            Parent = contentStage,
        }, {
            create("UIPadding", {
                PaddingTop = UDim.new(0, 14),
                PaddingBottom = UDim.new(0, 14),
                PaddingLeft = UDim.new(0, 14),
                PaddingRight = UDim.new(0, 14),
            }),
        })

        local function createColumn(name: string, pos: UDim2): (ScrollingFrame, UIListLayout)
            local col = create("ScrollingFrame", {
                Name = name,
                Position = pos,
                Size = UDim2.new(0.5, -6, 1, 0),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                CanvasSize = UDim2.fromOffset(0, 0),
                ScrollBarThickness = 2,
                ScrollBarImageColor3 = Theme.IcePale,
                ScrollBarImageTransparency = 0.68,
                TopImage = "rbxasset://textures/ui/Scroll/scroll-middle.png",
                BottomImage = "rbxasset://textures/ui/Scroll/scroll-middle.png",
                ClipsDescendants = true,
                ZIndex = 17,
                Parent = page,
            })

            local layout = create("UIListLayout", {
                SortOrder = Enum.SortOrder.LayoutOrder,
                Padding = UDim.new(0, 12),
                Parent = col,
            })

            local function syncCol()
                local scale = math.max(windowScale.Scale, 0.05)
                local contentH = layout.AbsoluteContentSize.Y / scale
                if contentH <= 4 then
                    col.CanvasSize = UDim2.fromOffset(0, 0)
                    return
                end

                local viewH = col.AbsoluteSize.Y / scale
                if viewH <= 1 then
                    viewH = 294
                end

                local lastKeep = 44
                local bestBoxOrder = -math.huge
                local lastBox: GuiObject? = nil
                for _, child in ipairs(col:GetChildren()) do
                    if child:IsA("GuiObject") and child.Visible and child.LayoutOrder >= bestBoxOrder then
                        bestBoxOrder = child.LayoutOrder
                        lastBox = child
                    end
                end
                if lastBox then
                    local bestItemOrder = -math.huge
                    local lastItem: GuiObject? = nil
                    for _, item in ipairs(lastBox:GetChildren()) do
                        if item:IsA("GuiObject") and item.Visible and item.LayoutOrder >= bestItemOrder then
                            bestItemOrder = item.LayoutOrder
                            lastItem = item
                        end
                    end
                    if lastItem then
                        local itemH = lastItem.AbsoluteSize.Y / scale
                        if itemH >= 16 and itemH <= 140 then
                            lastKeep = itemH + 14
                        end
                    end
                end

                local tail = math.max(18, viewH - lastKeep)
                col.CanvasSize = UDim2.fromOffset(0, math.ceil(contentH + tail))
            end
            addConnection(layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(syncCol))
            addConnection(col:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncCol))
            addConnection(windowScale:GetPropertyChangedSignal("Scale"):Connect(syncCol))
            task.defer(syncCol)

            return col, layout
        end

        local leftColumn = createColumn("LeftColumn", UDim2.fromScale(0, 0))
        local rightColumn = createColumn("RightColumn", UDim2.new(0.5, 6, 0, 0))

        local record: TabRecord = {
            Name = tabName,
            Button = tabButton,
            ActiveBg = activeBg,
            Stroke = tabStroke,
            Label = tabLabel,
            Page = page,
        }
        table.insert(tabs, record)

        addConnection(tabButton.MouseEnter:Connect(function()
            if state.ActiveTabName ~= tabName then
                tween(tabLabel, TweenMicro, { TextTransparency = 0.16 })
                tween(activeBg, TweenMicro, { BackgroundTransparency = 0.72 })
            end
        end))
        addConnection(tabButton.MouseLeave:Connect(function()
            if state.ActiveTabName ~= tabName then
                tween(tabLabel, TweenMicro, { TextTransparency = 0.46 })
                tween(activeBg, TweenMicro, { BackgroundTransparency = 1 })
            end
        end))
        addConnection(tabButton.MouseButton1Click:Connect(function()
            selectTab(tabName, false)
        end))

        if #tabs == 1 then
            selectTab(tabName, true)
        end

        local leftOrder = 0
        local rightOrder = 0

        local function buildGroupbox(column: ScrollingFrame, orderVal: number, groupTitle: string)
            local box = create("Frame", {
                Name = "Group_" .. groupTitle,
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = Theme.GroupTop,
                BackgroundTransparency = 0.30,
                BorderSizePixel = 0,
                ClipsDescendants = false,
                LayoutOrder = orderVal,
                ZIndex = 18,
                Parent = column,
            }, {
                create("UICorner", { CornerRadius = UDim.new(0, 7) }),
                create("UIGradient", {
                    Rotation = 160,
                    Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0.0, Theme.GroupTop),
                        ColorSequenceKeypoint.new(1.0, Theme.GroupBottom),
                    }),
                }),
                create("UIPadding", {
                    PaddingTop = UDim.new(0, 10),
                    PaddingBottom = UDim.new(0, 12),
                    PaddingLeft = UDim.new(0, 12),
                    PaddingRight = UDim.new(0, 12),
                }),
                create("UIListLayout", {
                    SortOrder = Enum.SortOrder.LayoutOrder,
                    Padding = UDim.new(0, 10),
                }),
            })

            addGlassBorder(box, 0.84)

            create("Frame", {
                Name = "GroupHeader",
                Size = UDim2.new(1, 0, 0, 19),
                BackgroundTransparency = 1,
                LayoutOrder = 0,
                ZIndex = 19,
                Parent = box,
            }, {
                create("Frame", {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 0, 0, 7),
                    Size = UDim2.fromOffset(2, 9),
                    BackgroundColor3 = Theme.IcePale,
                    BackgroundTransparency = 0.25,
                    BorderSizePixel = 0,
                    ZIndex = 20,
                }),
                create("TextLabel", {
                    Position = UDim2.fromOffset(8, 0),
                    Size = UDim2.new(1, -8, 0, 14),
                    BackgroundTransparency = 1,
                    Font = Theme.FontMedium,
                    TextSize = 11,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextColor3 = Theme.Text,
                    TextTransparency = 0.22,
                    Text = groupTitle,
                    ZIndex = 20,
                }),
                create("Frame", {
                    AnchorPoint = Vector2.new(0, 1),
                    Position = UDim2.fromScale(0, 1),
                    Size = UDim2.new(1, 0, 0, 1),
                    BackgroundColor3 = Theme.IcePale,
                    BackgroundTransparency = 0.88,
                    BorderSizePixel = 0,
                    ZIndex = 20,
                }, {
                    create("UIGradient", {
                        Transparency = NumberSequence.new({
                            NumberSequenceKeypoint.new(0.0, 0.15),
                            NumberSequenceKeypoint.new(0.75, 0.45),
                            NumberSequenceKeypoint.new(1.0, 1.0),
                        }),
                    }),
                }),
            })

            return attachControls(box, column, 19, nil)
        end

        local tabAPI = {}
        function tabAPI:AddLeftGroupbox(title: string)
            leftOrder += 1
            return buildGroupbox(leftColumn, leftOrder, title)
        end
        function tabAPI:AddRightGroupbox(title: string)
            rightOrder += 1
            return buildGroupbox(rightColumn, rightOrder, title)
        end

        return tabAPI
    end

    return windowAPI
end

local Window = FrostCC.CreateWindow({
    Title = "frost.cc",
    ConfigFolder = "frost.cc_configs",
    ToggleKey = Enum.KeyCode.RightControl,
    GuiName = "frost.cc_UI",
})

local TabMain = Window:CreateTab("Main")

local leftGroup = TabMain:AddLeftGroupbox("Main")

local mainToggle = leftGroup:AddToggle({
    Name = "Toggle",
    Flag = "UI_Toggle",
    Default = false,
})
mainToggle:AddKeybind({
    Name = "Toggle",
    Flag = "UI_ToggleBind",
    Default = Enum.KeyCode.E,
    Mode = "Toggle",
})
mainToggle:AddColorPicker({
    Name = "Color",
    Flag = "UI_ToggleColor",
    Default = Color3.fromRGB(168, 198, 224),
})
local toggleSettings = mainToggle:AddSettings("Settings")
toggleSettings:AddToggle({
    Name = "Sub Toggle",
    Flag = "UI_SubToggle",
    Default = false,
})
toggleSettings:AddSlider({
    Name = "Sub Slider",
    Flag = "UI_SubSlider",
    Min = 0,
    Max = 100,
    Step = 1,
    Default = 50,
    Suffix = "%",
})

leftGroup:AddSlider({
    Name = "Slider",
    Flag = "UI_Slider",
    Min = 0,
    Max = 100,
    Step = 1,
    Default = 50,
    Suffix = "%",
})

leftGroup:AddSlider({
    Name = "Inline Slider",
    Flag = "UI_InlineSlider",
    Min = 0,
    Max = 1,
    Step = 0.001,
    Default = 0,
    MinText = "auto",
    JujuStyle = true,
})

leftGroup:AddDropdown({
    Name = "Dropdown",
    Flag = "UI_Dropdown",
    Options = { "Option 1", "Option 2", "Option 3" },
    Default = "Option 1",
})

leftGroup:AddDropdown({
    Name = "Multi Dropdown",
    Flag = "UI_MultiDropdown",
    Options = { "Option 1", "Option 2", "Option 3" },
    Default = { "Option 1" },
    Multi = true,
})

local rightGroup = TabMain:AddRightGroupbox("Controls")

rightGroup:AddColorPickerRow({
    Name = "Color Picker",
    Flag = "UI_ColorRow",
    Default = Color3.fromRGB(92, 134, 174),
})

rightGroup:AddKeybind({
    Name = "Keybind",
    Flag = "UI_Keybind",
    Default = Enum.KeyCode.Q,
    Mode = "Toggle",
})

rightGroup:AddInput({
    Name = "Input",
    Flag = "UI_Input",
    Placeholder = "Type here...",
    Default = "",
})

rightGroup:AddButton({
    Name = "Button",
    Callback = function()
        Window:Notify("frost.cc", "Notification", 2.4)
    end,
})

rightGroup:AddList({
    Name = "List",
    Height = 76,
    Options = { "Item 1", "Item 2", "Item 3" },
})

rightGroup:AddLabel("Label")
