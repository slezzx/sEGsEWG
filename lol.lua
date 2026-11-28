local PREV = _G.RivalsSkins
if PREV and PREV.stop then pcall(PREV.stop) end

local CFG = { toggleKey = 0xA1, dir = "rivals_skins", rows = 11, startOpen = true }
local Players = game:GetService("Players")
local O = { children = 0x70, parent = 0x60, name = 0x68, primary = 0x240, scale = 0x12c }

local S = {
    running = true, dead = false, stopReq = false,
    enabled = true, status = "waiting for match...", statusOk = true, uiDirty = true,
    desired = {}, applied = {},
    weapons = {}, skinIndex = {}, skinsByWeapon = {}, scannedFolders = {},
    root = nil, world = 0, log = {}, needsWork = 0,
    search = "", searchFocus = false,
}

local UI = { items = {}, buttons = {}, x = 280, y = 140, open = true, hover = nil, moved = true }

local function log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then msg = tostring(fmt) end
    local t = S.log
    t[#t + 1] = string.format("%.2f %s", os.clock(), msg)
    if #t > 150 then table.remove(t, 1) end
end

local function setStatus(ok, fmt, ...)
    local good, msg = pcall(string.format, fmt, ...)
    if not good then msg = tostring(fmt) end
    if S.status ~= msg or S.statusOk ~= ok then
        S.status = msg S.statusOk = ok S.uiDirty = true
    end
end

local function rp(a) return memory_read("uintptr", a) or 0 end
local function wp(a, v) memory_write("uintptr", a, v) end
local function rb(a) return memory_read("byte", a) or 0 end
local function okp(p) return p ~= nil and p > 0x10000 and p < 0x7FFFFFFFFFFF end
local function ptrOrZero(p) return p == 0 or okp(p) end

local FAST32 = false
do
    local dm = game.Address or 0
    if dm > 0x10000 then
        local same, nonzero = true, false
        for k = 0, 7 do
            local a = dm + k * 8
            local ok, v = pcall(memory_read, "uint", a)
            if not ok or type(v) ~= "number" then same = false break end
            if v ~= 0 then nonzero = true end
        end
        FAST32 = same and nonzero
    end
end

local readbuf = type(readbuffer) == "function" and readbuffer or nil
local function bytes(a, n)
    if readbuf then
        local ok, b = pcall(readbuf, a, n)
        if ok and type(b) == "string" and #b == n then return b end
    end
    local t = table.create(n)
    local i = 0
    if FAST32 then
        while i + 4 <= n do
            local w = memory_read("uint", a + i) or 0
            t[i+1] = string.char(w % 256)
            t[i+2] = string.char(math.floor(w / 256) % 256)
            t[i+3] = string.char(math.floor(w / 65536) % 256)
            t[i+4] = string.char(math.floor(w / 16777216) % 256)
            i += 4
        end
    end
    while i < n do t[i+1] = string.char(rb(a + i)) i += 1 end
    return table.concat(t)
end

local function stdstr(p)
    local size = rp(p + 0x10)
    local cap = rp(p + 0x18)
    if size == 0 or size > 128 or cap < size then return nil end
    local d = p
    if cap > 15 then d = rp(p) if not okp(d) then return nil end end
    return bytes(d, size)
end

local function nameFresh(inst)
    if not okp(inst) then return "" end
    local np = rp(inst + O.name)
    if not okp(np) then return "" end
    return stdstr(np) or ""
end

local function readVec(parent)
    if not okp(parent) then return nil end
    local start = rp(parent + O.children)
    if not okp(start) then return nil end
    local b, e, c = rp(start), rp(start + 8), rp(start + 16)
    if not okp(b) or e < b or c < e or (e - b) % 16 ~= 0 then return nil end
    local n = (e - b) / 16
    if n > 4096 then return nil end
    return { b = b, e = e, n = n }
end

local function kids(parent)
    local h = readVec(parent)
    if not h then return nil end
    local t = {}
    for i = 0, h.n - 1 do local p = rp(h.b + i * 16) if okp(p) then t[#t + 1] = p end end
    return t, h
end

local function findChild(parent, name)
    local list = kids(parent)
    if not list then return 0 end
    for i = 1, #list do if nameFresh(list[i]) == name then return list[i] end end
    return 0
end

local function parentOf(inst) if not okp(inst) then return 0 end return rp(inst + O.parent) end

local function swapContents(a, b)
    if not okp(a) or not okp(b) or a == b then return false end
    local cs = O.children
    local ca0, ca1 = rp(a + cs), rp(a + cs + 8)
    local cb0, cb1 = rp(b + cs), rp(b + cs + 8)
    if not okp(ca0) or not okp(cb0) or not ptrOrZero(ca1) or not ptrOrZero(cb1) then return false end
    local sa, sb = kids(a), kids(b)
    if not sa or not sb then return false end
    local par = O.parent
    wp(a + cs, cb0) wp(a + cs + 8, cb1)
    wp(b + cs, ca0) wp(b + cs + 8, ca1)
    for i = 1, #sb do wp(sb[i] + par, a) end
    for i = 1, #sa do wp(sa[i] + par, b) end
    local pp = O.primary
    local pa0, pa1 = rp(a + pp), rp(a + pp + 8)
    local pb0, pb1 = rp(b + pp), rp(b + pp + 8)
    if ptrOrZero(pa0) and ptrOrZero(pa1) and ptrOrZero(pb0) and ptrOrZero(pb1) then
        wp(a + pp, pb0) wp(a + pp + 8, pb1)
        wp(b + pp, pa0) wp(b + pp + 8, pa1)
    end
    local fa = memory_read("float", a + O.scale) or 0
    local fb = memory_read("float", b + O.scale) or 0
    if fa > 0 and fb > 0 and fa ~= fb then
        memory_write("float", a + O.scale, fb)
        memory_write("float", b + O.scale, fa)
    end
    return true
end

-- ===== ROOT DETECTION (robust) =====
local function resolve()
    local r = { datamodel = game.Address or 0, player = 0, scripts = 0, assets = 0, viewmodels = 0, weapons = 0 }
    local lp = Players.LocalPlayer
    r.player = lp and lp.Address or 0
    local sp = game:GetService("StarterPlayer")
    local spa = sp and sp.Address or 0
    if okp(r.player) then
        r.scripts = findChild(r.player, "PlayerScripts")
        r.assets = findChild(r.scripts, "Assets")
    end
    if r.assets == 0 and okp(spa) then
        r.scripts = findChild(spa, "StarterPlayerScripts")
        r.assets = findChild(r.scripts, "Assets")
    end
    r.viewmodels = findChild(r.assets, "ViewModels")
    r.weapons = findChild(r.viewmodels, "Weapons")
    return r
end

local function rootValid(r) return r ~= nil and r.viewmodels ~= 0 and r.weapons ~= 0 end

local function stillValid(r)
    if not rootValid(r) then return false end
    local lp = Players.LocalPlayer
    if r.datamodel ~= (game.Address or 0) then return false end
    if r.player ~= (lp and lp.Address or 0) then return false end
    if parentOf(r.weapons) ~= r.viewmodels then return false end
    if parentOf(r.viewmodels) ~= r.assets then return false end
    if nameFresh(r.viewmodels) ~= "ViewModels" then return false end
    return true
end

local CATEGORY = {}
local CATEGORIES = { "All", "Rifles", "Marksman", "Shotguns", "Pistols", "Heavy", "Melee", "Utility" }
do
    local function cat(name, list) for w in string.gmatch(list, "[^|]+") do CATEGORY[w] = name end end
    cat("Rifles", "Assault Rifle|Burst Rifle|Energy Rifle|Permafrost|Wildcat|Distortion|Gunblade|Paintball Gun|Flamethrower")
    cat("Marksman", "Sniper|Bow|Crossbow")
    cat("Shotguns", "Shotgun|Shorty")
    cat("Pistols", "Handgun|Energy Pistols|Revolver|Uzi|Spray|Flare Gun|Exogun|Slingshot|Warper|Daggers|Glass Cannon")
    cat("Heavy", "Minigun|RPG|Grenade Launcher")
    cat("Melee", "Knife|Katana|Fists|Battle Axe|Maul|Chainsaw|Scythe|Spear|Trowel|Riot Shield")
end

-- ===== SCAN =====
local function scanWeapons()
    local r = S.root
    if not rootValid(r) then return end
    local weapons = {}
    local wk = kids(r.weapons) or {}
    for i = 1, #wk do
        local n = nameFresh(wk[i])
        if n ~= "" and n ~= "Unobtainable" then weapons[#weapons + 1] = n end
    end
    table.sort(weapons)
    S.weapons = weapons
    S.scannedFolders = {}
    S.skinIndex = {}
    S.skinsByWeapon = {}
    S.uiDirty = true
    setStatus(true, "in match | %d weapons ready", #weapons)
end

local function scanFolder(folderName)
    if S.scannedFolders[folderName] then return end
    S.scannedFolders[folderName] = true
    local r = S.root
    if not rootValid(r) then return end
    local folder = findChild(r.viewmodels, folderName)
    if folder == 0 then folder = findChild(r.viewmodels, "Base" .. folderName) end
    if folder == 0 then S.skinsByWeapon[folderName] = {} S.uiDirty = true return end
    local sk = kids(folder) or {}
    local list = {}
    for i = 1, #sk do
        local name = nameFresh(sk[i])
        if name ~= "" then
            list[#list + 1] = name
            if not S.skinIndex[name] then
                S.skinIndex[name] = { name = name, folder = folderName, weapon = folderName }
            end
        end
    end
    table.sort(list)
    S.skinsByWeapon[folderName] = list
    S.uiDirty = true
end

-- ===== APPLY =====
local function restoreSwaps(weapon)
    local ap = S.applied[weapon]
    if not ap then return end
    if ap.a ~= 0 and rp(ap.a + O.children) == ap.vb and rp(ap.b + O.children) == ap.va then
        swapContents(ap.a, ap.b)
    end
    S.applied[weapon] = nil
end

local function apply(weapon, skinName)
    for w, ap in pairs(S.applied) do if ap.skin == skinName and w ~= weapon then restoreSwaps(w) end end
    restoreSwaps(weapon)
    local r = S.root
    if not rootValid(r) then setStatus(false, "join a match first") return false end
    local si = S.skinIndex[skinName]
    local folder = si and si.folder or weapon
    local skin = findChild(findChild(r.viewmodels, folder), skinName)
    if skin == 0 then skin = findChild(findChild(r.viewmodels, "Base" .. weapon), skinName) end
    if skin == 0 then setStatus(false, "%s not loaded", skinName) return false end
    local wep = findChild(r.weapons, weapon)
    if wep == 0 then setStatus(false, "%s not found", weapon) return false end
    local va = rp(wep + O.children)
    local vb = rp(skin + O.children)
    if not swapContents(wep, skin) then setStatus(false, "swap refused") return false end
    S.applied[weapon] = { skin = skinName, a = wep, b = skin, va = va, vb = vb }
    setStatus(true, "%s -> %s | respawn to see it", weapon, skinName)
    return true
end

local function restoreAll() for w in pairs(S.applied) do restoreSwaps(w) end end

local function savePicks()
    local names = {}
    for w in pairs(S.desired) do names[#names + 1] = w end
    table.sort(names)
    local parts = {}
    for i = 1, #names do parts[#parts + 1] = names[i] .. ":" .. S.desired[names[i]] end
    pcall(writefile, CFG.dir .. "/picks.txt", table.concat(parts, "|"))
end

local function loadPicks()
    if not isfile(CFG.dir .. "/picks.txt") then return end
    local ok, text = pcall(readfile, CFG.dir .. "/picks.txt")
    if not ok or type(text) ~= "string" then return end
    for item in string.gmatch(text, "[^|]+") do
        local c = string.find(item, ":", 1, true)
        if c and c > 1 and c < #item then S.desired[string.sub(item, 1, c - 1)] = string.sub(item, c + 1) end
    end
end

local function pick(weapon, name)
    if not weapon then return end
    if name == nil or name == "(default)" or S.desired[weapon] == name then
        if S.desired[weapon] == nil then return end
        S.desired[weapon] = nil
        restoreSwaps(weapon)
    else
        S.desired[weapon] = name
        apply(weapon, name)
    end
    S.uiDirty = true S.needsWork = 4
    savePicks()
end

local function clearAll() restoreAll() S.desired = {} S.uiDirty = true savePicks() end

-- ===== TICK (fast + robust detection) =====
local function tick()
    local dm = game.Address or 0
    if not okp(dm) then
        if rootValid(S.root) then restoreAll() S.root = nil S.weapons = {} S.skinsByWeapon = {} S.skinIndex = {} S.uiDirty = true end
        return
    end

    if S.world ~= dm then
        if S.world ~= 0 then
            restoreAll() S.applied = {}
            S.weapons, S.skinsByWeapon, S.skinIndex, S.scannedFolders = {}, {}, {}, {}
        end
        S.world = dm
        S.root = resolve()
        if rootValid(S.root) then
            scanWeapons()
        else
            setStatus(false, "waiting for ViewModels...")
        end
        return
    end

    if not stillValid(S.root) then
        if rootValid(S.root) then restoreAll() S.applied = {} end
        S.root = resolve()
        if rootValid(S.root) then
            scanWeapons()
        else
            if S.root then setStatus(false, "loading assets...") end
        end
        return
    end

    -- Re-apply any pending picks
    if S.enabled and S.needsWork > 0 then
        for w, skin in pairs(S.desired) do
            local ap = S.applied[w]
            if not ap or ap.skin ~= skin then apply(w, skin) end
        end
        S.needsWork = S.needsWork - 1
    end
end

-- ===== UI =====
local COL = {
    bg = Color3.fromRGB(13, 13, 15),
    surface = Color3.fromRGB(20, 20, 23),
    surfaceAlt = Color3.fromRGB(25, 25, 29),
    border = Color3.fromRGB(36, 36, 41),
    borderLight = Color3.fromRGB(55, 55, 62),
    rowHover = Color3.fromRGB(31, 31, 35),
    rowSel = Color3.fromRGB(38, 40, 44),
    pillActive = Color3.fromRGB(44, 52, 28),
    btn = Color3.fromRGB(28, 28, 32),
    btnHover = Color3.fromRGB(40, 40, 46),
    bright = Color3.fromRGB(248, 248, 252),
    text = Color3.fromRGB(200, 200, 210),
    dim = Color3.fromRGB(110, 110, 118),
    muted = Color3.fromRGB(75, 75, 82),
    accent = Color3.fromRGB(180, 225, 60),
    accentDim = Color3.fromRGB(100, 130, 35),
    warn = Color3.fromRGB(230, 180, 70),
    bad = Color3.fromRGB(220, 90, 90),
}

local WIN_W, WIN_H = 640, 460
local ROWS = CFG.rows
local ROW_H = 22
local TOP_H = 60
local BOX_Y = TOP_H + 46
local LIST_Y = BOX_Y + 24
local BOX_H = 24 + ROWS * ROW_H + 4
local LEFT_X, LEFT_W = 12, 220
local RIGHT_X, RIGHT_W = 244, 384
local CHAR_W = 7
local BOTTOM_Y = BOX_Y + BOX_H + 12

local function safeget(t, k) local ok, v = pcall(function() return t[k] end) return ok and v or nil end

local function mkSquare(rx, ry, w, h, color, z)
    local d = Drawing.new("Square")
    d.Filled = true d.Color = color d.Size = Vector2.new(w, h) d.Transparency = 1 d.ZIndex = z or 50 d.Visible = false
    local it = { d = d, rx = rx, ry = ry, w = w, h = h, show = true, vis = false, color = color, placed = false }
    UI.items[#UI.items + 1] = it return it
end

local function mkText(rx, ry, text, color, size, center)
    local d = Drawing.new("Text")
    d.Text = text
    d.Size = size or 13
    if Drawing.Fonts and Drawing.Fonts.UI then d.Font = Drawing.Fonts.UI end
    d.Color = color d.Outline = false d.Center = center or false d.Transparency = 1 d.ZIndex = 56 d.Visible = false
    local it = { d = d, rx = rx, ry = ry, show = true, vis = false, color = color, text = text, placed = false }
    UI.items[#UI.items + 1] = it return it
end

local function setText(it, s) if it.text ~= s then it.text = s pcall(function() it.d.Text = s end) end end
local function setColor(it, c) if it.color ~= c then it.color = c pcall(function() it.d.Color = c end) end end
local function setShow(it, b) it.show = b end
local function setRight(it, right, s) setText(it, s) local rx = right - #s * CHAR_W if it.rx ~= rx then it.rx = rx it.placed = false end end
local function fit(s, px) local n = math.floor(px / CHAR_W) if #s <= n then return s end return string.sub(s, 1, math.max(1, n - 2)) .. ".." end

local function textButton(rx, ry, label, fn)
    local b = { rx = rx - 6, ry = ry - 5, w = #label * CHAR_W + 12, h = 24, fn = fn, on = true, label = label }
    b.tx = mkText(rx, ry, label, COL.dim, 13)
    UI.buttons[#UI.buttons + 1] = b return b
end

local function pillButton(rx, ry, label, fn)
    local w = #label * CHAR_W + 22
    local b = { rx = rx, ry = ry, w = w, h = 26, fn = fn, on = true, pill = true, label = label }
    b.bg = mkSquare(rx, ry, w, 26, COL.surface, 52)
    b.tx = mkText(rx + 11, ry + 6, label, COL.text, 13)
    UI.buttons[#UI.buttons + 1] = b return b
end

local function makeRow(x, w, i, fn)
    local y = LIST_Y + (i - 1) * ROW_H
    local b = { rx = x + 2, ry = y, w = w - 4, h = ROW_H - 2, fn = fn, on = false, right = x + w - 14, textW = w - 30 }
    b.sq = mkSquare(x + 2, y, w - 4, ROW_H - 2, COL.rowHover, 53)
    b.bar = mkSquare(x + 2, y, 3, ROW_H - 2, COL.accent, 54)
    b.glow = mkSquare(x + 2, y, 3, ROW_H - 2, COL.accentDim, 53)
    b.tx = mkText(x + 14, y + 4, "", COL.text, 13)
    b.mark = mkText(x + w - 44, y + 4, "", COL.dim, 12)
    UI.buttons[#UI.buttons + 1] = b return b
end

local function makeBox(x, w)
    mkSquare(x - 1, BOX_Y - 1, w + 2, BOX_H + 2, COL.border, 51)
    mkSquare(x, BOX_Y, w, BOX_H, COL.surface, 52)
    mkSquare(x, BOX_Y, w, 24, COL.surfaceAlt, 53)
    mkSquare(x, BOX_Y + 23, w, 1, COL.border, 53)
end

local function buildUI()
    UI.cat, UI.wsel, UI.wpage, UI.spage, UI.wlist, UI.slist, UI.moved, UI.hover, UI.boxed = "All", nil, 1, 1, {}, {}, true, nil, {}

    mkSquare(0, 0, WIN_W, WIN_H, COL.bg, 48)
    mkSquare(1, 1, WIN_W - 2, WIN_H - 2, COL.border, 49)
    mkSquare(2, 2, WIN_W - 4, 3, COL.accent, 51)

    mkText(18, 14, "rivals", COL.bright, 18)
    mkText(18 + 7 * 9, 16, "skins", COL.accent, 15)
    UI.count = mkText(18 + 7 * 9 + 5 * 7 + 10, 18, "", COL.muted, 12)
    UI.titleHint = mkText(WIN_W - 96, 18, "[LAlt] toggle", COL.muted, 12)

    -- Search
    local searchY = 40
    UI.searchBg = mkSquare(16, searchY, WIN_W - 32, 24, COL.surfaceAlt, 52)
    UI.searchTx = mkText(26, searchY + 6, "search...", COL.muted, 13)
    UI.searchHit = { rx = 16, ry = searchY, w = WIN_W - 32, h = 24, on = true, fn = function() S.searchFocus = not S.searchFocus S.uiDirty = true end }
    UI.buttons[#UI.buttons + 1] = UI.searchHit

    -- Category pills
    UI.filters = {}
    local fx = 16
    local fy = TOP_H + 8
    for i = 1, 8 do
        local name = CATEGORIES[i]
        local label = string.lower(name)
        local bb = pillButton(fx, fy, label, function() UI.cat = name UI.wpage = 1 UI.moved = true S.uiDirty = true end)
        bb.name = name UI.filters[i] = bb
        fx += #label * CHAR_W + 22 + 6
    end

    makeBox(LEFT_X, LEFT_W)
    makeBox(RIGHT_X, RIGHT_W)
    UI.leftHead = mkText(LEFT_X + 14, BOX_Y + 7, "WEAPON", COL.dim, 11)
    UI.rightHead = mkText(RIGHT_X + 14, BOX_Y + 7, "SKIN", COL.dim, 11)

    local function pager(x, w, key)
        local right = x + w - 14
        local p = {}
        p.next = textButton(right - CHAR_W, BOX_Y + 7, ">", function()
            local list = key == "w" and UI.wlist or UI.slist
            local page = key == "w" and UI.wpage or UI.spage
            if page * ROWS >= #list then return end
            if key == "w" then UI.wpage += 1 else UI.spage += 1 end
            S.uiDirty = true
        end)
        p.text = mkText(right - 8 * CHAR_W, BOX_Y + 7, "1/1", COL.dim, 12)
        p.textRight = right - 2 * CHAR_W - 6
        p.prev = textButton(right - 10 * CHAR_W - 6, BOX_Y + 7, "<", function()
            local page = key == "w" and UI.wpage or UI.spage
            if page <= 1 then return end
            if key == "w" then UI.wpage -= 1 else UI.spage -= 1 end
            S.uiDirty = true
        end)
        return p
    end
    UI.wpager, UI.spager = pager(LEFT_X, LEFT_W, "w"), pager(RIGHT_X, RIGHT_W, "s")

    UI.wrows, UI.srows = {}, {}
    for i = 1, ROWS do
        UI.wrows[i] = makeRow(LEFT_X, LEFT_W, i, function()
            local w = UI.wlist[(UI.wpage - 1) * ROWS + i]
            if w then UI.wsel = w UI.spage = 1 S.uiDirty = true if not S.skinsByWeapon[w] then scanFolder(w) end end
        end)
        UI.srows[i] = makeRow(RIGHT_X, RIGHT_W, i, function()
            local s = UI.slist[(UI.spage - 1) * ROWS + i]
            if s and UI.wsel then pick(UI.wsel, s) end
        end)
    end

    UI.enable = { rx = 16, ry = BOTTOM_Y, w = 110, h = 28, on = true, fn = function()
        S.enabled = not S.enabled
        if not S.enabled then restoreAll() S.applied = {} end
        S.uiDirty = true S.needsWork = 4
    end }
    UI.enable.bg = mkSquare(16, BOTTOM_Y, 110, 28, COL.surface, 52)
    UI.enable.dot = mkSquare(26, BOTTOM_Y + 10, 8, 8, COL.accent, 54)
    UI.enable.tx = mkText(42, BOTTOM_Y + 7, "enabled", COL.text, 13)
    UI.buttons[#UI.buttons + 1] = UI.enable

    local labels = { { "clear", clearAll }, { "restore", function() if UI.wsel then pick(UI.wsel, "(default)") end end } }
    local bx = WIN_W - 16
    for i = #labels, 1, -1 do
        local w = #labels[i][1] * CHAR_W + 22
        bx -= w
        UI.boxed[i] = pillButton(bx, BOTTOM_Y, labels[i][1], labels[i][2])
        bx -= 6
    end

    mkSquare(16, BOTTOM_Y + 38, WIN_W - 32, 1, COL.border, 51)
    UI.dot = mkSquare(20, BOTTOM_Y + 50, 7, 7, COL.accent, 52)
    UI.statusLine = mkText(34, BOTTOM_Y + 46, "", COL.text, 13)

    local cam = workspace.CurrentCamera
    local vs = cam and safeget(cam, "ViewportSize")
    if vs and vs.X and vs.X > WIN_W and vs.Y > WIN_H then
        UI.x, UI.y = math.floor((vs.X - WIN_W) / 2), math.floor((vs.Y - WIN_H) / 2)
    end
end

local function styleRow(row, shown, hover, chosen, textColor)
    row.on = shown
    setShow(row.tx, shown) setShow(row.mark, shown) setShow(row.bar, shown and chosen) setShow(row.glow, false) setShow(row.sq, shown and (hover or chosen))
    if shown then
        setColor(row.sq, chosen and COL.rowSel or COL.rowHover)
        setColor(row.tx, textColor)
    end
end

local function stylePager(p, page, pages)
    local many = pages > 1
    p.prev.on, p.next.on = many, many
    setShow(p.prev.tx, many) setShow(p.next.tx, many) setShow(p.text, many)
    if many then
        setRight(p.text, p.textRight, page .. "/" .. pages)
        setColor(p.prev.tx, UI.hover == p.prev and COL.bright or COL.dim)
        setColor(p.next.tx, UI.hover == p.next and COL.bright or COL.dim)
    end
end

local function refreshUI()
    S.uiDirty = false

    -- Search
    if S.searchFocus then
        setText(UI.searchTx, S.search ~= "" and S.search or "search...")
        setColor(UI.searchTx, S.search ~= "" and COL.bright or COL.muted)
        setColor(UI.searchBg, COL.surface)
    else
        setText(UI.searchTx, S.search ~= "" and S.search or "search...")
        setColor(UI.searchTx, S.search ~= "" and COL.text or COL.muted)
        setColor(UI.searchBg, COL.surfaceAlt)
    end

    -- Filters
    for i = 1, #UI.filters do
        local b = UI.filters[i]
        local active = b.name == UI.cat
        setColor(b.bg, active and COL.pillActive or (UI.hover == b and COL.btnHover or COL.surface))
        setColor(b.tx, active and COL.bright or (UI.hover == b and COL.text or COL.dim))
    end

    setText(UI.count, #S.weapons .. "w | " .. #S.weapons .. "s")

    -- Weapon list
    local wl = {}
    local searchLower = S.search ~= "" and string.lower(S.search) or nil
    for i = 1, #S.weapons do
        local w = S.weapons[i]
        local cat = CATEGORY[w] or "Utility"
        local catOk = UI.cat == "All" or cat == UI.cat
        local searchOk = not searchLower or string.find(string.lower(w), searchLower, 1, true) ~= nil
        if catOk and searchOk then wl[#wl + 1] = w end
    end
    UI.wlist = wl
    local wpages = math.max(1, math.ceil(#wl / ROWS))
    UI.wpage = math.clamp(UI.wpage, 1, wpages)

    for i = 1, ROWS do
        local idx = (UI.wpage - 1) * ROWS + i
        local w = wl[idx]
        local row = UI.wrows[i]
        local selected = w ~= nil and w == UI.wsel
        local hover = UI.hover == row
        styleRow(row, w ~= nil, hover, selected, selected and COL.bright or COL.text)
        if w then
            local d = S.desired[w]
            local mark = d or ""
            if d then setColor(row.mark, COL.accent) else setColor(row.mark, COL.muted) end
            setRight(row.mark, row.right, fit(mark, 80))
            setText(row.tx, fit(w, row.textW - (#mark > 0 and 60 or 0)))
        end
    end
    stylePager(UI.wpager, UI.wpage, wpages)

    -- Skin list
    local sel = UI.wsel
    local sl = {}
    if sel then
        sl[1] = "(default)"
        local list = S.skinsByWeapon[sel] or {}
        for i = 1, #list do
            if list[i] ~= sel then
                local searchOk = not searchLower or string.find(string.lower(list[i]), searchLower, 1, true) ~= nil
                if searchOk then sl[#sl + 1] = list[i] end
            end
        end
    end
    UI.slist = sl
    local spages = math.max(1, math.ceil(#sl / ROWS))
    UI.spage = math.clamp(UI.spage, 1, spages)

    if sel then
        local d = S.desired[sel]
        setText(UI.rightHead, fit(string.upper(sel) .. " | " .. (d or "default"), RIGHT_W - 30))
    else
        setText(UI.rightHead, "SKIN")
    end

    for i = 1, ROWS do
        local idx = (UI.spage - 1) * ROWS + i
        local s = sl[idx]
        local row = UI.srows[i]
        local d = sel and S.desired[sel] or nil
        local chosen = s ~= nil and ((s == "(default)" and d == nil) or s == d)
        local hover = UI.hover == row
        styleRow(row, s ~= nil, hover, chosen, chosen and COL.bright or COL.text)
        if s then
            local mark = (s ~= "(default)" and s == d) and "ON" or ""
            setColor(row.mark, COL.accent)
            setRight(row.mark, row.right, mark)
            setText(row.tx, fit(s, row.textW - (#mark > 0 and 40 or 0)))
        end
    end
    stylePager(UI.spager, UI.spage, spages)

    -- Bottom
    setShow(UI.enable.dot, S.enabled)
    setColor(UI.enable.bg, UI.hover == UI.enable and COL.btnHover or COL.surface)
    setColor(UI.enable.tx, UI.hover == UI.enable and COL.bright or COL.text)
    for i = 1, #UI.boxed do
        local b = UI.boxed[i]
        setColor(b.bg, UI.hover == b and COL.btnHover or COL.surface)
        setColor(b.tx, UI.hover == b and COL.bright or COL.text)
    end

    setText(UI.statusLine, fit(S.status or "", WIN_W - 56))
    setColor(UI.dot, S.statusOk and COL.accent or COL.bad)
end

local function placeUI()
    local moved = UI.moved
    UI.moved = false
    for i = 1, #UI.items do
        local it = UI.items[i]
        local vis = UI.open and it.show
        if vis and (moved or not it.placed) then
            it.d.Position = Vector2.new(UI.x + it.rx, UI.y + it.ry)
            it.placed = true
        elseif moved then it.placed = false end
        if vis ~= it.vis then it.vis = vis it.d.Visible = vis end
    end
end

local function uiLoop()
    local mouse, prevDown, prevKeys, refreshAt = nil, false, {}, 0
    local dragging, dox, doy = false, 0, 0
    local BACKSPACE = 0x08

    local function edge(vk)
        local d = iskeypressed(vk) == true
        local e = d and not prevKeys[vk]
        prevKeys[vk] = d
        return e
    end

    while S.running and not S.dead do
        pcall(function()
            if not mouse then
                local lp = Players.LocalPlayer
                mouse = lp and lp:GetMouse()
                if not mouse then return end
            end
            local active = isrbxactive() == true
            local toggled = edge(CFG.toggleKey)
            if toggled and active then UI.open = not UI.open S.uiDirty = true S.searchFocus = false end

            -- Search input
            if S.searchFocus and active then
                for c = 0x41, 0x5A do
                    if edge(c) then
                        local ch = string.char(c)
                        if not iskeypressed(0xA0) then ch = string.lower(ch) end
                        S.search = S.search .. ch
                        S.uiDirty = true
                    end
                end
                for c = 0x30, 0x39 do
                    if edge(c) then S.search = S.search .. string.char(c) S.uiDirty = true end
                end
                if edge(0x20) then S.search = S.search .. " " S.uiDirty = true end
                if edge(BACKSPACE) then S.search = string.sub(S.search, 1, -2) S.uiDirty = true end
                if edge(0x1B) then S.searchFocus = false S.search = "" S.uiDirty = true end
            end

            local mdown = ismouse1pressed() == true
            local hover = nil
            local mx, my = mouse.X, mouse.Y
            local inside = mx >= UI.x and mx < UI.x + WIN_W and my >= UI.y and my < UI.y + WIN_H

            if UI.open and active then
                if not dragging and mdown and not prevDown and inside then
                    local rx, ry = mx - UI.x, my - UI.y
                    if ry < 34 then dragging, dox, doy = true, rx, ry end
                end
                if dragging and mdown then
                    local nx, ny = mx - dox, my - doy
                    if UI.x ~= nx or UI.y ~= ny then UI.x, UI.y, UI.moved = nx, ny, true end
                elseif dragging and not mdown then dragging = false end

                if not dragging then
                    if mdown and not prevDown and inside then
                        local rx, ry = mx - UI.x, my - UI.y
                        for i = #UI.buttons, 1, -1 do
                            local b = UI.buttons[i]
                            if b.on and rx >= b.rx and rx < b.rx + b.w and ry >= b.ry and ry < b.ry + b.h then
                                if b.fn then pcall(b.fn) end
                                break
                            end
                        end
                        -- Click outside search closes it
                        if inside then
                            local rx2, ry2 = mx - UI.x, my - UI.y
                            if not (rx2 >= 16 and rx2 < 16 + WIN_W - 32 and ry2 >= 40 and ry2 < 64) then
                                if S.searchFocus and S.search == "" then S.searchFocus = false S.uiDirty = true end
                            end
                        end
                    end
                    if inside then
                        local rx, ry = mx - UI.x, my - UI.y
                        for i = #UI.buttons, 1, -1 do
                            local b = UI.buttons[i]
                            if b.on and rx >= b.rx and rx < b.rx + b.w and ry >= b.ry and ry < b.ry + b.h then hover = b break end
                        end
                    end
                end
            end

            if UI.hover ~= hover then UI.hover = hover S.uiDirty = true end
            prevDown = mdown

            if S.uiDirty and os.clock() - refreshAt >= 0.033 then refreshAt = os.clock() refreshUI() end
            placeUI()
        end)
        task.wait()
    end
end

pcall(loadPicks)
task.spawn(function() buildUI() S.uiDirty = true end)
task.spawn(function()
    while S.running and not S.dead do
        pcall(tick)
        task.wait(S.needsWork > 0 and 0.2 or 0.5)
    end
end)
task.spawn(uiLoop)

local API = {}
API.stop = function() if S.stopReq then return end S.stopReq = true S.dead = true S.running = false restoreAll() for i = 1, #UI.items do pcall(function() UI.items[i].d:Remove() end) end end
API.toggle = function() UI.open = not UI.open S.uiDirty = true end
API.getLog = function() return table.concat(S.log, "\n") end

_G.RivalsSkins = API
