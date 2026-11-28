local PREV = _G.RivalsSkins
if PREV and PREV.stop then
    pcall(PREV.stop)
end

local CFG = {
    toggleKey = 0xA1,
    dir = "rivals_skins",
    rows = 14,
    startOpen = true,
}

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = workspace

local function safeget(t, k)
    local ok, v = pcall(function() return t[k] end)
    if ok then return v end
    return nil
end

local has = {
    writefile = type(writefile) == "function",
    readfile = type(readfile) == "function",
    isfile = type(isfile) == "function",
    delfile = type(delfile) == "function",
    httpget = type(httpget) == "function",
    loadstring = type(loadstring) == "function",
    iskeypressed = type(iskeypressed) == "function",
    ismouse1pressed = type(ismouse1pressed) == "function",
    isrbxactive = type(isrbxactive) == "function",
    getgc = type(getgc) == "function",
    memory_read = type(memory_read) == "function",
    memory_write = type(memory_write) == "function",
    readbuffer = type(readbuffer) == "function",
    Drawing = type(Drawing) == "table" and type(Drawing.new) == "function",
}

local S = {
    running = true,
    dead = false,
    stopReq = false,
    enabled = true,
    status = "starting",
    statusOk = true,
    uiDirty = true,
    desired = {},
    applied = {},
    weapons = {},
    skins = {},
    skinIndex = {},
    skinsByWeapon = {},
    cos = {
        desired = { charm = {}, finisher = {} },
        lists = { charm = {}, finisher = {} },
        applied = { charm = {}, finisher = {} },
    },
    equipped = {},
    log = {},
}

local function log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then msg = tostring(fmt) end
    local t = S.log
    t[#t + 1] = string.format("%.1f %s", os.clock(), msg)
    if #t > 300 then table.remove(t, 1) end
end

local function setStatus(ok, fmt, ...)
    local good, msg = pcall(string.format, fmt, ...)
    if not good then msg = tostring(fmt) end
    if S.status ~= msg or S.statusOk ~= ok then
        S.status = msg
        S.statusOk = ok
        S.uiDirty = true
        log("status: %s", msg)
    end
end

local function pcallFile(fn, ...)
    if not fn then return false end
    local ok, res = pcall(fn, ...)
    return ok and res or false
end

local function savePicks()
    if not has.writefile then return end
    local names = {}
    for w in pairs(S.desired) do names[#names + 1] = w end
    table.sort(names)
    local parts = {}
    for i = 1, #names do parts[#parts + 1] = names[i] .. ":" .. S.desired[names[i]] end
    pcall(writefile, CFG.dir .. "/picks.txt", table.concat(parts, "|"))
end

local function loadPicks()
    if not has.isfile or not has.readfile then return end
    if not pcallFile(isfile, CFG.dir .. "/picks.txt") then return end
    local ok, text = pcall(readfile, CFG.dir .. "/picks.txt")
    if not ok or type(text) ~= "string" then return end
    for item in string.gmatch(text, "[^|]+") do
        local c = string.find(item, ":", 1, true)
        if c and c > 1 and c < #item then
            S.desired[string.sub(item, 1, c - 1)] = string.sub(item, c + 1)
        end
    end
end

local function saveCos()
    if not has.writefile then return end
    local lines = {}
    for kind, set in pairs(S.cos.desired) do
        for from, to in pairs(set) do
            lines[#lines + 1] = kind .. "\t" .. from .. "\t" .. to
        end
    end
    table.sort(lines)
    pcall(writefile, CFG.dir .. "/cosmetics.txt", table.concat(lines, "\n"))
end

local function loadCos()
    if not has.isfile or not has.readfile then return end
    if not pcallFile(isfile, CFG.dir .. "/cosmetics.txt") then return end
    local ok, text = pcall(readfile, CFG.dir .. "/cosmetics.txt")
    if not ok or type(text) ~= "string" then return end
    for line in string.gmatch(text, "[^\r\n]+") do
        local kind, from, to = string.match(line, "^(%a+)\t([^\t]+)\t([^\t]+)$")
        if kind and S.cos.desired[kind] and from ~= to then
            S.cos.desired[kind][from] = to
        end
    end
end

local function findDescendant(root, name)
    if not root then return nil end
    local ok, res = pcall(function() return root:FindFirstChild(name, true) end)
    if ok and res then return res end
    local stack = { root }
    while #stack > 0 do
        local cur = table.remove(stack)
        local kids
        local okk, k = pcall(function() return cur:GetChildren() end)
        if okk and type(k) == "table" then kids = k end
        if kids then
            for i = 1, #kids do
                local c = kids[i]
                if c and c.Name == name then return c end
                stack[#stack + 1] = c
            end
        end
    end
    return nil
end

local function listChildren(parent)
    if not parent then return {} end
    local ok, kids = pcall(function() return parent:GetChildren() end)
    if ok and type(kids) == "table" then return kids end
    return {}
end

local function scanWeapons()
    local weapons = {}
    local skins = {}
    local index = {}
    local byWeapon = {}

    local lp = Players.LocalPlayer
    if not lp then
        S.weapons, S.skins, S.skinIndex, S.skinsByWeapon = weapons, skins, index, byWeapon
        return
    end

    local containers = {}
    local ok, ps = pcall(function() return lp:FindFirstChild("PlayerScripts") end)
    if ok and ps then
        local a = ps:FindFirstChild("Assets")
        if a then containers[#containers + 1] = a end
    end
    local spa = StarterPlayer and StarterPlayer:FindFirstChild("StarterPlayerScripts")
    if spa then
        local a = spa:FindFirstChild("Assets")
        if a then containers[#containers + 1] = a end
    end
    local rs = ReplicatedStorage
    if rs then
        local a = rs:FindFirstChild("Assets")
        if a then containers[#containers + 1] = a end
    end

    local function addWeaponFolder(vms)
        if not vms then return end
        local wf = vms:FindFirstChild("Weapons")
        if not wf then return end
        for i, c in ipairs(listChildren(wf)) do
            if c and c.Name ~= "Unobtainable" then
                weapons[#weapons + 1] = c.Name
            end
        end
    end

    for i = 1, #containers do
        local vm = containers[i]:FindFirstChild("ViewModels")
        if vm then
            addWeaponFolder(vm)
        end
    end

    local wset = {}
    for i = 1, #weapons do wset[weapons[i]] = true end
    table.sort(weapons)

    local seenSkins = {}
    for i = 1, #containers do
        local vm = containers[i]:FindFirstChild("ViewModels")
        if not vm then continue end
        for _, folder in ipairs(listChildren(vm)) do
            if folder and folder.Name ~= "Weapons" and folder.Name ~= "WIP" and folder.Name ~= "Unobtainable" then
                for _, skin in ipairs(listChildren(folder)) do
                    if skin and skin.Name then
                        local key = folder.Name .. "/" .. skin.Name
                        if not seenSkins[key] then
                            seenSkins[key] = true
                            local si = { name = skin.Name, folder = folder.Name, weapon = "" }
                            if wset[folder.Name] then
                                si.weapon = folder.Name
                            end
                            skins[#skins + 1] = si
                        end
                    end
                end
            end
        end
    end

    table.sort(skins, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.folder < b.folder
    end)

    local uniq = {}
    for i = 1, #skins do
        if i == 1 or skins[i].name ~= skins[i - 1].name then uniq[#uniq + 1] = skins[i] end
    end
    skins = uniq

    for i = 1, #skins do
        index[skins[i].name] = skins[i]
        local w = skins[i].weapon
        if w ~= "" then
            local t = byWeapon[w]
            if not t then t = {} byWeapon[w] = t end
            t[#t + 1] = skins[i].name
        end
    end

    S.weapons = weapons
    S.skins = skins
    S.skinIndex = index
    S.skinsByWeapon = byWeapon
    S.uiDirty = true
    log("catalog: %d weapons, %d skins", #weapons, #skins)
end

local function scanCos(kind)
    local names = {}
    local root = nil
    if kind == "charm" then
        local lp = Players.LocalPlayer
        if lp then
            local ps = lp:FindFirstChild("PlayerScripts")
            if ps then
                local a = ps:FindFirstChild("Assets")
                if a then root = a:FindFirstChild("Charms") end
            end
        end
        if not root then root = findDescendant(Workspace, "Charms") end
    else
        root = findDescendant(ReplicatedStorage, "Finishers")
        if not root then root = findDescendant(Workspace, "Finishers") end
    end
    if not root then return end
    for _, c in ipairs(listChildren(root)) do
        if c and c.Name then names[#names + 1] = c.Name end
    end
    table.sort(names)
    S.cos.lists[kind] = names
    S.uiDirty = true
    log("%d %ss found", #names, kind)
end

local function scanAll()
    pcall(scanWeapons)
    pcall(scanCos, "charm")
    pcall(scanCos, "finisher")
end

local function pick(weapon, name)
    if not weapon then return end
    if name == nil or name == "(default)" or S.desired[weapon] == name then
        if S.desired[weapon] == nil then return end
        S.desired[weapon] = nil
    else
        S.desired[weapon] = name
    end
    S.uiDirty = true
    savePicks()
end

local function pickCos(kind, from, to)
    local set = S.cos.desired[kind]
    if not from or not set then return end
    if to == nil or to == "(default)" or to == from or set[from] == to then
        if set[from] == nil then return end
        set[from] = nil
    else
        set[from] = to
    end
    S.uiDirty = true
    saveCos()
end

local CATEGORY = {}
local CATEGORIES = { "All", "Rifles", "Marksman", "Shotguns", "Pistols", "Heavy", "Melee", "Utility", "Charms", "Finishers" }

do
    local function cat(name, list)
        for w in string.gmatch(list, "[^|]+") do
            CATEGORY[w] = name
        end
    end
    cat("Rifles", "Assault Rifle|Burst Rifle|Energy Rifle|Permafrost|Wildcat|Distortion|Gunblade|Paintball Gun|Flamethrower")
    cat("Marksman", "Sniper|Bow|Crossbow")
    cat("Shotguns", "Shotgun|Shorty")
    cat("Pistols", "Handgun|Energy Pistols|Revolver|Uzi|Spray|Flare Gun|Exogun|Slingshot|Warper|Daggers|Glass Cannon")
    cat("Heavy", "Minigun|RPG|Grenade Launcher")
    cat("Melee", "Knife|Katana|Fists|Battle Axe|Maul|Chainsaw|Scythe|Spear|Trowel|Riot Shield")
end

local COL = {
    black = Color3.fromRGB(0, 0, 0),
    edge = Color3.fromRGB(44, 44, 44),
    bg = Color3.fromRGB(17, 17, 17),
    box = Color3.fromRGB(22, 22, 22),
    rowHover = Color3.fromRGB(30, 30, 30),
    rowSel = Color3.fromRGB(35, 35, 35),
    btn = Color3.fromRGB(28, 28, 28),
    btnHover = Color3.fromRGB(38, 38, 38),
    bright = Color3.fromRGB(235, 235, 235),
    text = Color3.fromRGB(190, 190, 190),
    dim = Color3.fromRGB(105, 105, 105),
    accent = Color3.fromRGB(154, 197, 39),
    warn = Color3.fromRGB(206, 164, 62),
    bad = Color3.fromRGB(214, 86, 86),
}

local UI = { items = {}, buttons = {}, x = 240, y = 120, open = true, moved = true, hover = nil }
local WIN_W, WIN_H = 600, 414
local ROWS = CFG.rows
local ROW_H = 18
local BOX_Y = 56
local LIST_Y = BOX_Y + 22
local BOX_H = 22 + ROWS * ROW_H + 4
local LEFT_X, LEFT_W = 10, 190
local RIGHT_X, RIGHT_W = 208, 382
local CHAR_W = 7

local function mkSquare(rx, ry, w, h, color, z)
    if not has.Drawing then return { d = { Destroy = function() end, Position = Vector2.new(0,0), Visible = false }, rx = rx, ry = ry, w = w, h = h, show = false, vis = false, color = color, placed = false } end
    local d = Drawing.new("Square")
    d.Filled = true
    d.Color = color
    d.Size = Vector2.new(w, h)
    d.Transparency = 1
    d.ZIndex = z or 50
    d.Visible = false
    local it = { d = d, rx = rx, ry = ry, w = w, h = h, show = true, vis = false, color = color, placed = false }
    UI.items[#UI.items + 1] = it
    return it
end

local function mkText(rx, ry, text, color)
    if not has.Drawing then return { d = { Destroy = function() end, Position = Vector2.new(0,0), Visible = false }, rx = rx, ry = ry, show = false, vis = false, color = color, text = text, placed = false } end
    local d = Drawing.new("Text")
    d.Text = text
    d.Size = 13
    if Drawing.Fonts and Drawing.Fonts.UI then d.Font = Drawing.Fonts.UI end
    d.Color = color
    d.Outline = false
    d.Center = false
    d.Transparency = 1
    d.ZIndex = 56
    d.Visible = false
    local it = { d = d, rx = rx, ry = ry, show = true, vis = false, color = color, text = text, placed = false }
    UI.items[#UI.items + 1] = it
    return it
end

local function setText(it, s)
    if it.text ~= s then
        it.text = s
        pcall(function() it.d.Text = s end)
    end
end

local function setColor(it, c)
    if it.color ~= c then
        it.color = c
        pcall(function() it.d.Color = c end)
    end
end

local function setShow(it, b)
    it.show = b
end

local function setRight(it, right, s)
    setText(it, s)
    local rx = right - #s * CHAR_W
    if it.rx ~= rx then
        it.rx = rx
        it.placed = false
    end
end

local function fit(s, px)
    local n = math.floor(px / CHAR_W)
    if #s <= n then return s end
    return string.sub(s, 1, math.max(1, n - 2)) .. ".."
end

local function textButton(rx, ry, label, fn)
    local b = { rx = rx - 5, ry = ry - 4, w = #label * CHAR_W + 10, h = 21, fn = fn, on = true, label = label }
    b.tx = mkText(rx, ry, label, COL.dim)
    UI.buttons[#UI.buttons + 1] = b
    return b
end

local function boxButton(rx, ry, label, fn)
    local w = #label * CHAR_W + 20
    local b = { rx = rx, ry = ry, w = w, h = 20, fn = fn, on = true, boxed = true }
    b.edge = mkSquare(rx, ry, w, 20, COL.edge, 52)
    b.sq = mkSquare(rx + 1, ry + 1, w - 2, 18, COL.btn, 53)
    b.tx = mkText(rx + 10, ry + 3, label, COL.text)
    UI.buttons[#UI.buttons + 1] = b
    return b
end

local function makeRow(x, w, i, fn)
    local y = LIST_Y + (i - 1) * ROW_H
    local b = { rx = x + 1, ry = y, w = w - 2, h = ROW_H, fn = fn, on = false, right = x + w - 10, textW = w - 20 }
    b.sq = mkSquare(x + 1, y, w - 2, ROW_H, COL.rowHover, 53)
    b.bar = mkSquare(x + 1, y, 2, ROW_H, COL.accent, 54)
    b.tx = mkText(x + 10, y + 2, "", COL.text)
    b.mark = mkText(x + w - 40, y + 2, "", COL.dim)
    UI.buttons[#UI.buttons + 1] = b
    return b
end

local function makeBox(x, w)
    mkSquare(x, BOX_Y, w, BOX_H, COL.edge, 51)
    mkSquare(x + 1, BOX_Y + 1, w - 2, BOX_H - 2, COL.box, 52)
    mkSquare(x + 1, BOX_Y + 19, w - 2, 1, COL.edge, 53)
end

local function uiKind()
    if UI.cat == "Charms" then return "charm" end
    if UI.cat == "Finishers" then return "finisher" end
    return nil
end

local function choose(sel, s)
    local kind = uiKind()
    if kind then
        pickCos(kind, sel, s)
    else
        pick(sel, s)
    end
end

local function clearAll()
    S.cos.desired = { charm = {}, finisher = {} }
    saveCos()
    S.desired = {}
    S.uiDirty = true
    savePicks()
end

local function buildUI()
    UI.cat = "All"
    UI.wsel = nil
    UI.wpage = 1
    UI.spage = 1
    UI.wlist = {}
    UI.slist = {}
    UI.moved = true
    UI.hover = nil
    UI.boxed = {}

    mkSquare(0, 0, WIN_W, WIN_H, COL.black, 48)
    mkSquare(1, 1, WIN_W - 2, WIN_H - 2, COL.edge, 49)
    mkSquare(2, 2, WIN_W - 4, WIN_H - 4, COL.bg, 50)
    mkSquare(2, 2, WIN_W - 4, 2, COL.accent, 51)

    mkText(12, 12, "rivals", COL.bright)
    mkText(12 + 7 * CHAR_W, 12, "skinchanger", COL.accent)

    UI.modes = {}
    local modes = { { "skins", "All" }, { "charms", "Charms" }, { "finishers", "Finishers" } }
    local mx = WIN_W - 12
    for i = #modes, 1, -1 do
        local label, cat = modes[i][1], modes[i][2]
        mx -= #label * CHAR_W
        local b = textButton(mx, 12, label, function()
            local before = uiKind()
            UI.cat = cat
            if uiKind() ~= before then
                UI.wsel = nil
                UI.spage = 1
                UI.wpage = 1
            end
            S.uiDirty = true
        end)
        b.cat = cat
        b.line = mkSquare(mx, 27, #label * CHAR_W, 1, COL.accent, 52)
        UI.modes[#UI.modes + 1] = b
        mx -= 16
    end

    UI.filters = {}
    local fx = 12
    for i = 1, 8 do
        local name = CATEGORIES[i]
        local label = string.lower(name)
        local b = textButton(fx, 36, label, function()
            UI.cat = name
            UI.wpage = 1
            S.uiDirty = true
        end)
        b.name = name
        UI.filters[i] = b
        fx += #label * CHAR_W + 14
    end
    UI.hint = mkText(12, 36, "", COL.dim)

    makeBox(LEFT_X, LEFT_W)
    makeBox(RIGHT_X, RIGHT_W)
    UI.leftHead = mkText(LEFT_X + 10, BOX_Y + 4, "weapon", COL.dim)
    UI.rightHead = mkText(RIGHT_X + 10, BOX_Y + 4, "", COL.dim)

    local function pager(x, w, key)
        local right = x + w - 10
        local p = {}
        p.next = textButton(right - CHAR_W, BOX_Y + 4, ">", function()
            local list = key == "w" and UI.wlist or UI.slist
            local page = key == "w" and UI.wpage or UI.spage
            if page * ROWS >= #list then return end
            if key == "w" then UI.wpage += 1 else UI.spage += 1 end
            S.uiDirty = true
        end)
        p.text = mkText(right - 7 * CHAR_W, BOX_Y + 4, "1/1", COL.dim)
        p.textRight = right - 2 * CHAR_W - 4
        p.prev = textButton(right - 9 * CHAR_W - 4, BOX_Y + 4, "<", function()
            local page = key == "w" and UI.wpage or UI.spage
            if page <= 1 then return end
            if key == "w" then UI.wpage -= 1 else UI.spage -= 1 end
            S.uiDirty = true
        end)
        return p
    end
    UI.wpager = pager(LEFT_X, LEFT_W, "w")
    UI.spager = pager(RIGHT_X, RIGHT_W, "s")

    UI.wrows = {}
    UI.srows = {}
    for i = 1, ROWS do
        UI.wrows[i] = makeRow(LEFT_X, LEFT_W, i, function()
            local w = UI.wlist[(UI.wpage - 1) * ROWS + i]
            if w then
                UI.wsel = w
                UI.spage = 1
                S.uiDirty = true
            end
        end)
        UI.srows[i] = makeRow(RIGHT_X, RIGHT_W, i, function()
            local s = UI.slist[(UI.spage - 1) * ROWS + i]
            if s and UI.wsel then choose(UI.wsel, s) end
        end)
    end

    local by = BOX_Y + BOX_H + 10
    UI.enable = { rx = 10, ry = by, w = 11 + 8 + 7 * CHAR_W, h = 20, on = true, fn = function()
        S.enabled = not S.enabled
        S.uiDirty = true
    end }
    mkSquare(10, by + 4, 11, 11, COL.edge, 52)
    mkSquare(11, by + 5, 9, 9, COL.box, 53)
    UI.enable.fill = mkSquare(12, by + 6, 7, 7, COL.accent, 54)
    UI.enable.tx = mkText(10 + 11 + 8, by + 3, "enabled", COL.text)
    UI.buttons[#UI.buttons + 1] = UI.enable

    local labels = {
        { "clear all", function() clearAll() end },
        { "restore", function() if UI.wsel then choose(UI.wsel, "(default)") end end },
    }
    local bx = WIN_W - 10
    for i = 1, #labels do
        local w = #labels[i][1] * CHAR_W + 20
        bx -= w
        UI.boxed[#UI.boxed + 1] = boxButton(bx, by, labels[i][1], labels[i][2])
        bx -= 6
    end

    mkSquare(10, by + 30, WIN_W - 20, 1, COL.edge, 51)
    UI.dot = mkSquare(12, by + 43, 5, 5, COL.accent, 52)
    UI.status1 = mkText(24, by + 38, "", COL.text)
    UI.status2 = mkText(24, by + 53, "", COL.text)

    local cam = Workspace.CurrentCamera
    local vs = cam and safeget(cam, "ViewportSize")
    if vs and vs.X and vs.X > WIN_W and vs.Y > WIN_H then
        UI.x = math.floor((vs.X - WIN_W) / 2)
        UI.y = math.floor((vs.Y - WIN_H) / 2)
    end
end

local function styleRow(row, shown, hover, chosen, textColor)
    row.on = shown
    setShow(row.tx, shown)
    setShow(row.mark, shown)
    setShow(row.bar, shown and chosen)
    setShow(row.sq, shown and (hover or chosen))
    if shown then
        setColor(row.sq, chosen and COL.rowSel or COL.rowHover)
        setColor(row.tx, textColor)
    end
end

local function stylePager(p, page, pages)
    local many = pages > 1
    p.prev.on = many
    p.next.on = many
    setShow(p.prev.tx, many)
    setShow(p.next.tx, many)
    setShow(p.text, many)
    if many then
        setRight(p.text, p.textRight, page .. "/" .. pages)
        setColor(p.prev.tx, UI.hover == p.prev and COL.bright or COL.dim)
        setColor(p.next.tx, UI.hover == p.next and COL.bright or COL.dim)
    end
end

local function refreshUI()
    S.uiDirty = false
    local kind = uiKind()
    local desired = kind and S.cos.desired[kind] or S.desired
    local wl = {}
    if kind then
        wl = S.cos.lists[kind]
    else
        for i = 1, #S.weapons do
            local w = S.weapons[i]
            local cat = CATEGORY[w] or "Utility"
            if UI.cat == "All" or cat == UI.cat then wl[#wl + 1] = w end
        end
    end
    UI.wlist = wl
    local wpages = math.max(1, math.ceil(#wl / ROWS))
    UI.wpage = math.clamp(UI.wpage, 1, wpages)

    for i = 1, #UI.modes do
        local b = UI.modes[i]
        local active = (b.cat == "All" and kind == nil) or b.cat == UI.cat
        setColor(b.tx, active and COL.bright or (UI.hover == b and COL.text or COL.dim))
        setShow(b.line, active)
    end
    for i = 1, #UI.filters do
        local b = UI.filters[i]
        b.on = kind == nil
        setShow(b.tx, kind == nil)
        setColor(b.tx, b.name == UI.cat and COL.accent or (UI.hover == b and COL.text or COL.dim))
    end
    setShow(UI.hint, kind ~= nil)
    if kind then
        setText(UI.hint, "left: the " .. kind .. " you have    right: what it shows as")
    end
    setText(UI.leftHead, kind and ("equipped " .. kind) or "weapon")

    for i = 1, ROWS do
        local idx = (UI.wpage - 1) * ROWS + i
        local w = wl[idx]
        local row = UI.wrows[i]
        local selected = w ~= nil and w == UI.wsel
        local hover = UI.hover == row
        styleRow(row, w ~= nil, hover, selected, selected and COL.bright or COL.text)
        if w then
            local d = desired[w]
            local mark = d and "selected" or ""
            if d then
                setColor(row.mark, COL.accent)
            end
            setRight(row.mark, row.right, mark)
            setText(row.tx, fit(w, row.textW - (#mark > 0 and (#mark + 1) * CHAR_W or 0)))
        end
    end
    stylePager(UI.wpager, UI.wpage, wpages)

    local sel = UI.wsel
    local sl = {}
    if sel then
        sl[1] = "(default)"
        local list = S.skinsByWeapon[sel]
        if kind then list = S.cos.lists[kind] end
        if list then
            for i = 1, #list do
                if list[i] ~= sel then sl[#sl + 1] = list[i] end
            end
        end
    end
    UI.slist = sl
    local spages = math.max(1, math.ceil(#sl / ROWS))
    UI.spage = math.clamp(UI.spage, 1, spages)

    local headW = RIGHT_W - 20 - (spages > 1 and 11 * CHAR_W or 0)
    if kind then
        setText(UI.rightHead, sel and fit(string.lower(sel) .. " shows as", headW) or "shows as")
    elseif sel then
        setText(UI.rightHead, fit("skin  /  equipped: " .. string.lower(sel), headW))
    else
        setText(UI.rightHead, "skin")
    end

    for i = 1, ROWS do
        local idx = (UI.spage - 1) * ROWS + i
        local s = sl[idx]
        local row = UI.srows[i]
        local d = sel and desired[sel] or nil
        local chosen = s ~= nil and ((s == "(default)" and d == nil) or s == d)
        local hover = UI.hover == row
        styleRow(row, s ~= nil, hover, chosen, chosen and COL.bright or COL.text)
        if s then
            local mark = ""
            if s ~= "(default)" and s == d then
                mark = "selected"
            end
            setColor(row.mark, COL.accent)
            setRight(row.mark, row.right, mark)
            setText(row.tx, fit(s, row.textW - (#mark > 0 and (#mark + 1) * CHAR_W or 0)))
        end
    end
    stylePager(UI.spager, UI.spage, spages)

    setShow(UI.enable.fill, S.enabled)
    setColor(UI.enable.tx, UI.hover == UI.enable and COL.bright or COL.text)
    for i = 1, #UI.boxed do
        local b = UI.boxed[i]
        setColor(b.sq, UI.hover == b and COL.btnHover or COL.btn)
        setColor(b.tx, UI.hover == b and COL.bright or COL.text)
    end

    local st = S.status or ""
    local max = math.floor((WIN_W - 36) / CHAR_W)
    local a, b = st, ""
    if #st > max then
        local cut = max
        for i = max, math.floor(max / 2), -1 do
            if string.sub(st, i, i) == " " then
                cut = i
                break
            end
        end
        a = string.sub(st, 1, cut)
        b = fit(string.sub(st, cut + 1), WIN_W - 36)
    end
    setText(UI.status1, a)
    setText(UI.status2, b)
    setColor(UI.dot, S.statusOk and COL.accent or COL.bad)
end

local function placeUI()
    local moved = UI.moved
    UI.moved = false
    local wx, wy = UI.x, UI.y
    for i = 1, #UI.items do
        local it = UI.items[i]
        local vis = UI.open and it.show
        if vis ~= it.vis then
            it.vis = vis
            pcall(function() it.d.Visible = vis end)
        end
        if vis and (moved or not it.placed) then
            pcall(function() it.d.Position = Vector2.new(wx + it.rx, wy + it.ry) end)
            it.placed = true
        end
    end
end

local function uiLoop()
    local mouse = nil
    local prevDown = false
    local prevKeys = {}
    local refreshAt = 0

    local function edge(vk)
        if not has.iskeypressed then return false end
        local d = iskeypressed(vk) == true
        local e = d and not prevKeys[vk]
        prevKeys[vk] = d
        return e
    end

    while S.running and not S.dead do
        pcall(function()
            if not mouse then
                local lp = Players.LocalPlayer
                if lp then
                    local ok, m = pcall(function() return lp:GetMouse() end)
                    if ok then mouse = m end
                end
            end
            local active = has.isrbxactive and isrbxactive() == true or true
            local toggled = edge(CFG.toggleKey)
            if toggled and active then
                UI.open = not UI.open
                S.uiDirty = true
            end
            local mdown = has.ismouse1pressed and ismouse1pressed() == true or false
            local hover = nil

            if UI.open and active and mouse then
                local now = os.clock()
                local mx, my = mouse.X, mouse.Y
                local inside = mx >= UI.x and mx < UI.x + WIN_W and my >= UI.y and my < UI.y + WIN_H
                if mdown and not prevDown and inside then
                    local rx, ry = mx - UI.x, my - UI.y
                    for i = #UI.buttons, 1, -1 do
                        local b = UI.buttons[i]
                        if b.on and rx >= b.rx and rx < b.rx + b.w and ry >= b.ry and ry < b.ry + b.h then
                            if b.fn then pcall(b.fn) end
                            break
                        end
                    end
                end
                if inside then
                    local rx, ry = mx - UI.x, my - UI.y
                    for i = #UI.buttons, 1, -1 do
                        local b = UI.buttons[i]
                        if b.on and rx >= b.rx and rx < b.rx + b.w and ry >= b.ry and ry < b.ry + b.h then
                            hover = b
                            break
                        end
                    end
                end
                if UI.hover ~= hover then
                    UI.hover = hover
                    S.uiDirty = true
                end
            elseif UI.hover ~= nil then
                UI.hover = nil
                S.uiDirty = true
            end
            prevDown = mdown

            if S.uiDirty and os.clock() - refreshAt >= 0.033 then
                refreshAt = os.clock()
                refreshUI()
            end
            placeUI()
        end)
        task.wait()
    end
end

local function tickLoop()
    local lastScan = 0
    while S.running and not S.dead do
        pcall(function()
            local now = os.clock()
            if now - lastScan >= 3 then
                lastScan = now
                scanAll()
                if S.status == "starting" then
                    setStatus(true, "%d weapons, %d skins - pick a weapon, then a skin", #S.weapons, #S.skins)
                end
            end
        end)
        task.wait(1)
    end
end

local function finalize()
    if S.dead then return end
    S.dead = true
    S.running = false
    for i = 1, #UI.items do
        pcall(function() UI.items[i].d:Destroy() end)
    end
    UI.items = {}
    log("stopped")
end

local function boot()
    if not has.Drawing then
        setStatus(false, "Matcha: Drawing API not available on this tier")
    end
    if not has.iskeypressed then
        log("iskeypressed not available - toggle key disabled")
    end
    pcall(loadPicks)
    pcall(loadCos)
    buildUI()
    task.spawn(uiLoop)
    task.spawn(tickLoop)
end

local API = {}
API.stop = function()
    if S.stopReq then return end
    S.stopReq = true
    finalize()
end
API.toggle = function()
    UI.open = not UI.open
    S.uiDirty = true
end
API.getLog = function()
    return table.concat(S.log, "\n")
end
API.version = "matcha-1"

_G.RivalsSkins = API
boot()
