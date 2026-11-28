local PREV = _G.RivalsSkins
if PREV and PREV.stop then pcall(PREV.stop) end

local CFG = {
    toggleKey = 0xA1,
    dir = "rivals_skins",
    rows = 14,
    startOpen = true,
}

local Players = game:GetService("Players")

local O = { children = 0x70, parent = 0x60, name = 0x68, primary = 0x240, scale = 0x12c }

local S = {
    running = true, dead = false, stopReq = false,
    enabled = true, status = "starting", statusOk = true, uiDirty = true,
    desired = {}, applied = {},
    weapons = {}, skins = {}, skinIndex = {}, skinsByWeapon = {},
    root = nil, world = 0, log = {}, needsWork = 0,
}

local UI = { items = {}, buttons = {}, x = 240, y = 120, open = true, hover = nil, moved = true }

local function log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then msg = tostring(fmt) end
    local t = S.log
    t[#t + 1] = string.format("%.1f %s", os.clock(), msg)
    if #t > 200 then table.remove(t, 1) end
end

local function setStatus(ok, fmt, ...)
    local good, msg = pcall(string.format, fmt, ...)
    if not good then msg = tostring(fmt) end
    if S.status ~= msg or S.statusOk ~= ok then
        S.status = msg; S.statusOk = ok; S.uiDirty = true
    end
end

-- ============ MEMORY PRIMITIVES ============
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
    for i = 0, h.n - 1 do
        local p = rp(h.b + i * 16)
        if okp(p) then t[#t + 1] = p end
    end
    return t, h
end

local function findChild(parent, name)
    local list = kids(parent)
    if not list then return 0 end
    for i = 1, #list do
        if nameFresh(list[i]) == name then return list[i] end
    end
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

    wp(a + cs, cb0) wp(a + cs + 8, cb1)
    wp(b + cs, ca0) wp(b + cs + 8, ca1)
    for i = 1, #sb do wp(sb[i] + O.parent, a) end
    for i = 1, #sa do wp(sa[i] + O.parent, b) end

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

-- ============ RESOLVE ROOT ============
local function resolve()
    local r = { datamodel = game.Address or 0, player = 0, scripts = 0, assets = 0, viewmodels = 0, weapons = 0 }
    local lp = Players.LocalPlayer
    r.player = lp and lp.Address or 0
    local spa = game:GetService("StarterPlayer").Address or 0
    if okp(r.player) then
        r.scripts = findChild(r.player, "PlayerScripts")
        r.assets = findChild(r.scripts, "Assets")
    end
    if r.assets == 0 then
        r.scripts = findChild(spa, "StarterPlayerScripts")
        r.assets = findChild(r.scripts, "Assets")
    end
    r.viewmodels = findChild(r.assets, "ViewModels")
    r.weapons = findChild(r.viewmodels, "Weapons")
    return r
end

local function rootValid(r) return r ~= nil and r.viewmodels ~= 0 and r.weapons ~= 0 end

-- ============ CATALOG SCAN (one pass, no getgc) ============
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

local function scan()
    local r = S.root
    if not rootValid(r) then return end
    local weapons, skins = {}, {}

    local wk = kids(r.weapons) or {}
    local wset = {}
    for i = 1, #wk do
        local n = nameFresh(wk[i])
        if n ~= "" and n ~= "Unobtainable" then
            weapons[#weapons + 1] = n
            wset[n] = true
        end
    end
    table.sort(weapons)

    -- Single pass over folders, collecting children directly without recursion into skin folders
    local folders = kids(r.viewmodels) or {}
    local seenSkin = {}
    for f = 1, #folders do
        local fname = nameFresh(folders[f])
        if fname ~= "" and fname ~= "Weapons" and fname ~= "WIP" and fname ~= "Unobtainable" then
            local skinKids = kids(folders[f]) or {}
            for i = 1, #skinKids do
                local sname = nameFresh(skinKids[i])
                if sname ~= "" then
                    local key = fname .. "/" .. sname
                    if not seenSkin[key] then
                        seenSkin[key] = true
                        skins[#skins + 1] = { name = sname, folder = fname, weapon = wset[fname] and fname or "" }
                    end
                end
            end
        end
    end

    table.sort(skins, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.folder < b.folder
    end)

    local index, byWeapon = {}, {}
    for i = 1, #skins do
        if not index[skins[i].name] then index[skins[i].name] = skins[i] end
        local w = skins[i].weapon
        if w ~= "" then
            local t = byWeapon[w]
            if not t then t = {} byWeapon[w] = t end
            t[#t + 1] = skins[i].name
        end
    end

    S.weapons, S.skins, S.skinIndex, S.skinsByWeapon = weapons, skins, index, byWeapon
    S.uiDirty = true
    setStatus(true, "%d weapons, %d skins - pick a weapon, then a skin", #weapons, #skins)
end

-- ============ APPLY (model swap only) ============
local function restoreSwaps(weapon)
    local ap = S.applied[weapon]
    if not ap then return end
    if ap.a ~= 0 and rp(ap.a + O.children) == ap.vb and rp(ap.b + O.children) == ap.va then
        swapContents(ap.a, ap.b)
    end
    S.applied[weapon] = nil
end

local function apply(weapon, skinName)
    local info = S.skinIndex[skinName]
    if not info then setStatus(false, "%s is not loaded yet", skinName) return false end

    -- Kick any existing application of the same skin on another weapon
    for w, ap in pairs(S.applied) do
        if ap.skin == skinName and w ~= weapon then restoreSwaps(w) end
    end
    restoreSwaps(weapon)

    local r = S.root
    local wep = findChild(r.weapons, weapon)
    if wep == 0 then setStatus(false, "%s template not found", weapon) return false end
    local skin = findChild(findChild(r.viewmodels, info.folder), skinName)
    if skin == 0 then setStatus(false, "%s is not loaded yet", skinName) return false end

    local va = rp(wep + O.children)
    local vb = rp(skin + O.children)
    if not swapContents(wep, skin) then
        setStatus(false, "%s: the client refused the swap", skinName)
        return false
    end
    S.applied[weapon] = { skin = skinName, a = wep, b = skin, va = va, vb = vb }
    setStatus(true, "%s on %s - respawn to see it", skinName, weapon)
    return true
end

local function restoreAll()
    local names = {}
    for w in pairs(S.applied) do names[#names + 1] = w end
    for i = 1, #names do restoreSwaps(names[i]) end
end

-- ============ STATE PERSISTENCE ============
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
        if c and c > 1 and c < #item then
            S.desired[string.sub(item, 1, c - 1)] = string.sub(item, c + 1)
        end
    end
end

-- ============ PICK HANDLERS ============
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
    S.uiDirty = true
    S.needsWork = 10
    savePicks()
end

local function clearAll()
    for w in pairs(S.applied) do restoreSwaps(w) end
    S.desired = {}
    S.uiDirty = true
    savePicks()
end

-- ============ BACKGROUND TICK (mostly idle) ============
local tickAt = 0
local function tick()
    local dm = game.Address or 0
    if not okp(dm) then
        if rootValid(S.root) then restoreAll() S.root = nil end
        return
    end

    if dm ~= S.world then
        if S.world ~= 0 then
            restoreAll()
            S.applied = {}
        end
        S.world = dm
        S.root = resolve()
        S.needsWork = 10
        if rootValid(S.root) then scan()
        else setStatus(false, "Join a match.") end
        return
    end

    -- Cheap re-resolve if the viewmodels tree was rebuilt
    if rootValid(S.root) then
        if parentOf(S.root.weapons) ~= S.root.viewmodels or nameFresh(S.root.viewmodels) ~= "ViewModels" then
            restoreAll()
            S.applied = {}
            S.root = resolve()
            if rootValid(S.root) then scan() else S.root = nil end
        end
    elseif okp(S.root and S.root.assets) then
        S.root = resolve()
        if rootValid(S.root) then scan() end
    end

    -- If user has picks and they aren't applied yet, apply them
    if S.enabled and S.needsWork > 0 then
        for w, skin in pairs(S.desired) do
            local ap = S.applied[w]
            if not ap or ap.skin ~= skin then
                apply(w, skin)
            end
        end
        S.needsWork = S.needsWork - 1
    end
end

-- ============ UI ============
local COL = {
    black = Color3.fromRGB(0, 0, 0), edge = Color3.fromRGB(44, 44, 44), bg = Color3.fromRGB(17, 17, 17),
    box = Color3.fromRGB(22, 22, 22), rowHover = Color3.fromRGB(30, 30, 30), rowSel = Color3.fromRGB(35, 35, 35),
    btn = Color3.fromRGB(28, 28, 28), btnHover = Color3.fromRGB(38, 38, 38), bright = Color3.fromRGB(235, 235, 235),
    text = Color3.fromRGB(190, 190, 190), dim = Color3.fromRGB(105, 105, 105), accent = Color3.fromRGB(154, 197, 39),
    warn = Color3.fromRGB(206, 164, 62), bad = Color3.fromRGB(214, 86, 86),
}
local WIN_W, WIN_H, ROWS, ROW_H, BOX_Y = 600, 414, CFG.rows, 18, 56
local LIST_Y = BOX_Y + 22
local BOX_H = 22 + ROWS * ROW_H + 4
local LEFT_X, LEFT_W, RIGHT_X, RIGHT_W, CHAR_W = 10, 190, 208, 382, 7

local function safeget(t, k) local ok, v = pcall(function() return t[k] end) return ok and v or nil end

local function mkSquare(rx, ry, w, h, color, z)
    local d = Drawing.new("Square")
    d.Filled = true d.Color = color d.Size = Vector2.new(w, h) d.Transparency = 1 d.ZIndex = z or 50 d.Visible = false
    local it = { d = d, rx = rx, ry = ry, w = w, h = h, show = true, vis = false, color = color, placed = false }
    UI.items[#UI.items + 1] = it return it
end
local function mkText(rx, ry, text, color)
    local d = Drawing.new("Text")
    d.Text = text d.Size = 13
    if Drawing.Fonts and Drawing.Fonts.UI then d.Font = Drawing.Fonts.UI end
    d.Color = color d.Outline = false d.Center = false d.Transparency = 1 d.ZIndex = 56 d.Visible = false
    local it = { d = d, rx = rx, ry = ry, show = true, vis = false, color = color, text = text, placed = false }
    UI.items[#UI.items + 1] = it return it
end
local function setText(it, s) if it.text ~= s then it.text = s pcall(function() it.d.Text = s end) end end
local function setColor(it, c) if it.color ~= c then it.color = c pcall(function() it.d.Color = c end) end end
local function setShow(it, b) it.show = b end
local function setRight(it, right, s) setText(it, s) local rx = right - #s * CHAR_W if it.rx ~= rx then it.rx = rx it.placed = false end end
local function fit(s, px) local n = math.floor(px / CHAR_W) if #s <= n then return s end return string.sub(s, 1, math.max(1, n - 2)) .. ".." end

local function textButton(rx, ry, label, fn)
    local b = { rx = rx - 5, ry = ry - 4, w = #label * CHAR_W + 10, h = 21, fn = fn, on = true, label = label }
    b.tx = mkText(rx, ry, label, COL.dim) UI.buttons[#UI.buttons + 1] = b return b
end
local function boxButton(rx, ry, label, fn)
    local w = #label * CHAR_W + 20
    local b = { rx = rx, ry = ry, w = w, h = 20, fn = fn, on = true, boxed = true }
    b.edge = mkSquare(rx, ry, w, 20, COL.edge, 52) b.sq = mkSquare(rx + 1, ry + 1, w - 2, 18, COL.btn, 53) b.tx = mkText(rx + 10, ry + 3, label, COL.text)
    UI.buttons[#UI.buttons + 1] = b return b
end
local function makeRow(x, w, i, fn)
    local y = LIST_Y + (i - 1) * ROW_H
    local b = { rx = x + 1, ry = y, w = w - 2, h = ROW_H, fn = fn, on = false, right = x + w - 10, textW = w - 20 }
    b.sq = mkSquare(x + 1, y, w - 2, ROW_H, COL.rowHover, 53) b.bar = mkSquare(x + 1, y, 2, ROW_H, COL.accent, 54)
    b.tx = mkText(x + 10, y + 2, "", COL.text) b.mark = mkText(x + w - 40, y + 2, "", COL.dim)
    UI.buttons[#UI.buttons + 1] = b return b
end
local function makeBox(x, w)
    mkSquare(x, BOX_Y, w, BOX_H, COL.edge, 51) mkSquare(x + 1, BOX_Y + 1, w - 2, BOX_H - 2, COL.box, 52) mkSquare(x + 1, BOX_Y + 19, w - 2, 1, COL.edge, 53)
end

local function buildUI()
    UI.cat, UI.wsel, UI.wpage, UI.spage, UI.wlist, UI.slist, UI.moved, UI.hover, UI.boxed = "All", nil, 1, 1, {}, {}, true, nil, {}
    mkSquare(0, 0, WIN_W, WIN_H, COL.black, 48) mkSquare(1, 1, WIN_W - 2, WIN_H - 2, COL.edge, 49) mkSquare(2, 2, WIN_W - 4, WIN_H - 4, COL.bg, 50) mkSquare(2, 2, WIN_W - 4, 2, COL.accent, 51)
    mkText(12, 12, "rivals", COL.bright) mkText(12 + 7 * CHAR_W, 12, "skinchanger", COL.accent)

    UI.modes = {}
    local mx = WIN_W - 12
    local label = "skins"
    mx -= #label * CHAR_W
    local b = textButton(mx, 12, label, function() UI.cat = "All" S.uiDirty = true end)
    b.cat, b.line = "All", mkSquare(mx, 27, #label * CHAR_W, 1, COL.accent, 52)
    UI.modes[#UI.modes + 1] = b

    UI.filters = {}
    local fx = 12
    for i = 2, 8 do
        local name = CATEGORIES[i]
        local lbl = string.lower(name)
        local bb = textButton(fx, 36, lbl, function() UI.cat = name UI.wpage = 1 S.uiDirty = true end)
        bb.name = name UI.filters[#UI.filters + 1] = bb
        fx += #lbl * CHAR_W + 14
    end
    UI.hint = mkText(12, 36, "", COL.dim)
    makeBox(LEFT_X, LEFT_W) makeBox(RIGHT_X, RIGHT_W)
    UI.leftHead = mkText(LEFT_X + 10, BOX_Y + 4, "weapon", COL.dim) UI.rightHead = mkText(RIGHT_X + 10, BOX_Y + 4, "", COL.dim)

    local function pager(x, w, key)
        local right = x + w - 10
        local p = {}
        p.next = textButton(right - CHAR_W, BOX_Y + 4, ">", function()
            local list = key == "w" and UI.wlist or UI.slist local page = key == "w" and UI.wpage or UI.spage
            if page * ROWS >= #list then return end
            if key == "w" then UI.wpage += 1 else UI.spage += 1 end
            S.uiDirty = true
        end)
        p.text = mkText(right - 7 * CHAR_W, BOX_Y + 4, "1/1", COL.dim) p.textRight = right - 2 * CHAR_W - 4
        p.prev = textButton(right - 9 * CHAR_W - 4, BOX_Y + 4, "<", function()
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
            if w then UI.wsel = w UI.spage = 1 S.uiDirty = true end
        end)
        UI.srows[i] = makeRow(RIGHT_X, RIGHT_W, i, function()
            local s = UI.slist[(UI.spage - 1) * ROWS + i]
            if s and UI.wsel then pick(UI.wsel, s) end
        end)
    end

    local by = BOX_Y + BOX_H + 10
    UI.enable = { rx = 10, ry = by, w = 11 + 8 + 7 * CHAR_W, h = 20, on = true, fn = function()
        S.enabled = not S.enabled
        if not S.enabled then restoreAll() S.applied = {} end
        S.uiDirty = true S.needsWork = 10
    end }
    mkSquare(10, by + 4, 11, 11, COL.edge, 52) mkSquare(11, by + 5, 9, 9, COL.box, 53)
    UI.enable.fill = mkSquare(12, by + 6, 7, 7, COL.accent, 54) UI.enable.tx = mkText(10 + 11 + 8, by + 3, "enabled", COL.text)
    UI.buttons[#UI.buttons + 1] = UI.enable

    local labels = { { "clear all", clearAll }, { "restore", function() if UI.wsel then pick(UI.wsel, "(default)") end end } }
    local bx = WIN_W - 10
    for i = 1, #labels do local w = #labels[i][1] * CHAR_W + 20 bx -= w UI.boxed[#UI.boxed + 1] = boxButton(bx, by, labels[i][1], labels[i][2]) bx -= 6 end
    mkSquare(10, by + 30, WIN_W - 20, 1, COL.edge, 51) UI.dot = mkSquare(12, by + 43, 5, 5, COL.accent, 52)
    UI.status1 = mkText(24, by + 38, "", COL.text) UI.status2 = mkText(24, by + 53, "", COL.text)

    local cam = workspace.CurrentCamera
    local vs = cam and safeget(cam, "ViewportSize")
    if vs and vs.X and vs.X > WIN_W and vs.Y > WIN_H then UI.x, UI.y = math.floor((vs.X - WIN_W) / 2), math.floor((vs.Y - WIN_H) / 2) end
end

local function styleRow(row, shown, hover, chosen, textColor)
    row.on = shown
    setShow(row.tx, shown) setShow(row.mark, shown) setShow(row.bar, shown and chosen) setShow(row.sq, shown and (hover or chosen))
    if shown then setColor(row.sq, chosen and COL.rowSel or COL.rowHover) setColor(row.tx, textColor) end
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
    local wl = {}
    for i = 1, #S.weapons do
        local w = S.weapons[i]
        local cat = CATEGORY[w] or "Utility"
        if UI.cat == "All" or cat == UI.cat then wl[#wl + 1] = w end
    end
    UI.wlist = wl
    local wpages = math.max(1, math.ceil(#wl / ROWS))
    UI.wpage = math.clamp(UI.wpage, 1, wpages)

    for i = 1, #UI.filters do
        local b = UI.filters[i]
        setColor(b.tx, b.name == UI.cat and COL.accent or (UI.hover == b and COL.text or COL.dim))
    end
    setText(UI.leftHead, "weapon")

    for i = 1, ROWS do
        local idx = (UI.wpage - 1) * ROWS + i
        local w = wl[idx]
        local row = UI.wrows[i]
        local selected = w ~= nil and w == UI.wsel
        local hover = UI.hover == row
        styleRow(row, w ~= nil, hover, selected, selected and COL.bright or COL.text)
        if w then
            local d = S.desired[w]
            local mark = d and "on" or ""
            if d then setColor(row.mark, COL.accent) end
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
        if list then
            for i = 1, #list do if list[i] ~= sel then sl[#sl + 1] = list[i] end end
        end
    end
    UI.slist = sl
    local spages = math.max(1, math.ceil(#sl / ROWS))
    UI.spage = math.clamp(UI.spage, 1, spages)

    if sel then
        setText(UI.rightHead, fit("skin  /  pick for " .. string.lower(sel), RIGHT_W - 20 - (spages > 1 and 11 * CHAR_W or 0)))
    else
        setText(UI.rightHead, "skin")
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
            local mark = (s ~= "(default)" and s == d) and "on" or ""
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
        setColor(b.sq, UI.hover == b and COL.btnHover or COL.btn) setColor(b.tx, UI.hover == b and COL.bright or COL.text)
    end

    local st = S.status or ""
    local max = math.floor((WIN_W - 36) / CHAR_W)
    local a, b2 = st, ""
    if #st > max then
        local cut = max
        for i = max, math.floor(max / 2), -1 do if string.sub(st, i, i) == " " then cut = i break end end
        a, b2 = string.sub(st, 1, cut), fit(string.sub(st, cut + 1), WIN_W - 36)
    end
    setText(UI.status1, a) setText(UI.status2, b2)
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

    local function edge(vk)
        local d = iskeypressed(vk) == true
        local e = d and not prevKeys[vk]
        prevKeys[vk] = d
        return e
    end

    while S.running and not S.dead do
        local ok = pcall(function()
            if not mouse then
                local lp = Players.LocalPlayer
                mouse = lp and lp:GetMouse()
                if not mouse then return end
            end
            local active = isrbxactive() == true
            local toggled = edge(CFG.toggleKey)
            if toggled and active then UI.open = not UI.open S.uiDirty = true end
            local mdown = ismouse1pressed() == true
            local hover = nil
            local mx, my = mouse.X, mouse.Y
            local inside = mx >= UI.x and mx < UI.x + WIN_W and my >= UI.y and my < UI.y + WIN_H

            if UI.open and active then
                if not dragging and mdown and not prevDown and inside then
                    local rx, ry = mx - UI.x, my - UI.y
                    if ry < 40 then dragging, dox, doy = true, rx, ry end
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

-- ============ BOOT ============
pcall(loadPicks)
task.spawn(function() buildUI() S.uiDirty = true end)
task.spawn(function()
    while S.running and not S.dead do
        local ok, err = pcall(tick)
        if not ok then log("tick: %s", tostring(err)) end
        task.wait(0.5)
    end
end)
task.spawn(uiLoop)

local API = {}
API.stop = function() if S.stopReq then return end S.stopReq = true S.dead = true S.running = false restoreAll() for i = 1, #UI.items do pcall(function() UI.items[i].d:Remove() end) end end
API.toggle = function() UI.open = not UI.open S.uiDirty = true end
API.getLog = function() return table.concat(S.log, "\n") end

_G.RivalsSkins = API
