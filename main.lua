--warning, this script is vibecoded, yk AI
--if issues just tell them to me, otherwise this wont really  get regular updates
--[[
    Roblox Luau CE v0.1.0 (Beta)
    
    https://github.com/Dramorm/roblox-luau-CE
    
    Features:
    - Complete CE scan mode set (Exact, Between, Unknown, Increased, etc.)
    - Scan Scopes: All, Tables, Upvalues, Instances
    - Depth Levels for Tables (1 = Flat, 2 = Nested, 3 = Deep)
    - Live value tracking with red flash on change
    - Right-click context menu (Edit, Copy Path, Dump, Freeze)
    - Memory-safe iteration (yields automatically to prevent crashes)

    Hotkeys: F1 focus / F2 first / F3 next / F4 freeze / F5 print / END unload
]]

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer      = Players.LocalPlayer
local PlayerGui        = LocalPlayer:WaitForChild("PlayerGui")

local function envGet(name)
    for _, g in ipairs({ function() return getfenv()[name] end,
                         function() return getgenv()[name] end,
                         function() return _G[name] end }) do
        local ok, v = pcall(g)
        if ok and v ~= nil then return v end
    end
end
local getgc        = envGet("getgc")
local writefile    = envGet("writefile")
local setclipboard = envGet("setclipboard")

if not getgc then
    local g = Instance.new("ScreenGui"); g.IgnoreGuiInset = true; g.Parent = PlayerGui
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(0, 480, 0, 80); l.Position = UDim2.new(0.5, -240, 0.5, -40)
    l.BackgroundColor3 = Color3.fromRGB(30, 30, 30); l.TextColor3 = Color3.fromRGB(255, 100, 100)
    l.Font = Enum.Font.Code; l.TextSize = 14; l.Text = "[Luau CE] getgc() unavailable."
    l.Parent = g
    return
end

-- ============================================================
-- MODERN PALETTE (Zinc Theme)
-- ============================================================

local C = {
    window    = Color3.fromRGB(24, 24, 27),    -- Zinc 900
    group     = Color3.fromRGB(39, 39, 42),    -- Zinc 800
    input     = Color3.fromRGB(18, 18, 20),    -- Zinc 950
    border    = Color3.fromRGB(63, 63, 70),    -- Zinc 700
    text      = Color3.fromRGB(244, 244, 245), -- Zinc 100
    dim       = Color3.fromRGB(161, 161, 170), -- Zinc 400
    btn       = Color3.fromRGB(63, 63, 70),    -- Zinc 700
    btnHover  = Color3.fromRGB(82, 82, 91),    -- Zinc 600
    accent    = Color3.fromRGB(59, 130, 246),  -- Blue 500
    accentHov = Color3.fromRGB(96, 165, 250),  -- Blue 400
    red       = Color3.fromRGB(239, 68, 68),   -- Red 500
    redHov    = Color3.fromRGB(248, 113, 113), -- Red 400
    green     = Color3.fromRGB(34, 197, 94),   -- Green 500
    greenHov  = Color3.fromRGB(74, 222, 128),  -- Green 400
    rowA      = Color3.fromRGB(39, 39, 42),    -- Zinc 800
    rowB      = Color3.fromRGB(30, 30, 33),    -- Zinc 850 (custom)
    selected  = Color3.fromRGB(30, 58, 138),   -- Blue 900
    changedTx = Color3.fromRGB(248, 113, 113), -- Red 400
    changedBg = Color3.fromRGB(69, 10, 10),    -- Red 950 (custom)
    frozen    = Color3.fromRGB(74, 222, 128),  -- Green 400
    header    = Color3.fromRGB(30, 30, 33),
}

-- ============================================================
-- HELPERS & TYPES
-- ============================================================

local function parseBool(s)
    s = string.lower(tostring(s))
    if s == "true" or s == "1" then return true end
    if s == "false" or s == "0" then return false end
    return nil
end

local TYPES = {
    all    = { key="all",    label="All",             fmt=function(v) return tostring(v) end },
    bool   = { key="bool",   label="Bool",            fmt=function(v) return tostring(v) end },
    int    = { key="int",    label="Int",             fmt=function(v) return string.format("%d", v) end },
    float  = { key="float",  label="Float",           fmt=function(v) return string.format("%.6g", v) end },
    string = { key="string", label="String",          fmt=function(v) return v end },
}
local TYPE_LIST = { TYPES.all, TYPES.bool, TYPES.int, TYPES.float, TYPES.string }

local SCOPES = {
    { key="all",       label="All (Slow)" },
    { key="tables",    label="Tables" },
    { key="upvalues",  label="Upvalues" },
    { key="instances", label="Instances" },
}
local SCOPE_LIST = { SCOPES[1], SCOPES[2], SCOPES[3], SCOPES[4] }

local LEVELS = {
    { key="1", label="Lvl 1 (Flat)" },
    { key="2", label="Lvl 2 (Tables)" },
    { key="3", label="Lvl 3 (Deep)" },
}
local LEVEL_LIST = { LEVELS[1], LEVELS[2], LEVELS[3] }

local function typeAccepts(key, v)
    local t = type(v)
    if key == "all" then return t == "number" or t == "string" or t == "boolean" end
    if key == "bool" then return t == "boolean" end
    if key == "int" then return t == "number" and math.floor(v) == v end
    if key == "float" then return t == "number" end
    if key == "string" then return t == "string" end
    return false
end

local MODES = {
    exact        = { key="exact",        label="Exact Value",           needValue=true,  needValue2=false, phase="both" },
    bigger       = { key="bigger",       label="Bigger than...",        needValue=true,  needValue2=false, phase="both",  numericOnly=true },
    smaller      = { key="smaller",      label="Smaller than...",       needValue=true,  needValue2=false, phase="both",  numericOnly=true },
    between      = { key="between",      label="Value between...",      needValue=true,  needValue2=true,  phase="both",  numericOnly=true },
    unknown      = { key="unknown",      label="Unknown initial value", needValue=false, needValue2=false, phase="first" },
    increased    = { key="increased",    label="Increased value",       needValue=false, needValue2=false, phase="next",  numericOnly=true },
    increased_by = { key="increased_by", label="Increased value by...", needValue=true,  needValue2=false, phase="next",  numericOnly=true },
    decreased    = { key="decreased",    label="Decreased value",       needValue=false, needValue2=false, phase="next",  numericOnly=true },
    decreased_by = { key="decreased_by", label="Decreased value by...", needValue=true,  needValue2=false, phase="next",  numericOnly=true },
    changed      = { key="changed",      label="Changed value",         needValue=false, needValue2=false, phase="next" },
    unchanged    = { key="unchanged",    label="Unchanged value",       needValue=false, needValue2=false, phase="next" },
    same         = { key="same",         label="Same value",            needValue=true,  needValue2=false, phase="next" },
}
local MODE_LIST = { MODES.exact, MODES.bigger, MODES.smaller, MODES.between,
                    MODES.unknown, MODES.increased, MODES.increased_by,
                    MODES.decreased, MODES.decreased_by, MODES.changed,
                    MODES.unchanged, MODES.same }

local function matchExact(v, target, valueKey)
    if valueKey == "all" then
        local t = type(v)
        if t == "number" then local n = tonumber(target); return n ~= nil and v == n end
        if t == "string" then return v == target end
        if t == "boolean" then local b = parseBool(target); return b ~= nil and v == b end
        return false
    end
    if valueKey == "bool" then local b = parseBool(target); return b ~= nil and v == b end
    if valueKey == "int" then local n = tonumber(target); return n ~= nil and v == math.floor(n) end
    if valueKey == "float" then
        local n = tonumber(target)
        return n ~= nil and math.abs(v - n) < 1e-6 * math.max(1, math.abs(n))
    end
    if valueKey == "string" then return v == target end
    return false
end

local function matchCriteria(v, modeKey, valueKey, target, target2, last)
    if not typeAccepts(valueKey, v) then return false end
    local M = MODES[modeKey]
    if M.numericOnly and type(v) ~= "number" then return false end

    if modeKey == "exact" or modeKey == "same" then return matchExact(v, target, valueKey) end
    if modeKey == "bigger" then local n = tonumber(target); return n ~= nil and v > n end
    if modeKey == "smaller" then local n = tonumber(target); return n ~= nil and v < n end
    if modeKey == "between" then
        local a, b = tonumber(target), tonumber(target2)
        if not a or not b then return false end
        local lo, hi = math.min(a, b), math.max(a, b)
        return v >= lo and v <= hi
    end
    if modeKey == "unknown" then return true end
    if modeKey == "increased" then return type(last) == "number" and v > last end
    if modeKey == "increased_by" then
        local n = tonumber(target); return n ~= nil and type(last) == "number" and v >= last + n
    end
    if modeKey == "decreased" then return type(last) == "number" and v < last end
    if modeKey == "decreased_by" then
        local n = tonumber(target); return n ~= nil and type(last) == "number" and v <= last - n
    end
    if modeKey == "changed" then return v ~= last end
    if modeKey == "unchanged" then return v == last end
    return false
end

-- ============================================================
-- HANDLES
-- ============================================================

local handleSeq = 0
local function nextId() handleSeq = handleSeq + 1; return handleSeq end

local function makeTableHandle(container, key, path, display)
    return { id=nextId(), kind="table", path=path, display=display,
        get=function() return container[key] end,
        set=function(v) container[key] = v end }
end

local function makeUpvalueHandle(fn, idx, name, path, display)
    return { id=nextId(), kind="upvalue", path=path, display=display,
        get=function() local ok,_,v = pcall(debug.getupvalue, fn, idx); return ok and v or nil end,
        set=function(v) pcall(debug.setupvalue, fn, idx, v) end }
end

local function makeInstanceHandle(inst, key, isAttr, path, display)
    if isAttr then
        return { id=nextId(), kind="attribute", path=path, display=display,
            get=function() return inst:GetAttribute(key) end,
            set=function(v) pcall(function() inst:SetAttribute(key, v) end) end }
    end
    return { id=nextId(), kind="property", path=path, display=display,
        get=function() local ok, v = pcall(function() return inst[key] end); return ok and v or nil end,
        set=function(v) pcall(function() inst[key] = v end) end }
end

-- ============================================================
-- SCANNER STATE
-- ============================================================

local Scan = {
    results = {}, previous = nil, history = {},
    valueKey = "all", modeKey = "exact", levelKey = "1", scopeKey = "all",
    target = nil, target2 = nil, running = false,
}

local NUMERIC_PROPS = {
    "WalkSpeed","JumpPower","JumpHeight","Health","MaxHealth",
    "Transparency","Reflectance","Brightness","Value","FOV",
    "Volume","PlaybackSpeed","Gravity","TimePosition",
    "CameraMaxZoomDistance","CameraMinZoomDistance","FieldOfView",
}

local function doFirstScan(onProgress)
    Scan.results = {}
    local count = 0
    local matches = 0
    local lastYield = os.clock()
    local gcList = getgc(true)
    local maxLevel = tonumber(Scan.levelKey) or 1
    local scope = Scan.scopeKey

    local function tick()
        count = count + 1
        if os.clock() - lastYield > 0.1 then
            task.wait()
            lastYield = os.clock()
            if onProgress then onProgress(count, matches) end
        end
    end

    -- 1. Tables
    if scope == "all" or scope == "tables" then
        for _, obj in ipairs(gcList) do
            if type(obj) == "table" then
                local addr = tostring(obj)
                for k, v in pairs(obj) do
                    tick()
                    if type(v) == "number" or type(v) == "string" or type(v) == "boolean" then
                        if matchCriteria(v, Scan.modeKey, Scan.valueKey, Scan.target, Scan.target2, nil) then
                            local h = makeTableHandle(obj, k, addr .. "." .. tostring(k), addr .. "." .. tostring(k))
                            h.matchedType = type(v); h._last = v; h._display = v; h._changeTime = 0
                            table.insert(Scan.results, h); matches = matches + 1
                        end
                    elseif type(v) == "table" and maxLevel >= 2 then
                        for k2, v2 in pairs(v) do
                            tick()
                            if type(v2) == "number" or type(v2) == "string" or type(v2) == "boolean" then
                                if matchCriteria(v2, Scan.modeKey, Scan.valueKey, Scan.target, Scan.target2, nil) then
                                    local h = makeTableHandle(v, k2, addr .. "." .. tostring(k) .. "." .. tostring(k2), addr .. "." .. tostring(k) .. "." .. tostring(k2))
                                    h.matchedType = type(v2); h._last = v2; h._display = v2; h._changeTime = 0
                                    table.insert(Scan.results, h); matches = matches + 1
                                end
                            elseif type(v2) == "table" and maxLevel >= 3 then
                                for k3, v3 in pairs(v2) do
                                    tick()
                                    if type(v3) == "number" or type(v3) == "string" or type(v3) == "boolean" then
                                        if matchCriteria(v3, Scan.modeKey, Scan.valueKey, Scan.target, Scan.target2, nil) then
                                            local h = makeTableHandle(v2, k3, addr .. "." .. tostring(k) .. "." .. tostring(k2) .. "." .. tostring(k3), addr .. "." .. tostring(k) .. "." .. tostring(k2) .. "." .. tostring(k3))
                                            h.matchedType = type(v3); h._last = v3; h._display = v3; h._changeTime = 0
                                            table.insert(Scan.results, h); matches = matches + 1
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- 2. Upvalues
    if scope == "all" or scope == "upvalues" then
        for i, obj in ipairs(gcList) do
            if type(obj) == "function" then
                local addr = tostring(obj)
                for idx = 1, 32 do
                    local ok, name, v = pcall(debug.getupvalue, obj, idx)
                    if not ok or not name then break end
                    local tv = type(v)
                    if tv == "number" or tv == "string" or tv == "boolean" then
                        if matchCriteria(v, Scan.modeKey, Scan.valueKey, Scan.target, Scan.target2, nil) then
                            local h = makeUpvalueHandle(obj, idx, name, addr .. "." .. name, addr .. "." .. name)
                            h.matchedType = tv; h._last = v; h._display = v; h._changeTime = 0
                            table.insert(Scan.results, h); matches = matches + 1
                        end
                    end
                end
            end
            tick()
        end
    end

    -- 3. Instances
    if scope == "all" or scope == "instances" then
        local descendants = game:GetDescendants()
        for i, inst in ipairs(descendants) do
            local fullName = "Unknown"
            pcall(function() fullName = inst:GetFullName() end)

            for _, prop in ipairs(NUMERIC_PROPS) do
                local ok, v = pcall(function() return inst[prop] end)
                if ok and v ~= nil then
                    local tv = type(v)
                    if tv == "number" or tv == "string" or tv == "boolean" then
                        if matchCriteria(v, Scan.modeKey, Scan.valueKey, Scan.target, Scan.target2, nil) then
                            local h = makeInstanceHandle(inst, prop, false, fullName .. "." .. prop, fullName .. "." .. prop)
                            h.matchedType = tv; h._last = v; h._display = v; h._changeTime = 0
                            table.insert(Scan.results, h); matches = matches + 1
                        end
                    end
                end
            end
            local okA, attrs = pcall(function() return inst:GetAttributes() end)
            if okA and attrs then
                for name, v in pairs(attrs) do
                    local tv = type(v)
                    if tv == "number" or tv == "string" or tv == "boolean" then
                        if matchCriteria(v, Scan.modeKey, Scan.valueKey, Scan.target, Scan.target2, nil) then
                            local h = makeInstanceHandle(inst, name, true, fullName .. ":" .. name, fullName .. ":" .. name)
                            h.matchedType = tv; h._last = v; h._display = v; h._changeTime = 0
                            table.insert(Scan.results, h); matches = matches + 1
                        end
                    end
                end
            end
            if i % 100 == 0 then tick() end
        end
    end

    Scan.history = { #Scan.results }
    return Scan.results
end

local function doNextScan()
    local survivors = {}
    for _, h in ipairs(Scan.results) do
        local ok, v = pcall(h.get)
        if ok and v ~= nil and matchCriteria(v, Scan.modeKey, Scan.valueKey, Scan.target, Scan.target2, h._last) then
            h._last = v
            table.insert(survivors, h)
        end
    end
    Scan.previous = Scan.results
    Scan.results = survivors
    table.insert(Scan.history, #survivors)
    return survivors
end

-- ============================================================
-- UI HELPERS
-- ============================================================

local function make(class, props, children)
    local inst = Instance.new(class)
    for k, v in pairs(props or {}) do inst[k] = v end
    for _, c in ipairs(children or {}) do c.Parent = inst end
    return inst
end

local function corner(p, r) return make("UICorner", { CornerRadius = UDim.new(0, r or 4), Parent = p }) end
local function stroke(p, c, t) return make("UIStroke", { Color = c or C.border, Thickness = t or 1, Parent = p }) end

local function label(text, size, pos, parent, opts)
    opts = opts or {}
    return make("TextLabel", {
        Text = text, Size = size, Position = pos, BackgroundTransparency = 1,
        TextColor3 = opts.color or C.text, Font = Enum.Font.Code, TextSize = opts.size or 13,
        TextXAlignment = opts.align or Enum.TextXAlignment.Left, Parent = parent,
    })
end

local function button(text, size, pos, parent, color, onClick)
    local base = color or C.btn
    local b = make("TextButton", {
        Text = text, Size = size, Position = pos, BackgroundColor3 = base,
        TextColor3 = C.text, Font = Enum.Font.Code, TextSize = 13,
        BorderSizePixel = 0, AutoButtonColor = false, Parent = parent,
    })
    corner(b, 3); stroke(b, C.border, 1)
    b.MouseEnter:Connect(function()
        if base == C.accent then b.BackgroundColor3 = C.accentHov
        elseif base == C.red then b.BackgroundColor3 = C.redHov
        elseif base == C.green then b.BackgroundColor3 = C.greenHov
        else b.BackgroundColor3 = C.btnHover end
    end)
    b.MouseLeave:Connect(function() b.BackgroundColor3 = base end)
    if onClick then b.MouseButton1Click:Connect(onClick) end
    return b
end

local function inputBox(placeholder, size, pos, parent)
    local tb = make("TextBox", {
        Text = "", Size = size, Position = pos, BackgroundColor3 = C.input,
        TextColor3 = C.text, PlaceholderColor3 = C.dim, PlaceholderText = placeholder or "",
        Font = Enum.Font.Code, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false, BorderSizePixel = 0, Parent = parent,
    })
    corner(tb, 3); stroke(tb, C.border, 1)
    make("UIPadding", { PaddingLeft = UDim.new(0, 6), Parent = tb })
    return tb
end

local function makeDropdown(parent, options, defaultKey, onChange, width)
    local height = 24
    local currentKey = defaultKey
    local optionMap = {}
    for _, o in ipairs(options) do optionMap[o.key] = o end

    local frame = make("TextButton", {
        Size = UDim2.new(0, width, 0, height), BackgroundColor3 = C.input,
        Text = "", AutoButtonColor = false, BorderSizePixel = 0, Parent = parent,
    })
    corner(frame, 3); stroke(frame, C.border, 1)

    local lbl = make("TextLabel", {
        Size = UDim2.new(1, -26, 1, 0), Position = UDim2.new(0, 6, 0, 0),
        BackgroundTransparency = 1, Text = optionMap[currentKey].label,
        TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.text,
        Font = Enum.Font.Code, TextSize = 13, Parent = frame,
    })
    make("TextLabel", {
        Size = UDim2.new(0, 20, 1, 0), Position = UDim2.new(1, -22, 0, 0),
        BackgroundTransparency = 1, Text = "v", TextColor3 = C.dim,
        Font = Enum.Font.Code, TextSize = 11, Parent = frame,
    })

    local popup = nil
    local function close() if popup then popup:Destroy(); popup = nil end end
    local function open()
        close()
        popup = make("Frame", {
            Size = UDim2.new(0, width, 0, height * #options), Position = UDim2.new(0, 0, 1, 2),
            BackgroundColor3 = C.group, BorderSizePixel = 0, ZIndex = 300, Parent = frame,
        })
        corner(popup, 3); stroke(popup, C.border, 1)
        for i, o in ipairs(options) do
            local item = make("TextButton", {
                Size = UDim2.new(1, 0, 0, height), Position = UDim2.new(0, 0, 0, (i-1)*height),
                BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
                ZIndex = 301, Parent = popup,
            })
            make("TextLabel", {
                Size = UDim2.new(1, -8, 1, 0), Position = UDim2.new(0, 6, 0, 0),
                BackgroundTransparency = 1, Text = o.label, TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = C.text, Font = Enum.Font.Code, TextSize = 13, ZIndex = 302, Parent = item,
            })
            item.MouseEnter:Connect(function() item.BackgroundTransparency = 0.85 end)
            item.MouseLeave:Connect(function() item.BackgroundTransparency = 1 end)
            item.MouseButton1Click:Connect(function()
                currentKey = o.key; lbl.Text = o.label; close()
                if onChange then onChange(o.key) end
            end)
        end
    end
    frame.MouseButton1Click:Connect(function() if popup then close() else open() end end)
    return { frame = frame, get = function() return currentKey end, set = function(k) currentKey = k; lbl.Text = optionMap[k].label end }
end

local function makeGroupBox(parent, title, size, pos)
    local g = make("Frame", { Size = size, Position = pos, BackgroundColor3 = C.group, BorderSizePixel = 0, Parent = parent })
    corner(g, 6); stroke(g, C.border, 1)
    make("TextLabel", {
        Size = UDim2.new(0, #title * 8 + 16, 0, 16), Position = UDim2.new(0, 10, 0, -8),
        BackgroundColor3 = C.group, Text = "  " .. title .. "  ", TextColor3 = C.dim,
        Font = Enum.Font.Code, TextSize = 11, BorderSizePixel = 0, Parent = g,
    })
    return g
end

-- ============================================================
-- ROOT UI
-- ============================================================

local gui = make("ScreenGui", { Name = "LuauCE", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 999, Parent = PlayerGui })

local root = make("Frame", {
    Size = UDim2.new(0, 840, 0, 680), Position = UDim2.new(0.5, -420, 0.5, -340),
    BackgroundColor3 = C.window, BorderSizePixel = 0, Parent = gui,
})
corner(root, 8); stroke(root, C.border, 1)

local titleBar = make("Frame", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = C.group, BorderSizePixel = 0, Parent = root })
corner(titleBar, 8)
make("Frame", { Size = UDim2.new(1, 0, 0, 8), Position = UDim2.new(0, 0, 1, -8), BackgroundColor3 = C.group, BorderSizePixel = 0, Parent = titleBar })

label(" Roblox Luau CE v0.1.0 (Beta)", UDim2.new(1, -300, 1, 0), UDim2.new(0, 10, 0, 0), titleBar, { size = 13, color = C.text })

local urlBtn = make("TextButton", {
    Size = UDim2.new(0, 240, 1, 0), Position = UDim2.new(1, -280, 0, 0),
    BackgroundTransparency = 1, Text = "love from github.com/Dramorm/roblox-luau-CE",
    TextColor3 = C.dim, Font = Enum.Font.Code, TextSize = 11,
    TextXAlignment = Enum.TextXAlignment.Right, Parent = titleBar,
})
urlBtn.MouseEnter:Connect(function() urlBtn.TextColor3 = C.text end)
urlBtn.MouseLeave:Connect(function() urlBtn.TextColor3 = C.dim end)
urlBtn.MouseButton1Click:Connect(function()
    if setclipboard then 
        setclipboard("https://github.com/Dramorm/roblox-luau-CE")
        log("Copied GitHub link to clipboard! Check for updates.", C.green)
    end
end)

local closeBtn = make("TextButton", {
    Text = "X", Size = UDim2.new(0, 26, 0, 20), Position = UDim2.new(1, -32, 0, 6),
    BackgroundColor3 = C.btn, TextColor3 = C.text, Font = Enum.Font.Code,
    TextSize = 13, BorderSizePixel = 0, AutoButtonColor = false, Parent = titleBar,
})
corner(closeBtn, 4); stroke(closeBtn, C.border, 1)

local dragging, dragStart, startPos
titleBar.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = true; dragStart = i.Position; startPos = root.Position end
end)
UserInputService.InputChanged:Connect(function(i)
    if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then
        local d = i.Position - dragStart
        root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
end)

-- ============================================================
-- SCAN PANEL
-- ============================================================

local scanBox = makeGroupBox(root, "Scan Controls", UDim2.new(1, -20, 0, 150), UDim2.new(0, 10, 0, 42))

label("Scan Type:", UDim2.new(0, 100, 0, 20), UDim2.new(0, 10, 0, 10), scanBox)
local modeDropdown = makeDropdown(scanBox, MODE_LIST, "exact", function(k)
    local m = MODES[k]
    valueBox.Visible = m.needValue ~= false
    valueBox2.Visible = m.needValue2 or false
    andLbl.Visible = m.needValue2 or false
end, 130)
modeDropdown.frame.Position = UDim2.new(0, 10, 0, 30)

label("Value Type:", UDim2.new(0, 100, 0, 20), UDim2.new(0, 150, 0, 10), scanBox)
local typeDropdown = makeDropdown(scanBox, TYPE_LIST, "all", function(k) Scan.valueKey = k end, 120)
typeDropdown.frame.Position = UDim2.new(0, 150, 0, 30)

label("Scope:", UDim2.new(0, 100, 0, 20), UDim2.new(0, 280, 0, 10), scanBox)
local scopeDropdown = makeDropdown(scanBox, SCOPE_LIST, "all", function(k) 
    Scan.scopeKey = k 
    if k == "instances" then
        log("Note: Scanning instances will ignore depth levels.", C.dim)
    end
end, 120)
scopeDropdown.frame.Position = UDim2.new(0, 280, 0, 30)

label("Depth:", UDim2.new(0, 100, 0, 20), UDim2.new(0, 410, 0, 10), scanBox)
local levelDropdown = makeDropdown(scanBox, LEVEL_LIST, "1", function(k) 
    Scan.levelKey = k 
    if k == "3" then
        log("WARNING: Level 3 scans deep nested tables and will be very slow.", C.red)
    end
end, 120)
levelDropdown.frame.Position = UDim2.new(0, 410, 0, 30)

label("Value:", UDim2.new(0, 60, 0, 20), UDim2.new(0, 10, 0, 68), scanBox)
local valueBox = inputBox("value...", UDim2.new(0, 200, 0, 24), UDim2.new(0, 10, 0, 88), scanBox)

local andLbl = label("and", UDim2.new(0, 30, 0, 24), UDim2.new(0, 218, 0, 88), scanBox)
andLbl.Visible = false

local valueBox2 = inputBox("max...", UDim2.new(0, 120, 0, 24), UDim2.new(0, 250, 0, 88), scanBox)
valueBox2.Visible = false

local firstScanBtn = button("First Scan", UDim2.new(0, 120, 0, 28), UDim2.new(1, -270, 0, 30), scanBox, C.green)
local nextScanBtn  = button("Next Scan",  UDim2.new(0, 120, 0, 28), UDim2.new(1, -270, 0, 64), scanBox, C.green)
local undoBtn      = button("Undo Scan", UDim2.new(0, 120, 0, 28), UDim2.new(1, -140, 0, 30), scanBox, C.btn)
local newScanBtn   = button("New Scan",  UDim2.new(0, 120, 0, 28), UDim2.new(1, -140, 0, 64), scanBox, C.red)

local foundLbl   = label("Found: 0", UDim2.new(0, 150, 0, 20), UDim2.new(0, 10, 0, 120), scanBox)
local historyLbl = label("History: —", UDim2.new(0, 400, 0, 20), UDim2.new(0, 180, 0, 120), scanBox, { color = C.dim, size = 12 })
local statusLbl  = label("ready", UDim2.new(0, 200, 0, 20), UDim2.new(1, -210, 0, 120), scanBox, { color = C.dim, size = 12, align = Enum.TextXAlignment.Right })

-- ============================================================
-- CHEAT TABLE
-- ============================================================

local tableBox = makeGroupBox(root, "Cheat Table", UDim2.new(1, -20, 0, 320), UDim2.new(0, 10, 0, 202))

local COLS = {
    { name = "Active",      width = 50,  align = Enum.TextXAlignment.Center },
    { name = "Address",     width = 140 },
    { name = "Description", width = 380 },
    { name = "Type",        width = 60,  align = Enum.TextXAlignment.Center },
    { name = "Value",       width = 150, align = Enum.TextXAlignment.Right },
}

local function computeColumnX()
    local pos, x = {}, 8
    for i, c in ipairs(COLS) do
        pos[i] = { x = x, w = c.width }
        x = x + c.width + 2
    end
    return pos
end
local COLX = computeColumnX()

local header = make("Frame", { Size = UDim2.new(1, -16, 0, 24), Position = UDim2.new(0, 8, 0, 6), BackgroundColor3 = C.header, BorderSizePixel = 0, Parent = tableBox })
corner(header, 3)
for i, c in ipairs(COLS) do
    label(c.name, UDim2.new(0, COLX[i].w, 0, 24), UDim2.new(0, COLX[i].x, 0, 0), header, { color = C.text, size = 12, align = c.align })
end

local rowsScroll = make("ScrollingFrame", {
    Size = UDim2.new(1, -16, 1, -38), Position = UDim2.new(0, 8, 0, 32),
    BackgroundColor3 = C.rowB, BorderSizePixel = 0, ScrollBarThickness = 8,
    CanvasSize = UDim2.new(0, 0, 0, 0), Parent = tableBox,
})
corner(rowsScroll, 4)
local listLayout = make("UIListLayout", { Parent = rowsScroll, SortOrder = Enum.SortOrder.LayoutOrder })
make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), Parent = rowsScroll })

-- ============================================================
-- CONSOLE
-- ============================================================

local consoleBox = makeGroupBox(root, "Console Output", UDim2.new(1, -20, 0, 110), UDim2.new(0, 10, 0, 532))

local consoleScroll = make("ScrollingFrame", {
    Size = UDim2.new(1, -8, 1, -10), Position = UDim2.new(0, 4, 0, 4),
    BackgroundColor3 = C.input, BorderSizePixel = 0, ScrollBarThickness = 8,
    CanvasSize = UDim2.new(0, 0, 0, 0), Parent = consoleBox,
})
corner(consoleScroll, 4)

local consoleLines = {}
local function log(text, color)
    local l = label(text, UDim2.new(1, -8, 0, 16), UDim2.new(0, 4, 0, #consoleLines * 16),
        consoleScroll, { color = color or C.text, size = 12 })
    table.insert(consoleLines, l)
    if #consoleLines > 60 then
        local first = table.remove(consoleLines, 1)
        first:Destroy()
        for i, ln in ipairs(consoleLines) do
            ln.Position = UDim2.new(0, 4, 0, (i-1) * 16)
        end
    end
    consoleScroll.CanvasSize = UDim2.new(0, 0, 0, #consoleLines * 16 + 8)
    consoleScroll.CanvasPosition = Vector2.new(0, #consoleLines * 16)
end

-- ============================================================
-- FOOTER (Perfectly spaced with UIListLayout)
-- ============================================================

local footer = make("Frame", {
    Size = UDim2.new(1, -20, 0, 34), Position = UDim2.new(0, 10, 1, -42),
    BackgroundColor3 = C.window, BorderSizePixel = 0, Parent = root,
})
local footerLayout = make("UIListLayout", { Parent = footer, FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Center })

local printBtn  = button("Print",  UDim2.new(0, 70, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.btn)
local editBtn   = button("Edit",   UDim2.new(0, 70, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.btn)
local freezeBtn = button("Freeze", UDim2.new(0, 80, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.green)
local deleteBtn = button("Delete", UDim2.new(0, 70, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.red)
local saveBtn   = button("Save",   UDim2.new(0, 70, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.btn)
local clearBtn  = button("Clear",  UDim2.new(0, 70, 0, 24), UDim2.new(0, 0, 0, 0), footer, C.btn)
local selectedLbl = label("Selected: —", UDim2.new(0, 250, 0, 24), UDim2.new(0, 0, 0, 0), footer, { size = 13 })

-- ============================================================
-- STATE & RENDERING
-- ============================================================

local RENDER_CAP = 300
local selectedHandle = nil
local frozenSet = {}
local visibleRows = {}

local function clearRows()
    for _, r in ipairs(visibleRows) do r.row:Destroy() end
    visibleRows = {}
end

local function updateSelectedDisplay()
    if not selectedHandle then selectedLbl.Text = "Selected: —"; return end
    local ok, v = pcall(selectedHandle.get)
    local T = TYPES[Scan.valueKey]
    selectedLbl.Text = "Selected: " .. (ok and T.fmt(v) or "—")
end

local function doPrint(target)
    local h = target or selectedHandle
    if not h then return end
    local ok, v = pcall(h.get)
    if not ok then return end
    log(string.format("%s = %s (%s)", h.display, TYPES[Scan.valueKey].fmt(v), Scan.valueKey), C.text)
end

local function doFreeze(target)
    local h = target or selectedHandle
    if not h then return end
    if frozenSet[h] then
        frozenSet[h] = nil; log("Unfroze " .. h.display, C.dim)
    else
        local ok, v = pcall(h.get)
        if ok then frozenSet[h] = v; log("Froze " .. h.display .. " = " .. tostring(v), C.frozen) end
    end
end

local function doDelete(target)
    local h = target or selectedHandle
    if not h then return end
    for i, handle in ipairs(Scan.results) do if handle == h then table.remove(Scan.results, i); break end end
    frozenSet[h] = nil
    if selectedHandle == h then selectedHandle = nil end
end

local editPopup = nil
local overlay = nil

local function closePopup()
    if editPopup then editPopup:Destroy(); editPopup = nil end
    if overlay then overlay:Destroy(); overlay = nil end
end

local function createOverlay()
    if overlay then overlay:Destroy() end
    overlay = make("TextButton", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "",
        ZIndex = 490, Parent = gui,
    })
    overlay.MouseButton1Click:Connect(closePopup)
    overlay.MouseButton2Click:Connect(closePopup)
end

local function showEditDialog(h)
    closePopup(); createOverlay()
    local ok, v = pcall(h.get)
    if not ok then return end

    local popup = make("Frame", {
        Size = UDim2.new(0, 400, 0, 120), Position = UDim2.new(0.5, -200, 0.5, -60),
        BackgroundColor3 = C.group, BorderSizePixel = 0, ZIndex = 500, Parent = gui,
    })
    corner(popup, 6); stroke(popup, C.border, 1); editPopup = popup

    label("Edit Value — " .. tostring(h.display), UDim2.new(1, -16, 0, 22), UDim2.new(0, 8, 0, 8), popup).ZIndex = 501
    local tb = inputBox(tostring(v), UDim2.new(1, -16, 0, 26), UDim2.new(0, 8, 0, 36), popup)
    tb.Text = tostring(v); tb.ZIndex = 501; tb:CaptureFocus()

    local setB    = button("Set",    UDim2.new(0, 90, 0, 26), UDim2.new(0, 8,   0, 74), popup, C.green); setB.ZIndex = 501
    local cancelB = button("Cancel", UDim2.new(0, 90, 0, 26), UDim2.new(0, 106, 0, 74), popup, C.btn); cancelB.ZIndex = 501

    setB.MouseButton1Click:Connect(function()
        local newV
        if Scan.valueKey == "bool" then newV = parseBool(tb.Text)
        elseif Scan.valueKey == "int" then newV = math.floor(tonumber(tb.Text) or 0)
        elseif Scan.valueKey == "float" then newV = tonumber(tb.Text) or 0
        elseif Scan.valueKey == "string" then newV = tb.Text
        else newV = tonumber(tb.Text) or tb.Text end
        if newV ~= nil then
            local okSet, err = pcall(h.set, newV)
            if okSet then log(string.format("Set %s = %s", h.display, tostring(newV)), C.green)
            else log("Set failed: " .. tostring(err), C.red) end
        end
        closePopup(); renderRows(); updateSelectedDisplay()
    end)
    cancelB.MouseButton1Click:Connect(closePopup)
end

local function showMemoryViewer(targetTable)
    if type(targetTable) ~= "table" then return end
    closePopup(); createOverlay()
    
    local popup = make("Frame", {
        Size = UDim2.new(0, 400, 0, 300), Position = UDim2.new(0.5, -200, 0.5, -150),
        BackgroundColor3 = C.group, BorderSizePixel = 0, ZIndex = 500, Parent = gui,
    })
    corner(popup, 6); stroke(popup, C.border, 1); editPopup = popup

    label("Dump Table — " .. tostring(targetTable), UDim2.new(1, -16, 0, 20), UDim2.new(0, 8, 0, 8), popup).ZIndex = 501
    local scroll = make("ScrollingFrame", {
        Size = UDim2.new(1, -16, 1, -50), Position = UDim2.new(0, 8, 0, 32),
        BackgroundColor3 = C.input, BorderSizePixel = 0, ScrollBarThickness = 6, CanvasSize = UDim2.new(0, 0, 0, 0), Parent = popup, ZIndex = 501
    })
    corner(scroll, 4)

    local y = 0
    for k, v in pairs(targetTable) do
        local ks = (type(k) == "string") and k or ("[" .. tostring(k) .. "]")
        label(ks .. " : " .. tostring(v), UDim2.new(1, -8, 0, 18), UDim2.new(0, 4, 0, y), scroll, { size = 12 }).ZIndex = 502
        y = y + 18
    end
    scroll.CanvasSize = UDim2.new(0, 0, 0, y)

    local cBtn = button("Close", UDim2.new(0, 80, 0, 24), UDim2.new(1, -88, 1, -32), popup, C.red, closePopup)
    cBtn.ZIndex = 501
end

local function showContextMenu(h, mousePos)
    closePopup(); createOverlay()
    
    local menu = make("Frame", {
        Size = UDim2.new(0, 160, 0, 180), Position = UDim2.new(0, mousePos.X, 0, mousePos.Y),
        BackgroundColor3 = C.group, BorderSizePixel = 0, ZIndex = 500, Parent = gui,
    })
    corner(menu, 6); stroke(menu, C.border, 1); editPopup = menu

    local y = 4
    local function addBtn(text, callback)
        local b = make("TextButton", {
            Size = UDim2.new(1, -8, 0, 24), Position = UDim2.new(0, 4, 0, y),
            BackgroundColor3 = C.btn, Text = text, TextColor3 = C.text,
            Font = Enum.Font.Code, TextSize = 12, BorderSizePixel = 0, ZIndex = 501, Parent = menu,
        })
        corner(b, 4)
        b.MouseEnter:Connect(function() b.BackgroundColor3 = C.btnHover end)
        b.MouseLeave:Connect(function() b.BackgroundColor3 = C.btn end)
        b.MouseButton1Click:Connect(function() closePopup(); if callback then callback() end end)
        y = y + 26
    end

    addBtn("Edit Value", function() showEditDialog(h) end)
    addBtn("Print Value", function() doPrint(h) end)
    addBtn("Toggle Freeze", function() doFreeze(h) end)
    addBtn("Copy Path", function() 
        local ok, v = pcall(h.get)
        local valStr = ok and tostring(v) or "?"
        local typeStr = ok and typeof(v) or "?"
        local p = string.format("%s -- %s (%s)", h.path, valStr, typeStr)
        if setclipboard then setclipboard(p) end
        log("Copied: " .. p, C.green)
    end)
    if type(h.get()) == "table" then
        addBtn("Dump Table", function() showMemoryViewer(h.get()) end)
    end
    addBtn("Delete", function() doDelete(h); renderRows() end)
    addBtn("Cancel", closePopup)
    
    menu.Size = UDim2.new(0, 160, 0, y + 4)
end

renderRows = function()
    clearRows()
    local list = Scan.results
    local limit = math.min(#list, RENDER_CAP)

    for i = 1, limit do
        local h = list[i]
        local ok, current = pcall(h.get)
        local bgColor = (i % 2 == 0) and C.rowB or C.rowA
        if h == selectedHandle then bgColor = C.selected end

        local row = make("Frame", {
            Size = UDim2.new(1, -8, 0, 22), BackgroundColor3 = bgColor,
            BorderSizePixel = 0, Parent = rowsScroll, LayoutOrder = i,
        })
        corner(row, 4)

        local activeBtn = make("TextButton", {
            Size = UDim2.new(0, 46, 0, 20), Position = UDim2.new(0, COLX[1].x + 2, 0, 1),
            BackgroundColor3 = C.input, Text = frozenSet[h] and "F" or "",
            TextColor3 = C.frozen, Font = Enum.Font.Code, TextSize = 12,
            BorderSizePixel = 0, AutoButtonColor = false, Parent = row,
        })
        corner(activeBtn, 3); stroke(activeBtn, C.border, 1)
        activeBtn.MouseButton1Click:Connect(function()
            doFreeze(h)
            activeBtn.Text = frozenSet[h] and "F" or ""
        end)

        label(h.display, UDim2.new(0, COLX[2].w, 0, 22), UDim2.new(0, COLX[2].x, 0, 0), row, { color = C.dim, size = 11 })
        label(h.path, UDim2.new(0, COLX[3].w - 8, 0, 22), UDim2.new(0, COLX[3].x, 0, 0), row, { color = C.text, size = 12 })
        label(h.matchedType or "?", UDim2.new(0, COLX[4].w, 0, 22), UDim2.new(0, COLX[4].x, 0, 0), row, { color = C.dim, size = 11, align = Enum.TextXAlignment.Center })

        local valueStr = ok and TYPES[Scan.valueKey].fmt(current) or "—"
        local valColor = C.text
        local now = os.clock()
        if h._changeTime and (now - h._changeTime) < 2 then
            valColor = C.changedTx
            if h ~= selectedHandle then row.BackgroundColor3 = C.changedBg end
        end
        local valueLbl = label(valueStr, UDim2.new(0, COLX[5].w - 8, 0, 22), UDim2.new(0, COLX[5].x, 0, 0), row, { color = valColor, size = 12, align = Enum.TextXAlignment.Right })

        local click = make("TextButton", {
            Size = UDim2.new(1, -52, 1, 0), Position = UDim2.new(0, 52, 0, 0),
            BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = row,
        })
        click.MouseButton1Click:Connect(function()
            selectedHandle = h; renderRows(); updateSelectedDisplay()
        end)
        click.MouseButton2Click:Connect(function()
            selectedHandle = h; renderRows(); updateSelectedDisplay()
            local m = UserInputService:GetMouseLocation()
            local x = math.clamp(m.X, 0, 840 - 160)
            local y = math.clamp(m.Y, 0, 680 - 200)
            showContextMenu(h, Vector2.new(x, y))
        end)

        table.insert(visibleRows, { row = row, valueLbl = valueLbl, handle = h, normalBg = bgColor, isSelected = (h == selectedHandle) })
    end

    rowsScroll.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 8)
    foundLbl.Text = string.format("Found: %d", #Scan.results)
    if #list > RENDER_CAP then statusLbl.Text = string.format("showing %d of %d", RENDER_CAP, #list) end
end

-- ============================================================
-- LIVE LOOP
-- ============================================================

local lastLive = 0
RunService.Heartbeat:Connect(function()
    if not gui.Parent then return end
    local now = os.clock()
    if now - lastLive < 0.1 then return end
    lastLive = now

    for h, v in pairs(frozenSet) do pcall(h.set, v) end

    for _, r in ipairs(visibleRows) do
        local ok, v = pcall(r.handle.get)
        if ok then
            if v ~= r.handle._display then r.handle._display = v; r.handle._changeTime = now end
            local recent = (now - (r.handle._changeTime or 0)) < 2
            r.valueLbl.Text = TYPES[Scan.valueKey].fmt(v)
            if frozenSet[r.handle] then
                r.valueLbl.TextColor3 = C.frozen
            elseif recent then
                r.valueLbl.TextColor3 = C.changedTx
                if not r.isSelected then r.row.BackgroundColor3 = C.changedBg end
            else
                r.valueLbl.TextColor3 = C.text
                if not r.isSelected then r.row.BackgroundColor3 = r.normalBg end
            end
        else
            r.valueLbl.Text = "—"; r.valueLbl.TextColor3 = C.dim
        end
    end
    updateSelectedDisplay()
end)

-- ============================================================
-- ACTIONS
-- ============================================================

local function doFirstScanUI()
    if Scan.running then log("scan already running", C.dim); return end
    local modeKey = modeDropdown.get()
    local M = MODES[modeKey]
    if M.phase == "next" then log("'" .. M.label .. "' is next-scan only.", C.red); return end
    
    Scan.valueKey = typeDropdown.get()
    Scan.scopeKey = scopeDropdown.get()
    Scan.levelKey = levelDropdown.get()
    
    if M.needValue and valueBox.Text == "" then log("enter a value", C.red); return end

    statusLbl.Text = "scanning..."; statusLbl.TextColor3 = C.dim; Scan.running = true
    task.spawn(function()
        local t0 = os.clock()
        Scan.target = valueBox.Text; Scan.target2 = valueBox2.Text; Scan.modeKey = modeKey
        
        local results = doFirstScan(function(n, matches) 
            statusLbl.Text = string.format("checked %d, found %d...", n, matches) 
        end)
        
        statusLbl.Text = string.format("done in %.1fs", os.clock() - t0)
        statusLbl.TextColor3 = C.text; historyLbl.Text = "History: " .. table.concat(Scan.history, " > ")
        selectedHandle = #results > 0 and results[1] or nil
        log(string.format("First scan -> %d results", #results), C.green)
        renderRows(); updateSelectedDisplay(); Scan.running = false
    end)
end

local function doNextScanUI()
    if Scan.running then log("scan running", C.dim); return end
    if #Scan.results == 0 then log("no results", C.red); return end
    local modeKey = modeDropdown.get(); local M = MODES[modeKey]
    Scan.valueKey = typeDropdown.get()
    if M.needValue and valueBox.Text == "" then log("enter a value", C.red); return end

    Scan.target = valueBox.Text; Scan.target2 = valueBox2.Text; Scan.modeKey = modeKey
    local survivors = doNextScan()
    historyLbl.Text = "History: " .. table.concat(Scan.history, " > ")
    selectedHandle = #survivors > 0 and survivors[1] or nil
    log(string.format("Next scan -> %d results", #survivors), C.green)
    renderRows(); updateSelectedDisplay()
end

local function doUndo()
    if Scan.previous then
        Scan.results, Scan.previous = Scan.previous, Scan.results
        table.remove(Scan.history); historyLbl.Text = "History: " .. table.concat(Scan.history, " > ")
        selectedHandle = #Scan.results > 0 and Scan.results[1] or nil
        log("Undo — back to " .. #Scan.results .. " results", C.dim)
        renderRows(); updateSelectedDisplay()
    end
end

local function doNewScan()
    Scan.previous = Scan.results; Scan.results = {}; Scan.history = {}
    historyLbl.Text = "History: —"; selectedHandle = nil
    log("New scan started", C.dim); renderRows(); updateSelectedDisplay()
end

local function doSave()
    local lines = { "# Luau CE saved list — " .. os.date() }
    for _, h in ipairs(Scan.results) do
        local ok, v = pcall(h.get)
        if ok then table.insert(lines, h.path .. "\t" .. tostring(v) .. "\t" .. (h.matchedType or "?")) end
    end
    local content = table.concat(lines, "\n")
    if writefile then
        local ok = pcall(writefile, "luau_ce_list.txt", content)
        log(ok and ("Saved " .. #Scan.results .. " entries") or "Save failed", ok and C.green or C.red)
    elseif setclipboard then setclipboard(content); log("Copied " .. #Scan.results .. " entries to clipboard", C.green)
    else log("No writefile or setclipboard available", C.red) end
end

local function doClear()
    Scan.previous = Scan.results; Scan.results = {}; Scan.history = {}
    historyLbl.Text = "History: —"; selectedHandle = nil; frozenSet = {}
    renderRows(); updateSelectedDisplay()
end

firstScanBtn.MouseButton1Click:Connect(doFirstScanUI)
nextScanBtn.MouseButton1Click:Connect(doNextScanUI)
undoBtn.MouseButton1Click:Connect(doUndo)
newScanBtn.MouseButton1Click:Connect(doNewScan)
printBtn.MouseButton1Click:Connect(function() doPrint() end)
editBtn.MouseButton1Click:Connect(function() if selectedHandle then showEditDialog(selectedHandle) end end)
freezeBtn.MouseButton1Click:Connect(function() doFreeze() end)
deleteBtn.MouseButton1Click:Connect(function() doDelete(); renderRows() end)
saveBtn.MouseButton1Click:Connect(doSave)
clearBtn.MouseButton1Click:Connect(doClear)

-- ============================================================
-- TEARDOWN
-- ============================================================

local connections = {}
table.insert(connections, UserInputService.InputBegan:Connect(function(input, gpe)
    if gpe then return end
    if input.KeyCode == Enum.KeyCode.F1 then valueBox:CaptureFocus()
    elseif input.KeyCode == Enum.KeyCode.F2 then doFirstScanUI()
    elseif input.KeyCode == Enum.KeyCode.F3 then doNextScanUI()
    elseif input.KeyCode == Enum.KeyCode.F4 then doFreeze()
    elseif input.KeyCode == Enum.KeyCode.F5 then doPrint()
    elseif input.KeyCode == Enum.KeyCode.End then
        for _, c in ipairs(connections) do c:Disconnect() end
        pcall(function() gui:Destroy() end)
    end
end))

table.insert(connections, closeBtn.MouseButton1Click:Connect(function()
    for _, c in ipairs(connections) do c:Disconnect() end
    pcall(function() gui:Destroy() end)
end))

-- Kick off
renderRows()
log("[Roblox Luau CE] v0.1.0 (Beta) loaded.", C.green)
log("Select 'Scope' to speed up scans. 'All' checks Tables, Upvalues, and Instances.", C.dim)
