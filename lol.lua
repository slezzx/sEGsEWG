local PREV = _G.RivalsSkins
if PREV and PREV.stop then pcall(PREV.stop) end

local CFG = {
    toggleKey = 0xA1, -- Right Shift
    dir = "rivals_skins",
    allowMisfit = true,
    rows = 14,
    startOpen = false,
}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local O = { children = 0x70, parent = 0x60, name = 0x68, primary = 0x240, scale = 0x12c, loaded = 0x130 }
local L = { gcTT = 1, strLen = 0x14, strText = 0x18, tMask = 7, tLsz = 4, tSizeArr = 8, tArr = 0x20, tNode = 0x28 }

local S = {
    running = true, dead = false, stopReq = false, inTick = false,
    enabled = true, wasEnabled = false, status = "starting", statusOk = true,
    uiDirty = true, desired = {}, desiredChanged = false, picksPending = false,
    queue = {}, applied = {}, over = {}, retry = {}, defRetry = {}, defFails = {},
    unsafe = {}, equipped = {}, invWeapons = {}, weapons = {}, skins = {},
    skinIndex = {}, skinsByWeapon = {}, folders = {}, root = nil,
    offsetsOk = false, rootValidated = false, loadedOk = false, world = 0,
    journalChecked = false, journalDirty = false, fpB = 0, fpE = 0,
    donors = nil, donorsAt = 0, donorMissed = false, donorRetry = false,
    catalogGrew = false, learned = {}, ownersTried = false, ownerTries = 0,
    ownersRetryAt = nil, needsWork = 0, nameGen = 0, scanAt = 0,
    defIndex = nil, defPreloaded = false, defRefs = nil,
    offsetFails = 0,
}

local Core, Cos, Defs = {}, {}, {}
S.cos = {
    desired = { charm = {}, finisher = {} },
    applied = { charm = {}, finisher = {} },
    lists = { charm = {}, finisher = {} },
    cache = {}, retry = {},
}

local UI = {
    x = 240, y = 120,
    open = CFG.startOpen,
    moved = true,
    cat = "All",
    sel = nil,
    leftScroll = 0,
    rightScroll = 0,
    search = "",
    searchFocused = false,
    onlyEquipped = false,
    dragging = false,
    dragOX = 0, dragOY = 0,
    hoverId = nil,
    leftItems = {},
    rightItems = {},
    hitboxes = {},
    prevMouse1 = false,
    prevKeys = {},
}

local logBuf = {}
local function log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then msg = tostring(fmt) end
    logBuf[#logBuf + 1] = string.format("%.1f %s", os.clock(), msg)
    if #logBuf > 200 then table.remove(logBuf, 1) end
end

local function setStatus(ok, fmt, ...)
    local good, msg = pcall(string.format, fmt, ...)
    if not good then msg = tostring(fmt) end
    if S.status ~= msg or S.statusOk ~= ok then
        S.status, S.statusOk, S.uiDirty = msg, ok, true
    end
end

local function okp(p) return type(p) == "number" and p > 0x10000 and p < 0x7FFFFFFFFFFF end
local function ptrOrZero(p) return p == 0 or okp(p) end
local function rb(a) return memory_read("byte", a) or 0 end

-- Auto-detect canonical Matcha pointer type ("uintptr_t" vs "uintptr")
local PTR_TYPE = "uintptr_t"
do
    local dm = game.Address or 0
    if okp(dm) then
        local okA, vA = pcall(memory_read, "uintptr_t", dm)
        if not okA or type(vA) ~= "number" or vA == 0 then
            local okB, vB = pcall(memory_read, "uintptr", dm)
            if okB and type(vB) == "number" and vB ~= 0 then
                PTR_TYPE = "uintptr"
            end
        end
    end
end

local function rp(a) return memory_read(PTR_TYPE, a) or 0 end
local function wp(a, v) memory_write(PTR_TYPE, a, v) end

-- Auto-detect fast 32-bit word read ("uint" vs signed "int" converted to unsigned)
local W32_TYPE, W32_SIGNED, FAST32 = "int", true, false
do
    local dm = game.Address or 0
    if okp(dm) then
        local expected = rb(dm) + rb(dm + 1) * 256 + rb(dm + 2) * 65536 + rb(dm + 3) * 16777216
        local okU, vU = pcall(memory_read, "uint", dm)
        if okU and type(vU) == "number" and vU == expected then
            W32_TYPE, W32_SIGNED, FAST32 = "uint", false, true
        else
            local okI, vI = pcall(memory_read, "int", dm)
            if okI and type(vI) == "number" then
                if vI < 0 then vI = vI + 4294967296 end
                if vI == expected then
                    W32_TYPE, W32_SIGNED, FAST32 = "int", true, true
                end
            end
        end
    end
end

local function ru32(a)
    local v = memory_read(W32_TYPE, a) or 0
    if W32_SIGNED and v < 0 then v = v + 4294967296 end
    return v
end

local function gctt(p) return rb(p + L.gcTT) % 16 end
local function tlsz(t) return rb(t + L.tLsz) end

local readbuf = type(readbuffer) == "function" and readbuffer or nil
local function bytes(a, n)
    if n <= 0 then return "" end
    if readbuf then
        local ok, b = pcall(readbuf, a, n)
        if ok and type(b) == "string" and #b == n then return b end
    end
    local t = table.create(n)
    local i = 0
    if FAST32 then
        while i + 4 <= n do
            local w = ru32(a + i)
            t[i + 1] = string.char(w % 256)
            t[i + 2] = string.char(math.floor(w / 256) % 256)
            t[i + 3] = string.char(math.floor(w / 65536) % 256)
            t[i + 4] = string.char(math.floor(w / 16777216) % 256)
            i += 4
        end
    end
    while i < n do
        t[i + 1] = string.char(rb(a + i))
        i += 1
    end
    return table.concat(t)
end

local CATEGORY, CATEGORIES = {}, { "All", "Rifles", "Marksman", "Shotguns", "Pistols", "Heavy", "Melee", "Utility", "Charms", "Finishers" }
do
    local function cat(name, list)
        for w in string.gmatch(list, "[^|]+") do CATEGORY[w] = name end
    end
    cat("Rifles", "Assault Rifle|Burst Rifle|Energy Rifle|Permafrost|Wildcat|Distortion|Gunblade|Paintball Gun|Flamethrower")
    cat("Marksman", "Sniper|Bow|Crossbow")
    cat("Shotguns", "Shotgun|Shorty")
    cat("Pistols", "Handgun|Energy Pistols|Revolver|Uzi|Spray|Flare Gun|Exogun|Slingshot|Warper|Daggers|Glass Cannon")
    cat("Heavy", "Minigun|RPG|Grenade Launcher")
    cat("Melee", "Knife|Katana|Fists|Battle Axe|Maul|Chainsaw|Scythe|Spear|Trowel|Riot Shield")
end
local function weaponCategory(w) return CATEGORY[w] or "Utility" end

local nameCache, nameCacheAt, nameCacheByInst = {}, os.clock(), {}
local function stdstr(p)
    local size = rp(p + 0x10)
    local cap = rp(p + 0x18)
    if size == 0 or size > 128 or cap < size then return nil end
    local d = p
    if cap > 15 then
        d = rp(p)
        if not okp(d) then return nil end
    end
    return bytes(d, size)
end

local function nameFresh(inst)
    if not okp(inst) then return "" end
    local np = rp(inst + O.name)
    if not okp(np) then return "" end
    return stdstr(np) or ""
end

local function nameOf(inst)
    if not okp(inst) then return "" end
    local c = nameCacheByInst[inst]
    if c and c.gen == S.nameGen then return c.name end
    local np = rp(inst + O.name)
    if not okp(np) then return "" end
    local s = nameCache[np]
    if s then
        nameCacheByInst[inst] = { name = s, gen = S.nameGen }
        return s
    end
    s = stdstr(np) or ""
    if s ~= "" then nameCache[np] = s end
    nameCacheByInst[inst] = { name = s, gen = S.nameGen }
    return s
end

local function readVec(parent)
    if not okp(parent) then return nil end
    local start = rp(parent + O.children)
    if not okp(start) then return nil end
    local b, e, c = rp(start), rp(start + 8), rp(start + 16)
    if not okp(b) or e < b or c < e or (e - b) % 16 ~= 0 then return nil end
    local n = (e - b) / 16
    if n > 4096 then return nil end
    return { start = start, b = b, e = e, n = n }
end

local function kids(parent)
    local h = readVec(parent)
    if not h then return nil end
    local t = table.create(h.n)
    for i = 0, h.n - 1 do
        local p = rp(h.b + i * 16)
        if okp(p) then t[#t + 1] = p end
    end
    return t, h
end

local function children(parent)
    local out = {}
    local list = kids(parent)
    if not list then return out end
    for i = 1, #list do
        local n = nameOf(list[i])
        if n ~= "" then out[#out + 1] = { addr = list[i], name = n } end
    end
    return out
end

local function findChild(parent, name)
    local list = kids(parent)
    if not list then return 0 end
    for i = 1, #list do
        if nameOf(list[i]) == name then return list[i] end
    end
    return 0
end

local function parentOf(inst)
    if not okp(inst) then return 0 end
    return rp(inst + O.parent)
end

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

local function swapNames(a, b)
    if not okp(a) or not okp(b) or a == b then return false end
    local na, nb = rp(a + O.name), rp(b + O.name)
    if not okp(na) or not okp(nb) then return false end
    wp(a + O.name, nb)
    wp(b + O.name, na)
    nameCacheByInst[a] = nil
    nameCacheByInst[b] = nil
    return true
end

local function swapKids(a, b)
    if not okp(a) or not okp(b) or a == b then return nil end
    local cs = O.children
    local a0, a1 = rp(a + cs), rp(a + cs + 8)
    local b0, b1 = rp(b + cs), rp(b + cs + 8)
    if not okp(a0) or not okp(b0) or a0 == b0 or not ptrOrZero(a1) or not ptrOrZero(b1) then return nil end
    local ka, kb = kids(a), kids(b)
    if not ka or not kb or #ka == 0 or #kb == 0 then return nil end
    wp(a + cs, b0) wp(a + cs + 8, b1)
    wp(b + cs, a0) wp(b + cs + 8, a1)
    for i = 1, #kb do wp(kb[i] + O.parent, a) end
    for i = 1, #ka do wp(ka[i] + O.parent, b) end
    return { a = a, b = b, ka = a0, kb = b0, ea = a1, eb = b1 }
end

local function undoKids(a, b, ka, kb, ea, eb)
    if not okp(a) or not okp(b) or not okp(ka) or not okp(kb) or not ptrOrZero(ea) or not ptrOrZero(eb) then return false end
    local cs = O.children
    if rp(a + cs) ~= kb or rp(b + cs) ~= ka then return false end
    local la, lb = kids(a) or {}, kids(b) or {}
    wp(a + cs, ka) wp(a + cs + 8, ea)
    wp(b + cs, kb) wp(b + cs + 8, eb)
    for i = 1, #la do wp(la[i] + O.parent, b) end
    for i = 1, #lb do wp(lb[i] + O.parent, a) end
    return true
end

local function validateOffsets(r)
    if parentOf(r.weapons) ~= r.viewmodels or parentOf(r.viewmodels) ~= r.assets then return false, "parent" end
    local lp = Players.LocalPlayer
    local ps = lp and lp:FindFirstChild("PlayerScripts")
    if not r.fallback and ps and ps.Address ~= r.scripts then return false, "children" end
    local list = kids(r.weapons)
    if not list or #list == 0 then return false, "weapons" end
    local seen = 0
    for i = 1, #list do
        local m = list[i]
        if nameOf(m) ~= "Unobtainable" then
            local sc = memory_read("float", m + O.scale) or 0
            local p0, p1 = rp(m + O.primary), rp(m + O.primary + 8)
            local c0, c1 = rp(m + O.children), rp(m + O.children + 8)
            if sc < 0.01 or sc > 100 or not ptrOrZero(p0) or not ptrOrZero(p1) or not okp(c0) or not ptrOrZero(c1) then
                return false, "model"
            end
            if p0 ~= 0 then
                local p = p0
                local found = false
                for _ = 1, 8 do
                    p = parentOf(p)
                    if p == m then found = true break end
                    if not okp(p) then break end
                end
                if not found then return false, "primary" end
            end
            seen += 1
            if seen >= 16 then break end
        end
    end
    return seen > 0
end

local function deriveLoaded(r)
    local vms = findChild(findChild(r.scripts, "Modules"), "ViewModels")
    local list = kids(vms)
    if not list or #list == 0 then return false end
    local function test(off)
        local zero, non, val = 0, 0, nil
        for i = 1, #list do
            local v = rp(list[i] + off)
            if v == 0 then
                zero += 1
            elseif val == nil or v == val then
                val = v
                non += 1
            else
                return false, 0, 0
            end
        end
        return true, zero, non
    end
    local ok, zero, non = test(O.loaded)
    if ok and zero > 0 and non > 0 then return true end
    local found = nil
    for off = 0x100, 0x200, 8 do
        local good, z, n = test(off)
        if good and z > 0 and n > 0 then
            if found then return false end
            found = off
        end
    end
    if found then O.loaded = found return true end
    return ok and (non == 0 or zero > 0)
end

local function isLoaded(module)
    return S.loadedOk and okp(module) and rp(module + O.loaded) ~= 0
end

local function resolve()
    local r = { datamodel = game.Address or 0, player = 0, scripts = 0, assets = 0, viewmodels = 0, weapons = 0, fallback = false, starter = 0 }
    local lp = Players.LocalPlayer
    r.player = lp and lp.Address or 0
    local spa = StarterPlayer and StarterPlayer.Address or 0
    if okp(r.player) then
        r.scripts = findChild(r.player, "PlayerScripts")
        r.assets = findChild(r.scripts, "Assets")
        if r.assets ~= 0 then r.starter = findChild(spa, "StarterPlayerScripts") end
    end
    if r.assets == 0 then
        r.scripts = findChild(spa, "StarterPlayerScripts")
        r.assets = findChild(r.scripts, "Assets")
        r.fallback = true
    end
    r.viewmodels = findChild(r.assets, "ViewModels")
    r.weapons = findChild(r.viewmodels, "Weapons")
    return r
end

local function rootValid(r) return r ~= nil and r.viewmodels ~= 0 and r.weapons ~= 0 end

local function stillValid(r)
    if not rootValid(r) then return false end
    local lp = Players.LocalPlayer
    if r.datamodel ~= (game.Address or 0) or r.player ~= (lp and lp.Address or 0) then return false end
    if parentOf(r.weapons) ~= r.viewmodels or parentOf(r.viewmodels) ~= r.assets or parentOf(r.assets) ~= r.scripts then return false end
    if nameFresh(r.viewmodels) ~= "ViewModels" then return false end
    if r.fallback and okp(r.player) and findChild(findChild(r.player, "PlayerScripts"), "Assets") ~= 0 then return false end
    return true
end

local function journalPath() return CFG.dir .. "/journal.txt" end

local function writeJournal()
    S.journalDirty = false
    local lines = {}
    for _, ov in pairs(S.over) do
        for i = 1, #ov.writes do
            local w = ov.writes[i]
            lines[#lines + 1] = string.format("W %x %x %x", w.slot, w.orig, w.value)
        end
    end
    for _, ap in pairs(S.applied) do
        if ap.a ~= 0 then
            lines[#lines + 1] = string.format("C %x %x %x %x", ap.a, ap.b, ap.va, ap.vb)
        end
        for i = 1, #ap.names do
            local n = ap.names[i]
            lines[#lines + 1] = string.format("N %x %x %x %x", n.a, n.b, n.pa, n.pb)
        end
    end
    for _, set in pairs(S.cos.applied) do
        for _, rec in pairs(set) do
            if rec.ka then
                lines[#lines + 1] = string.format("K %x %x %x %x %x %x", rec.a, rec.b, rec.ka, rec.kb, rec.ea, rec.eb)
            end
            if rec.na then
                lines[#lines + 1] = string.format("N %x %x %x %x", rec.ma, rec.mb, rec.na, rec.nb)
            end
        end
    end
    if #lines == 0 then
        if isfile(journalPath()) then pcall(delfile, journalPath()) end
        return
    end
    local head = string.format("J %s\nO %x %x %x %x %x\n", tostring(game.JobId), O.children, O.parent, O.name, O.primary, O.scale)
    pcall(writefile, journalPath(), head .. table.concat(lines, "\n") .. "\n")
end

local function undoJournal()
    if not isfile(journalPath()) then return end
    local ok, text = pcall(readfile, journalPath())
    pcall(delfile, journalPath())
    if not ok or type(text) ~= "string" then return end
    local lines = {}
    for line in string.gmatch(text, "[^\r\n]+") do lines[#lines + 1] = line end
    if #lines < 3 then return end
    local jobLine = lines[1]
    if string.sub(jobLine, 1, 2) == "J " then
        if string.sub(jobLine, 3) ~= tostring(game.JobId) then return end
    elseif jobLine ~= tostring(game.JobId) then
        return
    end
    if string.sub(lines[2], 1, 2) ~= "O " then return end
    local o = {}
    for v in string.gmatch(lines[2], "%x+") do o[#o + 1] = tonumber(v, 16) end
    if #o ~= 5 then return end
    local keep = { children = O.children, parent = O.parent, name = O.name, primary = O.primary, scale = O.scale }
    O.children, O.parent, O.name, O.primary, O.scale = o[1], o[2], o[3], o[4], o[5]
    for i = #lines, 3, -1 do
        local kind = string.sub(lines[i], 1, 1)
        local p = {}
        for v in string.gmatch(string.sub(lines[i], 3), "%x+") do p[#p + 1] = tonumber(v, 16) end
        if kind == "W" and #p == 3 then
            if okp(p[1]) and rp(p[1]) == p[3] then wp(p[1], p[2]) end
        elseif kind == "C" and #p == 4 then
            if okp(p[1]) and okp(p[2]) and rp(p[1] + O.children) == p[4] and rp(p[2] + O.children) == p[3] then
                swapContents(p[1], p[2])
            end
        elseif kind == "N" and #p == 4 then
            if okp(p[1]) and okp(p[2]) and rp(p[1] + O.name) == p[4] and rp(p[2] + O.name) == p[3] then
                swapNames(p[1], p[2])
            end
        elseif kind == "K" and #p == 6 then
            undoKids(p[1], p[2], p[3], p[4], p[5], p[6])
        end
    end
    for k, v in pairs(keep) do O[k] = v end
end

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
    if next(S.desired) then S.desiredChanged = true end
end

local function saveCos()
    local lines = {}
    for kind, set in pairs(S.cos.desired) do
        for from, to in pairs(set) do lines[#lines + 1] = kind .. "\t" .. from .. "\t" .. to end
    end
    table.sort(lines)
    pcall(writefile, CFG.dir .. "/cosmetics.txt", table.concat(lines, "\n"))
end

local function loadCos()
    if not isfile(CFG.dir .. "/cosmetics.txt") then return end
    local ok, text = pcall(readfile, CFG.dir .. "/cosmetics.txt")
    if not ok or type(text) ~= "string" then return end
    for line in string.gmatch(text, "[^\r\n]+") do
        local kind, from, to = string.match(line, "^(%a+)\t([^\t]+)\t([^\t]+)$")
        if kind and S.cos.desired[kind] and from ~= to then
            S.cos.desired[kind][from] = to
            S.desiredChanged = true
        end
    end
end

local function saveUIState()
    pcall(writefile, CFG.dir .. "/ui.txt", string.format("%d,%d,%d", math.floor(UI.x), math.floor(UI.y), S.enabled and 1 or 0))
end

local function loadUIState()
    if not isfile(CFG.dir .. "/ui.txt") then return end
    local ok, text = pcall(readfile, CFG.dir .. "/ui.txt")
    if not ok or type(text) ~= "string" then return end
    local x, y, en = string.match(text, "^(%-?%d+),(%-?%d+),([01])$")
    if x and y then
        UI.x = math.max(8, tonumber(x) or UI.x)
        UI.y = math.max(8, tonumber(y) or UI.y)
        S.enabled = (en == "1")
        UI.moved = true
    end
end

function Core.scan()
    S.scanAt = os.clock()
    local r = S.root
    local weapons, skins = {}, {}
    if rootValid(r) then
        local wk = children(r.weapons)
        for i = 1, #wk do
            if wk[i].name ~= "Unobtainable" then weapons[#weapons + 1] = wk[i].name end
        end
        table.sort(weapons)
        local wset = {}
        for i = 1, #weapons do wset[weapons[i]] = true end
        local seen = {}
        local folders = children(r.viewmodels)
        for f = 1, #folders do
            local folder = folders[f]
            if folder.name ~= "Weapons" and folder.name ~= "WIP" and folder.name ~= "Unobtainable" then
                local h = readVec(folder.addr)
                if h then
                    local fc = S.folders[folder.addr]
                    if not (fc and fc.b == h.b and fc.e == h.e) then
                        fc = { b = h.b, e = h.e, names = {} }
                        local list = children(folder.addr)
                        for i = 1, #list do fc.names[#fc.names + 1] = list[i].name end
                    end
                    for i = 1, #fc.names do
                        local n = fc.names[i]
                        local si = { name = n, folder = folder.name, weapon = "" }
                        if wset[folder.name] then
                            si.weapon = folder.name
                        elseif S.learned[n] and wset[S.learned[n]] then
                            si.weapon = S.learned[n]
                        else
                            local best = 0
                            for k = 1, #weapons do
                                local w = weapons[k]
                                if #n > #w + 1 and #w > best and string.sub(n, -#w) == w and string.sub(n, -#w - 1, -#w - 1) == " " then
                                    si.weapon = w
                                    best = #w
                                end
                            end
                        end
                        skins[#skins + 1] = si
                    end
                    seen[folder.addr] = fc
                end
            end
        end
        S.folders = seen
    end
    table.sort(skins, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        local x = a.folder == a.weapon and 1 or 0
        local y = b.folder == b.weapon and 1 or 0
        return x > y
    end)
    local uniq = {}
    for i = 1, #skins do
        if i == 1 or skins[i].name ~= skins[i - 1].name then uniq[#uniq + 1] = skins[i] end
    end
    skins = uniq
    local changed = #weapons ~= #S.weapons or #skins ~= #S.skins
    if not changed then
        for i = 1, #weapons do if weapons[i] ~= S.weapons[i] then changed = true break end end
    end
    if not changed then
        for i = 1, #skins do
            if skins[i].name ~= S.skins[i].name or skins[i].folder ~= S.skins[i].folder then changed = true break end
        end
    end
    if not changed then return end
    local index, byWeapon = {}, {}
    for i = 1, #skins do
        index[skins[i].name] = skins[i]
        local w = skins[i].weapon
        if w ~= "" then
            local t = byWeapon[w]
            if not t then t = {} byWeapon[w] = t end
            t[#t + 1] = skins[i].name
        end
    end
    S.weapons, S.skins, S.skinIndex, S.skinsByWeapon = weapons, skins, index, byWeapon
    S.catalogGrew, S.uiDirty, S.needsWork = true, true, 10
end

local EFFECT_FOLDERS = {
    "Misc/MuzzleFlashes", "Misc/SmokeClouds", "Misc/BurningEffects", "Misc/MolotovExplosionEffects",
    "Misc/FlamethrowerFlames", "Misc/FlamethrowerAirblasts", "Misc/DeflectHitEffects",
    "Misc/DeflectActiveEffects", "Misc/BlipEffects", "Misc/ChainsawParticles", "Misc/WarHornEffects",
    "Projectiles", "Throwables",
}
local effectCache, effectCacheRoot = {}, nil
local function effectFolder(path)
    local assets = S.root.assets
    if effectCacheRoot ~= assets then effectCache, effectCacheRoot = {}, assets end
    local c = effectCache[path]
    if c and okp(c.addr) and nameFresh(c.addr) == c.name then return c.addr end
    local at = assets
    for part in string.gmatch(path, "[^/]+") do
        if at == 0 then break end
        at = findChild(at, part)
    end
    if at ~= 0 then effectCache[path] = { addr = at, name = nameFresh(at) } end
    return at
end

local cfCache = {}
local function codeVms()
    local r = S.root
    local c = cfCache.vms
    if c and c.root == r and okp(c.addr) and os.clock() - c.at < 5 and nameFresh(c.addr) == "ViewModels" then
        return c.addr
    end
    local addr = findChild(findChild(r.scripts, "Modules"), "ViewModels")
    cfCache.vms = { root = r, addr = addr, at = os.clock() }
    return addr
end

local function codeFolder(weapon)
    local vms = codeVms()
    if vms == 0 then return 0 end
    local r = S.root
    local now = os.clock()
    local c = cfCache[weapon]
    if c and c.root == r and c.vms == vms and now - c.at < 1.5 and okp(c.addr) and parentOf(c.addr) == vms and nameFresh(c.addr) == c.name then
        return c.addr
    end
    local name = "Base" .. weapon
    local addr = findChild(vms, name)
    if addr == 0 then
        name = weapon
        addr = findChild(vms, name)
    end
    cfCache[weapon] = { root = r, vms = vms, addr = addr, name = name, at = now }
    return addr
end

local function buildDonors()
    local idx, budget = {}, 60000
    local function walk(inst, depth)
        if depth > 8 or budget < 0 or S.stopReq then return end
        local list = kids(inst)
        if not list then return end
        for i = 1, #list do
            budget -= 1
            if budget < 0 then return end
            local c, n = list[i], nameOf(list[i])
            if n ~= "" then
                local t = idx[n]
                if not t then t = {} idx[n] = t end
                t[#t + 1] = c
                walk(c, depth + 1)
            end
        end
    end
    walk(S.root.starter, 0)
    S.donors, S.donorsAt, S.donorMissed = idx, os.clock(), false
end

local function donorInUse(inst)
    for _, ap in pairs(S.applied) do
        for i = 1, #ap.names do
            if ap.names[i].a == inst or ap.names[i].b == inst then return true end
        end
    end
    return false
end

local function donor(name, pending)
    local r = S.root
    if r.starter == 0 or r.fallback or not S.donors then return 0 end
    local list = S.donors[name]
    if list then
        for i = 1, #list do
            local d = list[i]
            local busy = donorInUse(d)
            if not busy then
                for k = 1, #pending do
                    if pending[k].a == d or pending[k].b == d then busy = true break end
                end
            end
            if not busy and nameFresh(d) == name then
                local p = d
                for _ = 1, 12 do
                    if p == 0 or p == r.starter then break end
                    p = parentOf(p)
                end
                if p == r.starter then return d end
            end
        end
    end
    if not S.donorRetry and S.inTick and not S.stopReq and os.clock() - S.donorsAt >= 3 then
        S.donorRetry = true
        buildDonors()
        local d = donor(name, pending)
        S.donorRetry = false
        return d
    end
    S.donorMissed = true
    return 0
end

local function recordSwap(a, b, out)
    local pa, pb = rp(a + O.name), rp(b + O.name)
    if not swapNames(a, b) then return false end
    out[#out + 1] = { a = a, b = b, pa = pa, pb = pb }
    return true
end

local function redirectName(folder, key, pick, toDefault, out, missed)
    if folder == 0 or key == pick then return false end
    local k, p = findChild(folder, key), findChild(folder, pick)
    if k ~= 0 and p ~= 0 then return recordSwap(k, p, out) end
    local want = p ~= 0 or (k ~= 0 and toDefault and findChild(folder, "Default") ~= 0)
    if not want then return false end
    local d = donor(p ~= 0 and key or pick, out)
    if d == 0 then missed[#missed + 1] = nameOf(folder) return false end
    return recordSwap(p ~= 0 and p or k, d, out)
end

local function isDefaultCodeFolder(folder, weapon, key)
    return folder ~= 0 and key == weapon and nameOf(folder) == weapon and findChild(folder, key) == 0
end

local function redirectCode(folder, weapon, key, pick, out, missed)
    if folder == 0 or key == pick then return false, false end
    if not isDefaultCodeFolder(folder, weapon, key) then
        local k, p = findChild(folder, key), findChild(folder, pick)
        if k ~= 0 and p == 0 and key ~= weapon then
            local d = donor(pick, out)
            if d == 0 then missed[#missed + 1] = nameOf(folder) return false, false end
            return recordSwap(k, d, out), false
        end
        return redirectName(folder, key, pick, false, out, missed), false
    end
    local p = findChild(folder, pick)
    if p == 0 then return false, false end
    if not isLoaded(p) then return false, true end
    return recordSwap(folder, p, out), false
end

local function missingNeededPart(weapon, base, pick)
    if weapon == "Flare Gun" then
        if findChild(findChild(base, "ItemVisual"), "Shell") ~= 0 and findChild(findChild(pick, "ItemVisual"), "Shell") == 0 then
            return true
        end
    end
    return false
end

local function templates(weapon, skin)
    local si = S.skinIndex[skin]
    if not si then return 0, 0 end
    local base = findChild(S.root.weapons, weapon)
    local pick = findChild(findChild(S.root.viewmodels, si.folder), skin)
    local ap = S.applied[weapon]
    if ap and ap.skin == skin and ap.a ~= 0 and rp(ap.a + O.children) == ap.vb then
        base, pick = ap.b, ap.a
    end
    return base, pick
end

local function missingNeededPartByName(weapon, skin)
    local base, pick = templates(weapon, skin)
    return base ~= 0 and pick ~= 0 and missingNeededPart(weapon, base, pick)
end

local UNNAMED = { MeshPart = true, Primary = true, Part = true, _charm_attachment_model = true }
local function modelFits(weapon, skin)
    if not S.skinIndex[skin] then return false end
    local base, pick = templates(weapon, skin)
    if base == 0 or pick == 0 then return false end
    if weapon == "Medkit" then
        local tops = children(base)
        for i = 1, #tops do
            if not UNNAMED[tops[i].name] and findChild(pick, tops[i].name) == 0 then return false end
        end
    end
    if missingNeededPart(weapon, base, pick) then return false end
    return skin ~= "Keynade"
end

function Core.restoreOverride(weapon)
    local ov = S.over[weapon]
    if not ov then return end
    Defs.restore(ov.writes)
    S.over[weapon] = nil
    S.journalDirty = true
end

function Core.restoreSwaps(weapon)
    local ap = S.applied[weapon]
    if not ap then return end
    if ap.a ~= 0 and rp(ap.a + O.children) == ap.vb and rp(ap.b + O.children) == ap.va then
        swapContents(ap.a, ap.b)
    end
    for i = #ap.names, 1, -1 do
        local n = ap.names[i]
        if rp(n.a + O.name) == n.pb and rp(n.b + O.name) == n.pa then swapNames(n.a, n.b) end
    end
    S.applied[weapon] = nil
    S.journalDirty = true
end

function Core.restore(weapon)
    Core.restoreOverride(weapon)
    Core.restoreSwaps(weapon)
end

function Core.restoreAll()
    local names = {}
    for w in pairs(S.applied) do names[#names + 1] = w end
    for w in pairs(S.over) do names[#names + 1] = w end
    for i = 1, #names do Core.restore(names[i]) end
    Cos.undoAll()
end

local function undoNames(list)
    for i = #list, 1, -1 do swapNames(list[i].a, list[i].b) end
end

function Core.apply(weapon, skinName)
    local info = S.skinIndex[skinName]
    if not info then setStatus(false, "%s is not loaded yet", skinName) return false end
    local base = ""
    local eq = S.equipped[weapon]
    if eq and eq ~= "" and S.skinIndex[eq] then base = eq end
    if base == skinName then
        Core.restoreSwaps(weapon)
        S.applied[weapon] = {
            weapon = weapon, skin = skinName, base = base,
            a = 0, b = 0, va = 0, vb = 0, names = {}, missed = {},
            code = false, codeWait = false, codePrime = false, codeModule = 0,
        }
        setStatus(true, "%s is already equipped on %s", skinName, weapon)
        return true
    end
    local cur = S.applied[weapon]
    if cur and cur.skin == skinName and cur.base == base then return true end
    local kick = {}
    for w, ap in pairs(S.applied) do
        if ap.skin == skinName and w ~= weapon then kick[#kick + 1] = w end
    end
    for i = 1, #kick do Core.restoreSwaps(kick[i]) end
    Core.restoreSwaps(weapon)
    local r = S.root
    local wep
    if base == "" then
        wep = findChild(r.weapons, weapon)
    else
        wep = findChild(findChild(r.viewmodels, S.skinIndex[base].folder), base)
    end
    if wep == 0 then
        setStatus(false, "%s template not found", base == "" and weapon or base)
        return false
    end
    local skin = findChild(findChild(r.viewmodels, info.folder), skinName)
    if skin == 0 then
        setStatus(false, "%s is not loaded yet", skinName)
        return false
    end
    local rec = {
        weapon = weapon, skin = skinName, base = base,
        a = 0, b = 0, va = 0, vb = 0, names = {}, missed = {},
        code = false, codeWait = false, codePrime = false, codeModule = 0,
    }
    local key = base == "" and weapon or base
    local folder = codeFolder(weapon)
    local codeModule = findChild(folder, skinName)
    local defaultFolder = isDefaultCodeFolder(folder, weapon, key)
    local keyModule = not defaultFolder and key ~= weapon and findChild(folder, key) ~= 0
    local okCode, wait = redirectCode(folder, weapon, key, skinName, rec.names, rec.missed)
    rec.codeWait = wait
    if okCode then rec.code = true end
    if (codeModule ~= 0 or keyModule) and not rec.code and not (defaultFolder and rec.codeWait) then
        undoNames(rec.names)
        S.unsafe[weapon] = true
        setStatus(false, "%s: its code cannot run as %s here - not applied", skinName, key)
        return false
    end
    S.unsafe[weapon] = nil
    rec.codePrime = base ~= "" and codeModule ~= 0 and not isLoaded(codeModule) and isDefaultCodeFolder(folder, weapon, weapon)
    if rec.codeWait or rec.codePrime then rec.codeModule = codeModule end
    local va, vb = rp(wep + O.children), rp(skin + O.children)
    if not swapContents(wep, skin) then
        undoNames(rec.names)
        setStatus(false, "%s: the client refused the swap", skinName)
        return false
    end
    rec.a, rec.b, rec.va, rec.vb = wep, skin, va, vb
    S.applied[weapon] = rec
    S.journalDirty = true
    local effects = 0
    for i = 1, #EFFECT_FOLDERS do
        if redirectName(effectFolder(EFFECT_FOLDERS[i]), key, skinName, true, rec.names, rec.missed) then
            effects += 1
        end
    end
    local missed = #rec.missed
    S.journalDirty = true
    local via = base == "" and weapon or base
    if rec.codeWait then
        setStatus(true, "%s on the default %s - respawn", skinName, weapon)
    elseif S.equipped[weapon] == nil then
        setStatus(true, "%s on %s - hold %s once, then re-equip", skinName, weapon, weapon)
    elseif missed > 0 then
        setStatus(true, "%s via %s (%d effect sets) - respawn", skinName, via, effects)
    else
        setStatus(true, "%s via %s (%d effects) - respawn", skinName, via, effects)
    end
    return true
end

function Core.checkSwaps()
    local stale = {}
    for w, ap in pairs(S.applied) do
        local what = nil
        if ap.a ~= 0 and (rp(ap.a + O.children) ~= ap.vb or rp(ap.b + O.children) ~= ap.va) then
            what = "model"
        end
        if not what then
            for i = 1, #ap.names do
                local n = ap.names[i]
                if rp(n.a + O.name) ~= n.pb or rp(n.b + O.name) ~= n.pa then
                    what = "name"
                    break
                end
            end
        end
        if what == "model" and (rp(ap.a + O.children) == 0 or rp(ap.b + O.children) == 0) then what = nil end
        if what then stale[#stale + 1] = w end
    end
    for i = 1, #stale do
        Core.restoreSwaps(stale[i])
        S.retry[stale[i]] = nil
    end
    local loaded = {}
    for w, ap in pairs(S.applied) do
        if ap.codeWait and ap.codeModule ~= 0 and isLoaded(ap.codeModule) then
            loaded[#loaded + 1] = w
        end
    end
    for i = 1, #loaded do
        Core.restoreSwaps(loaded[i])
        S.retry[loaded[i]] = nil
    end
    for w, ap in pairs(S.applied) do
        if ap.codePrime and ap.codeModule ~= 0 and isLoaded(ap.codeModule) then
            ap.codePrime = false
            setStatus(true, "%s code loaded - switch back to %s", ap.skin, w)
        end
    end
    return #stale > 0 or #loaded > 0
end

local function defKey(weapon)
    local eq = S.equipped[weapon]
    if eq and eq ~= "" then return eq end
    return weapon
end

local SKIN_CODED = { Daggers = true, Crossbow = true, Chainsaw = true, RPG = true, Slingshot = true, Gunblade = true }
local function blocked(weapon, skin, force)
    local eq = defKey(weapon)
    local ap = S.applied[weapon]
    local swapped = ap and ap.skin == skin and ap.code
    if swapped or eq == skin then return false end
    local folder = codeFolder(weapon)
    local pick = findChild(folder, skin)
    if not SKIN_CODED[weapon] then
        if not CFG.allowMisfit and missingNeededPartByName(weapon, skin) and not (pick ~= 0 and isLoaded(pick)) then
            if force then setStatus(false, "%s can't go on default %s: missing part", skin, weapon) end
            return true
        end
        if pick == 0 or not isDefaultCodeFolder(folder, weapon, eq) or isLoaded(pick) or CFG.allowMisfit or modelFits(weapon, skin) then
            return false
        end
        if force then setStatus(false, "%s needs code loaded first", skin) end
        return true
    end
    if pick == 0 or not isDefaultCodeFolder(folder, weapon, eq) or isLoaded(pick) then return false end
    if force then setStatus(false, "%s needs code loaded first", skin) end
    return true
end

function Core.applyDefs(weapon, skin)
    local from = defKey(weapon)
    Core.restoreOverride(weapon)
    if from == skin then
        S.over[weapon] = { skin = skin, from = from, writes = {}, verifiedAt = os.clock() }
        return true, false
    end
    setStatus(true, "loading %s animations...", skin)
    S.uiDirty = true
    local writes, why = Defs.redirect(from, skin)
    if not writes then
        setStatus(false, "%s: %s", skin, why)
        return false, why == "definitions not loaded yet"
    end
    S.over[weapon] = { skin = skin, from = from, writes = writes, verifiedAt = os.clock() }
    S.journalDirty = true
    setStatus(true, "%s on %s with anims - respawn", skin, weapon)
    return true, false
end

function Core.reconcile(force)
    local changed = force
    local desired = {}
    for w, s in pairs(S.desired) do desired[w] = s end
    local drop = {}
    for w, ap in pairs(S.applied) do if desired[w] ~= ap.skin then drop[w] = true end end
    for w, ov in pairs(S.over) do if desired[w] ~= ov.skin then drop[w] = true end end
    for w in pairs(drop) do Core.restore(w) changed = true end
    if S.root.starter ~= 0 and not S.root.fallback and next(desired) then
        if not S.donors or (S.donorMissed and os.clock() - S.donorsAt >= 3) then buildDonors() end
        if S.stopReq then return end
    end
    local now = os.clock()
    for w, skin in pairs(desired) do
        if blocked(w, skin, force) then
            if S.applied[w] or S.over[w] then Core.restore(w) changed = true end
        elseif not S.applied[w] then
            local r = S.retry[w]
            if not r then r = { attempts = 0, next = now } S.retry[w] = r end
            if force or (r.attempts < 10 and now >= r.next) then
                if Core.apply(w, skin) then
                    S.retry[w] = { attempts = 0, next = now }
                else
                    r.attempts += 1
                    r.next = now + 1.5
                end
                if S.unsafe[w] and S.retry[w] then S.retry[w].attempts = 10 end
                changed = true
            end
        end
    end
    for w, skin in pairs(desired) do
        if S.stopReq then break end
        if not blocked(w, skin, false) then
            local ap = S.applied[w]
            if not ap or ap.skin ~= skin then
                if S.over[w] then Core.restoreOverride(w) changed = true end
            else
                local ov = S.over[w]
                local on = ov ~= nil and ov.skin == skin and ov.from == defKey(w) and Defs.stillApplied(ov.writes)
                if on and ov.stale then on = false end
                if not on then
                    local fails = S.defFails[w] or 0
                    local due = S.defRetry[w] or now
                    if (force and fails == 0) or now >= due then
                        local ok, soon = Core.applyDefs(w, skin)
                        if ok then
                            S.defFails[w] = 0
                            S.defRetry[w] = now
                        else
                            S.defFails[w] = fails + 1
                            S.defRetry[w] = os.clock() + (fails >= 2 and 120 or (soon and 10 or 30))
                        end
                        changed = true
                    end
                end
            end
        end
    end
    if changed then S.journalDirty = true S.uiDirty = true end
    return changed
end

function Core.reset()
    local r = S.root
    if r and r.datamodel ~= 0 and r.datamodel == (game.Address or 0) then
        for _, ap in pairs(S.applied) do
            if ap.a ~= 0 and rp(ap.a + O.children) == ap.vb and rp(ap.b + O.children) == ap.va then
                swapContents(ap.a, ap.b)
            end
            for i = #ap.names, 1, -1 do
                local n = ap.names[i]
                if rp(n.a + O.name) == n.pb and rp(n.b + O.name) == n.pa then swapNames(n.a, n.b) end
            end
        end
        Cos.undoAll()
    else
        S.cos.applied = { charm = {}, finisher = {} }
    end
    S.cos.cache, S.cos.retry, S.applied, S.retry, S.folders = {}, {}, {}, {}, {}
    S.fpB, S.fpE, S.defRetry, S.defFails, S.donors, S.root = 0, 0, {}, {}, nil, nil
    S.offsetsOk, S.rootValidated, S.needsWork = false, false, 10
    nameCache, nameCacheByInst = {}, {}
    S.nameGen += 1
    S.journalDirty, S.uiDirty = true, true
end

function Cos.folders(kind)
    if kind == "charm" then
        local r = S.root
        return findChild(r.assets, "Charms"), findChild(findChild(r.scripts, "Modules"), "Charms")
    end
    return findChild(findChild(ReplicatedStorage and ReplicatedStorage.Address or 0, "Modules"), "Finishers"), 0
end

function Cos.scan()
    for _, kind in ipairs({ "charm", "finisher" }) do
        local folder = Cos.folders(kind)
        local h = readVec(folder)
        local c = S.cos.cache[kind]
        if h and not (c and c.b == h.b and c.e == h.e) then
            local names, seen = {}, {}
            local list = children(folder)
            for i = 1, #list do
                if not seen[list[i].name] then
                    seen[list[i].name] = true
                    names[#names + 1] = list[i].name
                end
            end
            table.sort(names)
            S.cos.cache[kind], S.cos.lists[kind], S.uiDirty = { b = h.b, e = h.e }, names, true
        end
    end
end

function Cos.inPlace(rec)
    if rec.ka and (rp(rec.a + O.children) ~= rec.kb or rp(rec.b + O.children) ~= rec.ka) then return false end
    if rec.na and (rp(rec.ma + O.name) ~= rec.nb or rp(rec.mb + O.name) ~= rec.na) then return false end
    return true
end

function Cos.undo(kind, from)
    local rec = S.cos.applied[kind][from]
    if not rec then return end
    if rec.ka then undoKids(rec.a, rec.b, rec.ka, rec.kb, rec.ea, rec.eb) end
    if rec.na and rp(rec.ma + O.name) == rec.nb and rp(rec.mb + O.name) == rec.na then
        swapNames(rec.ma, rec.mb)
    end
    S.cos.applied[kind][from] = nil
end

function Cos.undoAll()
    for kind, set in pairs(S.cos.applied) do
        local names = {}
        for from in pairs(set) do names[#names + 1] = from end
        for i = 1, #names do Cos.undo(kind, names[i]) end
    end
end

function Cos.busy(kind, from, to)
    for f, rec in pairs(S.cos.applied[kind]) do
        if f ~= from and (f == to or rec.to == from or rec.to == to) then return true end
    end
    return false
end

function Cos.apply(kind, from, to)
    local folder, mods = Cos.folders(kind)
    if folder == 0 then return false, "folder not loaded" end
    local a, b = findChild(folder, from), findChild(folder, to)
    if a == 0 or b == 0 then return false, "not loaded yet" end
    local rec = { to = to }
    if kind == "finisher" then
        local na, nb = rp(a + O.name), rp(b + O.name)
        if not swapNames(a, b) then return false, "refused" end
        rec.ma, rec.mb, rec.na, rec.nb = a, b, na, nb
    else
        if mods ~= 0 then
            local ma, mb = findChild(mods, from), findChild(mods, to)
            if ma ~= 0 and mb ~= 0 then
                local na, nb = rp(ma + O.name), rp(mb + O.name)
                if swapNames(ma, mb) then rec.ma, rec.mb, rec.na, rec.nb = ma, mb, na, nb end
            end
        end
        local k = swapKids(a, b)
        if not k then
            if rec.na then swapNames(rec.ma, rec.mb) end
            return false, "refused"
        end
        rec.a, rec.b, rec.ka, rec.kb, rec.ea, rec.eb = k.a, k.b, k.ka, k.kb, k.ea, k.eb
    end
    S.cos.applied[kind][from] = rec
    return true
end

function Cos.reconcile(force)
    local changed = false
    local now = os.clock()
    for _, kind in ipairs({ "charm", "finisher" }) do
        local desired, applied = S.cos.desired[kind], S.cos.applied[kind]
        local drop = {}
        for from, rec in pairs(applied) do
            if desired[from] ~= rec.to or not Cos.inPlace(rec) then drop[#drop + 1] = from end
        end
        for i = 1, #drop do
            Cos.undo(kind, drop[i])
            if desired[drop[i]] == nil then setStatus(true, "%s restored", drop[i]) end
            changed = true
        end
        for from, to in pairs(desired) do
            local key = kind .. "\t" .. from
            if not applied[from] and (force or now >= (S.cos.retry[key] or 0)) then
                if Cos.busy(kind, from, to) then
                    S.cos.retry[key] = now + 2
                else
                    local ok = Cos.apply(kind, from, to)
                    if ok then
                        changed, S.cos.retry[key] = true, nil
                        setStatus(true, "%s -> %s", from, to)
                    else
                        S.cos.retry[key] = now + 2
                    end
                end
            end
        end
    end
    if changed then S.uiDirty = true end
    return changed
end

local strCache, strCacheAt = {}, os.clock()
local function tstr(p)
    if not okp(p) then return nil end
    local c = strCache[p]
    if c then return c end
    local len = ru32(p + L.strLen)
    if len == 0 or len > 64 then return nil end
    local s = bytes(p + L.strText, len)
    strCache[p] = s
    return s
end

local function tfind(t, key)
    if not okp(t) then return nil end
    local lsz = tlsz(t)
    if not lsz or lsz > 10 then return nil end
    local node = rp(t + L.tNode)
    if not okp(node) then return nil end
    for i = 0, 2 ^ lsz - 1 do
        local n = node + i * 32
        local kp = rp(n + 16)
        if okp(kp) then
            local ktt = rb(n + 28) % 16
            if gctt(kp) == ktt and tstr(kp) == key then
                return n, rp(n), rb(n + 12) % 16, ktt
            end
        end
    end
    return nil
end

local function tfindString(t, key)
    local n, v, vtt, ktt = tfind(t, key)
    if not n or vtt ~= ktt or not okp(v) or gctt(v) ~= vtt then return nil end
    return tstr(v)
end

local function tfindTable(t, key)
    local n, v, vtt, ktt = tfind(t, key)
    if not n or vtt == ktt or not okp(v) or gctt(v) ~= vtt or gctt(v) ~= gctt(t) then return nil end
    return v
end

local gcCache, gcCacheAt, GC_TTL = {}, 0, 2.0
local function gcgc(name)
    local now = os.clock()
    if now - gcCacheAt > GC_TTL then gcCache, gcCacheAt = {}, now end
    local c = gcCache[name]
    if c then return c end
    local ok, hits = pcall(getgc, name)
    if not ok or type(hits) ~= "table" then return nil end
    gcCache[name] = hits
    return hits
end

local function gcgcBatch(names)
    local now = os.clock()
    if now - gcCacheAt > GC_TTL then gcCache, gcCacheAt = {}, now end
    local missing, out = {}, {}
    for i = 1, #names do
        local n = names[i]
        if gcCache[n] then out[n] = gcCache[n] else missing[#missing + 1] = n end
    end
    if #missing == 1 then
        out[missing[1]] = gcgc(missing[1])
    elseif #missing > 1 then
        local ok, hits = pcall(getgc, missing)
        if ok and type(hits) == "table" then
            local grouped, anyKey = {}, false
            for i = 1, #missing do grouped[missing[i]] = {} end
            for i = 1, #hits do
                local h = hits[i]
                local k = type(h) == "table" and h.key or nil
                if k and grouped[k] then
                    anyKey = true
                    local t = grouped[k]
                    t[#t + 1] = h
                end
            end
            if #hits == 0 or anyKey then
                for i = 1, #missing do
                    local n = missing[i]
                    gcCache[n] = grouped[n]
                    out[n] = grouped[n]
                end
            else
                for i = 1, #missing do out[missing[i]] = gcgc(missing[i]) end
            end
        else
            for i = 1, #missing do out[missing[i]] = gcgc(missing[i]) end
        end
    end
    return out
end

function Defs.slots(name, preHits)
    local out = {}
    local hits = preHits or gcgc(name)
    if not hits then return out end
    local seen = {}
    for i = 1, #hits do
        local h = hits[i]
        local node = type(h) == "table" and h.addr or nil
        if type(node) == "number" and okp(node) and node % 8 == 0 and not seen[node] then
            seen[node] = true
            local kp = rp(node + 16)
            local ktt = rb(node + 28) % 16
            if okp(kp) and gctt(kp) == ktt and tstr(kp) == name then
                local val = rp(node)
                local vtt = rb(node + 12) % 16
                if okp(val) and vtt ~= ktt and gctt(val) == vtt and tfind(val, "Image") then
                    local kind = 1
                    if tfind(val, "Animations") then kind += 2 end
                    if tfind(val, "Rarity") then kind += 4 end
                    out[#out + 1] = { slot = node, value = val, kind = kind, vtt = vtt }
                end
            end
        end
    end
    return out
end

local nodeOk, nodeOkAt = {}, os.clock()
function Defs.sameArray(a, b)
    local lo, hi = math.min(a, b), math.max(a, b)
    local n = (hi - lo) / 32
    if n > 8192 then return true end
    local now = os.clock()
    if now - nodeOkAt > 8 then nodeOk, nodeOkAt = {}, now end
    local ktt = rb(a + 28) % 16
    for i = 1, n - 1 do
        local node = lo + i * 32
        if nodeOk[node] ~= ktt then
            local kt = rb(node + 28) % 16
            if kt ~= 0 then
                local kp = rp(node + 16)
                if kt ~= ktt or not okp(kp) or gctt(kp) ~= ktt then return false end
            end
            nodeOk[node] = ktt
        end
    end
    return true
end

function Defs.fastSlots(name)
    local e = S.defIndex and S.defIndex[name]
    if not e then return nil end
    local node = e.slot
    if not okp(node) or rp(node) ~= e.value or rb(node + 12) % 16 ~= e.vtt then
        S.defIndex[name] = nil
        return nil
    end
    local kp = rp(node + 16)
    local ktt = rb(node + 28) % 16
    if not okp(kp) or gctt(kp) ~= ktt or tstr(kp) ~= name then
        S.defIndex[name] = nil
        return nil
    end
    local val = e.value
    if not okp(val) or ktt == e.vtt or gctt(val) ~= e.vtt or not tfind(val, "Image") then
        S.defIndex[name] = nil
        return nil
    end
    local kind = 1
    if tfind(val, "Animations") then kind += 2 end
    if tfind(val, "Rarity") then kind += 4 end
    return { { slot = node, value = val, kind = kind, vtt = e.vtt } }
end

function Defs.pair(fs, ts)
    local writes, used = {}, {}
    for i = 1, #fs do
        local f = fs[i]
        if not used[f.slot] then
            local best, bestD = nil, math.huge
            for k = 1, #ts do
                local d = ts[k]
                if d.kind == f.kind and d.vtt == f.vtt and not used[d.slot] then
                    local dist = math.abs(d.slot - f.slot)
                    if dist % 32 == 0 and dist <= 32 * 65536 and dist < bestD then
                        bestD, best = dist, d
                    end
                end
            end
            if best and not Defs.sameArray(f.slot, best.slot) then best = nil end
            if best and best.value ~= f.value and rp(f.slot) == f.value and rp(best.slot) == best.value
                and rb(f.slot + 12) % 16 == f.vtt and rb(best.slot + 12) % 16 == best.vtt then
                used[f.slot], used[best.slot] = true, true
                wp(f.slot, best.value)
                wp(best.slot, f.value)
                writes[#writes + 1] = { slot = f.slot, orig = f.value, value = best.value }
                writes[#writes + 1] = { slot = best.slot, orig = best.value, value = f.value }
            end
        end
    end
    return writes
end

function Defs.indexAround(ref, wanted, lens, idx, seen)
    local ktt, vtt = rb(ref + 28) % 16, rb(ref + 12) % 16
    local function visit(n)
        seen[n] = true
        local kt, vt = rb(n + 28) % 16, rb(n + 12) % 16
        if kt == 0 or vt == 0 then return 0 end
        local kp = rp(n + 16)
        if kt ~= ktt or vt ~= vtt or not okp(kp) or gctt(kp) ~= ktt then return -1 end
        local val = rp(n)
        if not okp(val) or gctt(val) ~= vt then return -1 end
        if lens[ru32(kp + L.strLen)] then
            local name = tstr(kp)
            if name and wanted[name] and not idx[name] then
                idx[name] = { slot = n, value = val, vtt = vt }
            end
        end
        return 1
    end
    for dir = -1, 1, 2 do
        local empty = 0
        for i = (dir == 1 and 0 or 1), 8192 do
            local r = visit(ref + dir * i * 32)
            if r < 0 then break end
            if r == 0 then
                empty += 1
                if empty > 64 then break end
            else
                empty = 0
            end
        end
    end
end

function Defs.remember(from, to, writes)
    S.defIndex = S.defIndex or {}
    S.defIndex[from] = { slot = writes[1].slot, value = writes[1].orig, vtt = rb(writes[1].slot + 12) % 16 }
    S.defIndex[to] = { slot = writes[2].slot, value = writes[2].orig, vtt = rb(writes[2].slot + 12) % 16 }
end

function Defs.preload(a, b, extraFrom, extraTo)
    S.defIndex = S.defIndex or {}
    S.defRefs = { a, b }
    local wanted, lens, total = {}, {}, 0
    local function want(nm)
        if nm and not S.defIndex[nm] and not wanted[nm] then
            wanted[nm] = true
            lens[#nm] = true
            total += 1
        end
    end
    for w, skin in pairs(S.desired) do want(w) want(skin) end
    want(extraFrom) want(extraTo)
    if total == 0 then return end
    local seen = {}
    Defs.indexAround(a, wanted, lens, S.defIndex, seen)
    if not seen[b] then Defs.indexAround(b, wanted, lens, S.defIndex, seen) end
end

function Defs.redirect(from, to)
    strCache = {}
    if S.defIndex then
        local qf = Defs.fastSlots(from)
        local qt = qf and Defs.fastSlots(to)
        if (not qf or not qt) and S.defRefs and (not S.defIndex[from] or not S.defIndex[to]) then
            Defs.preload(S.defRefs[1], S.defRefs[2], from, to)
            qf = Defs.fastSlots(from)
            qt = qf and Defs.fastSlots(to)
        end
        if qf and qt then
            local quick = Defs.pair(qf, qt)
            if #quick > 0 then return quick end
        end
    end
    local batch = gcgcBatch({ from, to })
    if S.stopReq then return nil, "stopped" end
    local fs = Defs.slots(from, batch[from])
    local ts = Defs.slots(to, batch[to])
    if #fs == 0 or #ts == 0 then return nil, "definitions not loaded yet" end
    local writes = Defs.pair(fs, ts)
    if #writes == 0 then return nil, "no definitions to redirect" end
    if #writes == 2 then
        Defs.remember(from, to, writes)
        if not S.defPreloaded then
            S.defPreloaded = true
            Defs.preload(writes[1].slot, writes[2].slot)
        end
    end
    return writes
end

function Defs.stillApplied(writes)
    for i = 1, #writes do
        if rp(writes[i].slot) ~= writes[i].value then return false end
    end
    return true
end

function Defs.restore(writes)
    for i = #writes, 1, -1 do
        local w = writes[i]
        if rp(w.slot) == w.value then wp(w.slot, w.orig) end
    end
end

function Defs.rebuilt(ov)
    strCache = {}
    local mine = {}
    for i = 1, #ov.writes do mine[ov.writes[i].slot] = true end
    local slots = Defs.slots(ov.from)
    for i = 1, #slots do
        if slots[i].kind % 4 >= 2 and not mine[slots[i].slot] then return true end
    end
    return false
end

function Defs.harvestOwners(seed)
    strCache = {}
    local slots = Defs.slots(seed)
    local start = nil
    for i = 1, #slots do if slots[i].kind >= 4 then start = slots[i] end end
    if not start then return 0 end
    local ktt, count = rb(start.slot + 28) % 16, 0
    local function visit(n)
        local kp, kt, vt = rp(n + 16), rb(n + 28) % 16, rb(n + 12) % 16
        if kt == 0 or vt == 0 then return 0 end
        if kt ~= ktt or not okp(kp) or gctt(kp) ~= ktt then return -1 end
        local val = rp(n)
        if vt ~= start.vtt or not okp(val) or gctt(val) ~= vt then return -1 end
        local name = tstr(kp)
        if name then
            local item = tfindString(val, "ItemName")
            if item then S.learned[name] = item count += 1 end
        end
        return 1
    end
    for dir = -1, 1, 2 do
        local empty = 0
        for i = (dir == 1 and 0 or 1), 8192 do
            local r = visit(start.slot + dir * i * 32)
            if r < 0 then break end
            if r == 0 then
                empty += 1
                if empty > 64 then break end
            else
                empty = 0
            end
        end
    end
    return count
end

local Inv = { list = 0, searchedAt = -1000, wait = 30, suspect = false, ok = false, entries = {} }
local function readEntries()
    local list = Inv.list
    if not okp(list) then return nil end
    local n, arr = ru32(list + L.tSizeArr), rp(list + L.tArr)
    if n == 0 or n > 512 or not okp(arr) then return nil end
    local tt, out = gctt(list), {}
    for i = 0, n - 1 do
        local c = arr + i * 16
        if rb(c + 12) % 16 == tt then
            local entry = rp(c)
            if not okp(entry) or gctt(entry) ~= tt then return nil end
            local weapon = tfindString(entry, "Name")
            if not weapon then return nil end
            local e = { weapon = weapon, skin = "" }
            local skin = tfindTable(entry, "Skin")
            if skin then e.skin = tfindString(skin, "Name") or "" end
            out[#out + 1] = e
        end
    end
    if #out == 0 then return nil end
    return out
end

local function findInventory()
    Inv.list = 0
    strCache = {}
    local hits = gcgc("WeaponInventory")
    if not hits then return false end
    for i = 1, #hits do
        local h = hits[i]
        local node = type(h) == "table" and h.addr or nil
        if type(node) == "number" and okp(node) then
            local kp, val, vtt = rp(node + 16), rp(node), rb(node + 12) % 16
            if okp(kp) and tstr(kp) == "WeaponInventory" and okp(val) and gctt(val) == vtt and vtt ~= rb(node + 28) % 16 then
                Inv.list = val
                if readEntries() then return true end
            end
        end
    end
    Inv.list = 0
    return false
end

local function readInventory(allowSearch)
    local entries = readEntries()
    local since = os.clock() - Inv.searchedAt
    if allowSearch and ((not entries and since >= Inv.wait) or (Inv.suspect and since >= 15)) then
        Inv.searchedAt, Inv.suspect = os.clock(), false
        if findInventory() then
            entries = readEntries()
            Inv.wait = 30
        else
            entries = nil
            Inv.wait = math.min(Inv.wait * 2, 300)
        end
    end
    Inv.ok, Inv.entries = entries ~= nil, entries or {}
    return Inv.ok
end

local function setEquipped(weapon, cosmetic, changed)
    if S.equipped[weapon] == cosmetic then return end
    S.equipped[weapon] = cosmetic
    changed[#changed + 1] = weapon
    S.uiDirty = true
end

local function observeInventory(changed)
    local wset = {}
    for i = 1, #S.weapons do wset[S.weapons[i]] = true end
    local inv = {}
    for i = 1, #Inv.entries do
        local e = Inv.entries[i]
        if wset[e.weapon] then
            inv[e.weapon] = true
            local cosmetic = e.skin
            if cosmetic == e.weapon then cosmetic = "" end
            setEquipped(e.weapon, cosmetic, changed)
        end
    end
    S.invWeapons = inv
end

local function observeHeld(changed)
    if #S.weapons == 0 then return end
    local fp = findChild(findChild(Workspace and Workspace.Address or 0, "ViewModels"), "FirstPerson")
    local h = readVec(fp)
    if not h or (h.b == S.fpB and h.e == S.fpE) then return end
    S.fpB, S.fpE = h.b, h.e
    local wset = {}
    for i = 1, #S.weapons do wset[S.weapons[i]] = true end
    local list = children(fp)
    for i = 1, #list do
        local name = list[i].name
        local a = string.find(name, " - ", 1, true)
        if a then
            local b = string.find(name, " - ", a + 3, true)
            local weapon = b and string.sub(name, a + 3, b - 1) or string.sub(name, a + 3)
            if wset[weapon] then
                local cosmetic = b and string.sub(name, b + 3) or ""
                if cosmetic == weapon then cosmetic = "" end
                if not S.invWeapons[weapon] then
                    setEquipped(weapon, cosmetic, changed)
                elseif S.equipped[weapon] ~= cosmetic and S.desired[weapon] ~= cosmetic then
                    Inv.suspect = true
                end
            end
        end
    end
end

local T = { checkAt = 0, invAt = 0, swapsAt = 0, recAt = 0, validAt = 0, cosAt = 0 }
local function settled()
    for w, skin in pairs(S.desired) do
        local ap, ov = S.applied[w], S.over[w]
        if not ap or ap.skin ~= skin or not ov or ov.skin ~= skin or ov.stale then return false end
    end
    for _, kind in ipairs({ "charm", "finisher" }) do
        local applied = S.cos.applied[kind]
        for from, to in pairs(S.cos.desired[kind]) do
            if not applied[from] or applied[from].to ~= to then return false end
        end
    end
    return true
end

local function tick()
    S.inTick = true
    local work = S.queue
    S.queue = {}
    if S.desiredChanged then S.picksPending = true end
    S.desiredChanged = false
    local desiredChanged = S.picksPending

    local dm = game.Address or 0
    if not okp(dm) then
        if rootValid(S.root) then Core.reset() end
        S.inTick = false
        return
    end
    if not S.journalChecked then S.journalChecked = true undoJournal() end
    if dm ~= S.world then
        if S.world ~= 0 then
            S.over, S.defRetry, S.defFails = {}, {}, {}
            Inv.list, Inv.searchedAt, Inv.wait = 0, -1000, 30
            S.ownersTried, S.defIndex, S.defPreloaded, S.defRefs = false, nil, false, nil
            S.ownerTries, S.ownersRetryAt, strCache = 0, nil, {}
            S.journalDirty, S.picksPending, desiredChanged, S.needsWork = true, true, true, 10
        end
        S.world = dm
    end

    local now = os.clock()
    if now - nameCacheAt > 3 then nameCache, nameCacheByInst, S.nameGen, nameCacheAt = {}, {}, S.nameGen + 1, now end
    if now - strCacheAt > 5 then strCache, strCacheAt = {}, now end

    if #work > 0 or desiredChanged or now - T.checkAt >= 0.5 then
        T.checkAt = now
        if not stillValid(S.root) then
            if rootValid(S.root) then Core.reset() end
            S.root = resolve()
            if rootValid(S.root) then
                if not S.rootValidated then
                    local ok, what = validateOffsets(S.root)
                    S.offsetsOk, S.rootValidated = ok, ok
                    if ok then
                        S.loadedOk = deriveLoaded(S.root)
                        Core.scan()
                    else
                        log("offset fail: %s", tostring(what))
                    end
                else
                    S.offsetsOk = true
                    Core.scan()
                end
            else
                S.root, S.rootValidated = nil, false
                setStatus(false, "Join a match.")
            end
        elseif UI.open and now - S.scanAt >= 3 then
            Core.scan()
        end
    end

    if not rootValid(S.root) then
        if #work > 0 then setStatus(false, "Join a match.") end
        S.inTick = false
        return
    end

    if (not S.offsetsOk or not S.loadedOk) and now - T.validAt >= 3 then
        T.validAt = now
        if not S.offsetsOk or not S.rootValidated then
            local ok, what = validateOffsets(S.root)
            S.offsetsOk, S.rootValidated = ok, ok
            S.offsetFails = ok and 0 or (S.offsetFails + 1)
            if ok then Core.scan() else log("offset fail: %s", tostring(what)) end
        end
        if S.offsetsOk and not S.loadedOk then S.loadedOk = deriveLoaded(S.root) end
    end
    if not S.offsetsOk then
        if S.offsetFails >= 2 then setStatus(false, "Offsets mismatch.") end
        S.inTick = false
        return
    end

    if S.ownersRetryAt and now >= S.ownersRetryAt then S.ownersRetryAt, S.ownersTried = nil, false end
    if not S.ownersTried and #S.skins > 0 then
        S.ownersTried = true
        local seed, any, unknown = nil, nil, 0
        for i = 1, #S.skins do
            local si = S.skins[i]
            any = any or si.name
            if si.weapon ~= "" then
                seed = seed or si.name
            elseif S.learned[si.name] == nil then
                unknown += 1
            end
        end
        seed = seed or any
        if unknown > 0 and seed then
            task.wait(0.05)
            local n = Defs.harvestOwners(seed)
            if n > 0 then
                for i = 1, #S.skins do
                    local si = S.skins[i]
                    if si.weapon == "" and S.learned[si.name] == nil then S.learned[si.name] = "?" end
                end
                S.skins = {}
                Core.scan()
            else
                S.ownerTries += 1
                S.ownersRetryAt = os.clock() + (S.ownerTries < 10 and 15 or 60)
            end
        end
    end

    local force, changed = false, {}
    local calm = settled()
    local interval = (S.needsWork > 0) and 0.5 or (calm and 3 or 1.5)
    if now - T.invAt >= interval then
        T.invAt = now
        local want = S.enabled and next(S.desired) ~= nil
        if readInventory(want) then observeInventory(changed) else S.invWeapons = {} end
    end
    observeHeld(changed)
    for i = 1, #changed do
        local w = changed[i]
        S.defFails[w] = nil
        if S.over[w] then force = true end
        if S.unsafe[w] then S.unsafe[w], S.retry[w], force = nil, nil, true end
        local ap = S.applied[w]
        if ap and ap.base ~= S.equipped[w] then
            Core.restoreSwaps(w)
            S.retry[w], force = nil, true
        end
    end

    for i = 1, #work do
        local q = work[i]
        if q.cmd == "apply" then
            S.retry[q.weapon], S.defRetry[q.weapon], S.defFails[q.weapon], force = nil, nil, nil, true
        elseif q.cmd == "restore" then
            Core.restore(q.weapon)
            S.journalDirty = true
        elseif q.cmd == "restoreall" then
            Core.restoreAll()
            S.journalDirty = true
        end
    end

    if not S.enabled then
        if S.wasEnabled or next(S.applied) or next(S.over) or next(S.cos.applied.charm) or next(S.cos.applied.finisher) then
            Core.restoreAll()
            S.journalDirty = true
        end
        S.wasEnabled = false
        if S.journalDirty then writeJournal() end
        S.inTick = false
        return
    end

    if S.root.fallback then
        if S.journalDirty then writeJournal() end
        S.inTick = false
        return
    end
    if not S.wasEnabled then
        force, S.retry, S.defRetry, S.defFails, S.cos.retry = true, {}, {}, {}, {}
    end
    S.wasEnabled = true

    if now - T.swapsAt >= 2 then
        T.swapsAt = now
        if Core.checkSwaps() then force, S.needsWork = true, 10 end
        for _, ov in pairs(S.over) do
            if not ov.stale and #ov.writes > 0 and now - (ov.verifiedAt or 0) >= 6 then
                ov.verifiedAt = now
                if Defs.rebuilt(ov) then
                    ov.stale = true
                    force, S.needsWork = true, 10
                end
            end
        end
    end
    if S.catalogGrew then
        S.catalogGrew = false
        if not S.ownersRetryAt then S.ownersTried = false end
        S.retry, S.defRetry, S.defFails, S.needsWork = {}, {}, {}, 10
    end

    if force or desiredChanged or now - T.recAt >= (calm and 3 or 0.5) then
        T.recAt = now
        if now - T.cosAt >= 3 then T.cosAt = now Cos.scan() end
        if Cos.reconcile(force or desiredChanged) then S.journalDirty = true end
        Core.reconcile(force or desiredChanged)
        S.picksPending = false
    end

    if S.journalDirty then writeJournal() end
    if S.needsWork > 0 then S.needsWork -= 1 end
    S.inTick = false
end

local function pick(weapon, name)
    if not weapon then return end
    if name == nil or name == "(default)" or S.desired[weapon] == name then
        if S.desired[weapon] == nil then return end
        S.desired[weapon] = nil
        S.queue[#S.queue + 1] = { cmd = "restore", weapon = weapon }
    else
        S.desired[weapon] = name
        S.queue[#S.queue + 1] = { cmd = "apply", weapon = weapon, skin = name }
    end
    S.desiredChanged, S.uiDirty, S.needsWork = true, true, 10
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
        S.cos.retry[kind .. "\t" .. from] = nil
    end
    S.desiredChanged, S.uiDirty, S.needsWork = true, true, 10
    saveCos()
end

local function uiKind()
    if UI.cat == "Charms" then return "charm" end
    if UI.cat == "Finishers" then return "finisher" end
    return nil
end

local function choose(sel, s, keep)
    local kind = uiKind()
    if kind then
        if keep and S.cos.desired[kind][sel] == s then return end
        pickCos(kind, sel, s)
    else
        if keep and S.desired[sel] == s then return end
        pick(sel, s)
    end
end

-- ============================================================================
-- UI (Pooled Matcha Drawing + Mouse/Keyboard Input)
-- ============================================================================
local W, ROW_H, PAD = 580, 22, 10
local HEADER_H, CTRL_H, TABS_H, SEARCH_H, FOOTER_H = 34, 28, 24, 24, 24
local LIST_H = CFG.rows * ROW_H
local LEFT_W = 230
local RIGHT_W = W - PAD * 3 - LEFT_W
local H = HEADER_H + CTRL_H + TABS_H + SEARCH_H + LIST_H + FOOTER_H + PAD * 4

local COL = {
    bg      = Color3.fromRGB(18, 20, 26),
    panel   = Color3.fromRGB(25, 28, 36),
    header  = Color3.fromRGB(24, 27, 35),
    border  = Color3.fromRGB(48, 54, 70),
    accent  = Color3.fromRGB(98, 178, 134),
    accent2 = Color3.fromRGB(70, 136, 102),
    hover   = Color3.fromRGB(38, 43, 56),
    active  = Color3.fromRGB(35, 58, 48),
    btn     = Color3.fromRGB(34, 38, 49),
    danger  = Color3.fromRGB(190, 78, 86),
    warn    = Color3.fromRGB(230, 178, 72),
    text    = Color3.fromRGB(234, 238, 246),
    muted   = Color3.fromRGB(138, 146, 164),
}

local D = { all = {}, tabs = {}, left = {}, right = {}, btns = {} }
local function newDraw(kind, props)
    local obj = Drawing.new(kind)
    for k, v in pairs(props) do obj[k] = v end
    D.all[#D.all + 1] = obj
    return obj
end

local function initDrawings()
    D.bg       = newDraw("Square", { Filled = true, Color = COL.bg, Transparency = 0.96, Corner = 8, ZIndex = 1, Visible = false })
    D.outline  = newDraw("Square", { Filled = false, Color = COL.border, Transparency = 1, Corner = 8, ZIndex = 2, Visible = false })
    D.header   = newDraw("Square", { Filled = true, Color = COL.header, Transparency = 1, Corner = 8, ZIndex = 2, Visible = false })
    D.title    = newDraw("Text",   { Text = "Rivals Skin Changer", Font = Drawing.Fonts.SystemBold, FontSize = 15, Color = COL.text, Outline = true, ZIndex = 3, Visible = false })
    D.hint     = newDraw("Text",   { Text = "[RShift]", Font = Drawing.Fonts.Monospace, FontSize = 12, Color = COL.muted, ZIndex = 3, Visible = false })

    D.leftBox  = newDraw("Square", { Filled = true, Color = COL.panel, Transparency = 1, Corner = 6, ZIndex = 2, Visible = false })
    D.rightBox = newDraw("Square", { Filled = true, Color = COL.panel, Transparency = 1, Corner = 6, ZIndex = 2, Visible = false })
    D.searchBg = newDraw("Square", { Filled = true, Color = COL.panel, Transparency = 1, Corner = 5, ZIndex = 2, Visible = false })
    D.searchTx = newDraw("Text",   { Text = "", Font = Drawing.Fonts.System, FontSize = 13, Color = COL.text, ZIndex = 4, Visible = false })

    D.statusDot = newDraw("Square", { Filled = true, Color = COL.accent, Corner = 4, Size = Vector2.new(8, 8), ZIndex = 4, Visible = false })
    D.statusTx  = newDraw("Text",   { Text = "", Font = Drawing.Fonts.System, FontSize = 12, Color = COL.muted, ZIndex = 4, Visible = false })

    local btnDefs = {
        { id = "toggle",  w = 78,  label = "Enabled" },
        { id = "restore", w = 78,  label = "Restore" },
        { id = "eqonly",  w = 88,  label = "Equipped" },
        { id = "clear",   w = 54,  label = "Clear" },
        { id = "close",   w = 24,  label = "X" },
        { id = "lup",     w = 20,  label = "^" },
        { id = "ldn",     w = 20,  label = "v" },
        { id = "rup",     w = 20,  label = "^" },
        { id = "rdn",     w = 20,  label = "v" },
    }
    for i = 1, #btnDefs do
        local b = btnDefs[i]
        D.btns[b.id] = {
            bg = newDraw("Square", { Filled = true, Color = COL.btn, Corner = 5, ZIndex = 3, Visible = false }),
            tx = newDraw("Text",   { Text = b.label, Font = Drawing.Fonts.System, FontSize = 12, Color = COL.text, Center = true, ZIndex = 4, Visible = false }),
            w = b.w,
        }
    end

    for i = 1, #CATEGORIES do
        D.tabs[i] = {
            bg = newDraw("Square", { Filled = true, Color = COL.btn, Corner = 4, ZIndex = 3, Visible = false }),
            tx = newDraw("Text",   { Text = CATEGORIES[i], Font = Drawing.Fonts.System, FontSize = 12, Color = COL.text, Center = true, ZIndex = 4, Visible = false }),
        }
    end

    for i = 1, CFG.rows do
        D.left[i] = {
            bg = newDraw("Square", { Filled = true, Color = COL.hover, Corner = 4, ZIndex = 3, Visible = false }),
            tx = newDraw("Text",   { Text = "", Font = Drawing.Fonts.System, FontSize = 13, Color = COL.text, ZIndex = 4, Visible = false }),
            tag = newDraw("Text",  { Text = "", Font = Drawing.Fonts.Monospace, FontSize = 11, Color = COL.accent, ZIndex = 4, Visible = false }),
        }
        D.right[i] = {
            bg = newDraw("Square", { Filled = true, Color = COL.hover, Corner = 4, ZIndex = 3, Visible = false }),
            tx = newDraw("Text",   { Text = "", Font = Drawing.Fonts.System, FontSize = 13, Color = COL.text, ZIndex = 4, Visible = false }),
            tag = newDraw("Text",  { Text = "", Font = Drawing.Fonts.Monospace, FontSize = 11, Color = COL.accent, ZIndex = 4, Visible = false }),
        }
    end
end

local function setUIVisible(vis)
    for i = 1, #D.all do D.all[i].Visible = vis end
end

local function trunc(s, maxChars)
    if #s <= maxChars then return s end
    return string.sub(s, 1, maxChars - 2) .. ".."
end

local function matchesSearch(s, q)
    if q == "" then return true end
    return string.find(string.lower(s), string.lower(q), 1, true) ~= nil
end

local function rebuildLists()
    local kind = uiKind()
    local q = UI.search
    local left, right = {}, {}

    if kind then
        local list = S.cos.lists[kind] or {}
        for i = 1, #list do
            local name = list[i]
            local active = S.cos.desired[kind][name]
            if (not UI.onlyEquipped or active ~= nil) and matchesSearch(name, q) then
                left[#left + 1] = name
            end
        end
        if UI.sel then
            local found = false
            for i = 1, #left do if left[i] == UI.sel then found = true break end end
            if not found and #left > 0 then UI.sel = left[1] end
        elseif #left > 0 then
            UI.sel = left[1]
        end
        if UI.sel then
            right[1] = "(default)"
            for i = 1, #list do
                if list[i] ~= UI.sel and matchesSearch(list[i], q) then
                    right[#right + 1] = list[i]
                end
            end
        end
    else
        for i = 1, #S.weapons do
            local w = S.weapons[i]
            local catOk = (UI.cat == "All") or (weaponCategory(w) == UI.cat)
            local eqOk = (not UI.onlyEquipped) or (S.desired[w] ~= nil or (S.equipped[w] and S.equipped[w] ~= ""))
            if catOk and eqOk and (matchesSearch(w, q) or S.desired[w] ~= nil) then
                left[#left + 1] = w
            end
        end
        if UI.sel then
            local found = false
            for i = 1, #left do if left[i] == UI.sel then found = true break end end
            if not found then UI.sel = left[1] end
        else
            UI.sel = left[1]
        end
        if UI.sel then
            right[1] = "(default)"
            local owned = S.skinsByWeapon[UI.sel] or {}
            local seen = {}
            for i = 1, #owned do
                local sk = owned[i]
                if not seen[sk] and matchesSearch(sk, q) then
                    seen[sk] = true
                    right[#right + 1] = sk
                end
            end
            if CFG.allowMisfit then
                for i = 1, #S.skins do
                    local sk = S.skins[i].name
                    if not seen[sk] and matchesSearch(sk, q) then
                        seen[sk] = true
                        right[#right + 1] = sk
                    end
                end
            end
        end
    end

    UI.leftItems, UI.rightItems = left, right
    UI.leftScroll = math.max(0, math.min(UI.leftScroll, math.max(0, #left - CFG.rows)))
    UI.rightScroll = math.max(0, math.min(UI.rightScroll, math.max(0, #right - CFG.rows)))
end

local function layoutAndDraw()
    if not UI.open then
        setUIVisible(false)
        return
    end
    rebuildLists()
    UI.hitboxes = {}

    local x, y = UI.x, UI.y
    D.bg.Position = Vector2.new(x, y)
    D.bg.Size = Vector2.new(W, H)
    D.bg.Visible = true

    D.outline.Position = Vector2.new(x, y)
    D.outline.Size = Vector2.new(W, H)
    D.outline.Visible = true

    D.header.Position = Vector2.new(x, y)
    D.header.Size = Vector2.new(W, HEADER_H)
    D.header.Visible = true

    D.title.Position = Vector2.new(x + PAD, y + 9)
    D.title.Visible = true

    D.hint.Position = Vector2.new(x + W - 92, y + 11)
    D.hint.Visible = true

    local closeBtn = D.btns.close
    local cx, cy = x + W - 30, y + 6
    closeBtn.bg.Position = Vector2.new(cx, cy)
    closeBtn.bg.Size = Vector2.new(22, 22)
    closeBtn.bg.Color = UI.hoverId == "btn:close" and COL.danger or COL.btn
    closeBtn.bg.Visible = true
    closeBtn.tx.Position = Vector2.new(cx + 11, cy + 5)
    closeBtn.tx.Visible = true
    UI.hitboxes[#UI.hitboxes + 1] = { id = "btn:close", x = cx, y = cy, w = 22, h = 22 }
    UI.hitboxes[#UI.hitboxes + 1] = { id = "drag", x = x, y = y, w = W - 36, h = HEADER_H }

    -- Control row
    local ctrlY = y + HEADER_H + 6
    local bx = x + PAD
    local function placeBtn(id, label, activeColor)
        local b = D.btns[id]
        b.bg.Position = Vector2.new(bx, ctrlY)
        b.bg.Size = Vector2.new(b.w, 22)
        b.bg.Color = activeColor or (UI.hoverId == ("btn:" .. id) and COL.hover or COL.btn)
        b.bg.Visible = true
        b.tx.Text = label
        b.tx.Position = Vector2.new(bx + b.w / 2, ctrlY + 5)
        b.tx.Visible = true
        UI.hitboxes[#UI.hitboxes + 1] = { id = "btn:" .. id, x = bx, y = ctrlY, w = b.w, h = 22 }
        bx += b.w + 6
    end
    placeBtn("toggle", S.enabled and "ON" or "OFF", S.enabled and COL.accent2 or COL.danger)
    placeBtn("restore", "Restore All")
    placeBtn("eqonly", UI.onlyEquipped and "Active: ON" or "Active: ALL", UI.onlyEquipped and COL.active or nil)

    -- Search box on right side of control row
    local sw = (x + W - PAD) - bx - 60
    D.searchBg.Position = Vector2.new(bx, ctrlY)
    D.searchBg.Size = Vector2.new(sw, 22)
    D.searchBg.Color = UI.searchFocused and COL.hover or COL.panel
    D.searchBg.Visible = true
    D.searchTx.Position = Vector2.new(bx + 6, ctrlY + 4)
    D.searchTx.Text = UI.search ~= "" and trunc(UI.search .. (UI.searchFocused and "_" or ""), 24)
        or (UI.searchFocused and "Type to search..." or "Search...")
    D.searchTx.Color = UI.search ~= "" and COL.text or COL.muted
    D.searchTx.Visible = true
    UI.hitboxes[#UI.hitboxes + 1] = { id = "search", x = bx, y = ctrlY, w = sw, h = 22 }
    bx += sw + 6
    placeBtn("clear", "Clear")

    -- Category tabs
    local tabY = ctrlY + CTRL_H
    local tx = x + PAD
    local tabW = math.floor((W - PAD * 2 - (#CATEGORIES - 1) * 4) / #CATEGORIES)
    for i = 1, #CATEGORIES do
        local cat = CATEGORIES[i]
        local t = D.tabs[i]
        local isAct = UI.cat == cat
        t.bg.Position = Vector2.new(tx, tabY)
        t.bg.Size = Vector2.new(tabW, 20)
        t.bg.Color = isAct and COL.accent2 or (UI.hoverId == ("tab:" .. cat) and COL.hover or COL.btn)
        t.bg.Visible = true
        t.tx.Position = Vector2.new(tx + tabW / 2, tabY + 4)
        t.tx.Color = isAct and COL.text or COL.muted
        t.tx.Visible = true
        UI.hitboxes[#UI.hitboxes + 1] = { id = "tab:" .. cat, x = tx, y = tabY, w = tabW, h = 20 }
        tx += tabW + 4
    end

    -- Dual panes
    local listY = tabY + TABS_H + 4
    local lx = x + PAD
    local rx = lx + LEFT_W + PAD
    D.leftBox.Position = Vector2.new(lx, listY)
    D.leftBox.Size = Vector2.new(LEFT_W, LIST_H)
    D.leftBox.Visible = true
    D.rightBox.Position = Vector2.new(rx, listY)
    D.rightBox.Size = Vector2.new(RIGHT_W, LIST_H)
    D.rightBox.Visible = true

    local kind = uiKind()
    for i = 1, CFG.rows do
        local idx = UI.leftScroll + i
        local name = UI.leftItems[idx]
        local r = D.left[i]
        local ry = listY + (i - 1) * ROW_H
        if name then
            local isSel = (UI.sel == name)
            local hid = "left:" .. idx
            r.bg.Position = Vector2.new(lx + 2, ry + 1)
            r.bg.Size = Vector2.new(LEFT_W - 24, ROW_H - 2)
            r.bg.Color = isSel and COL.active or (UI.hoverId == hid and COL.hover or COL.panel)
            r.bg.Visible = true
            r.tx.Position = Vector2.new(lx + 8, ry + 4)
            r.tx.Text = trunc(name, 20)
            r.tx.Color = isSel and COL.text or COL.muted
            r.tx.Visible = true

            local tag = ""
            if kind then
                if S.cos.applied[kind][name] then tag = "ON"
                elseif S.cos.desired[kind][name] then tag = "WAIT" end
            else
                if S.unsafe[name] then tag = "LOCK"
                elseif S.applied[name] and S.desired[name] then tag = "ON"
                elseif S.desired[name] then tag = "WAIT" end
            end
            r.tag.Text = tag
            r.tag.Color = (tag == "LOCK" and COL.danger) or (tag == "WAIT" and COL.warn) or COL.accent
            r.tag.Position = Vector2.new(lx + LEFT_W - 56, ry + 5)
            r.tag.Visible = tag ~= ""
            UI.hitboxes[#UI.hitboxes + 1] = { id = hid, x = lx + 2, y = ry + 1, w = LEFT_W - 24, h = ROW_H - 2, item = name }
        else
            r.bg.Visible, r.tx.Visible, r.tag.Visible = false, false, false
        end
    end

    for i = 1, CFG.rows do
        local idx = UI.rightScroll + i
        local name = UI.rightItems[idx]
        local r = D.right[i]
        local ry = listY + (i - 1) * ROW_H
        if name and UI.sel then
            local curPick = kind and S.cos.desired[kind][UI.sel] or S.desired[UI.sel]
            local isSel = (name == "(default)" and curPick == nil) or (curPick == name)
            local hid = "right:" .. idx
            r.bg.Position = Vector2.new(rx + 2, ry + 1)
            r.bg.Size = Vector2.new(RIGHT_W - 24, ROW_H - 2)
            r.bg.Color = isSel and COL.active or (UI.hoverId == hid and COL.hover or COL.panel)
            r.bg.Visible = true
            r.tx.Position = Vector2.new(rx + 8, ry + 4)
            r.tx.Text = trunc(name, 30)
            r.tx.Color = isSel and COL.text or COL.muted
            r.tx.Visible = true

            local tag = ""
            if not kind and name ~= "(default)" then
                if S.equipped[UI.sel] == name then tag = "EQ"
                elseif S.applied[UI.sel] and S.applied[UI.sel].skin == name then tag = "ON" end
            elseif kind and isSel and name ~= "(default)" then
                tag = "ON"
            end
            r.tag.Text = tag
            r.tag.Position = Vector2.new(rx + RIGHT_W - 46, ry + 5)
            r.tag.Visible = tag ~= ""
            UI.hitboxes[#UI.hitboxes + 1] = { id = hid, x = rx + 2, y = ry + 1, w = RIGHT_W - 24, h = ROW_H - 2, item = name }
        else
            r.bg.Visible, r.tx.Visible, r.tag.Visible = false, false, false
        end
    end

    -- Scroll buttons for left & right panes
    local function placeScroll(id, sx, sy)
        local b = D.btns[id]
        b.bg.Position = Vector2.new(sx, sy)
        b.bg.Size = Vector2.new(18, 18)
        b.bg.Color = UI.hoverId == ("btn:" .. id) and COL.hover or COL.btn
        b.bg.Visible = true
        b.tx.Position = Vector2.new(sx + 9, sy + 2)
        b.tx.Visible = true
        UI.hitboxes[#UI.hitboxes + 1] = { id = "btn:" .. id, x = sx, y = sy, w = 18, h = 18 }
    end
    placeScroll("lup", lx + LEFT_W - 20, listY + 2)
    placeScroll("ldn", lx + LEFT_W - 20, listY + LIST_H - 20)
    placeScroll("rup", rx + RIGHT_W - 20, listY + 2)
    placeScroll("rdn", rx + RIGHT_W - 20, listY + LIST_H - 20)

    -- Status bar
    local footY = listY + LIST_H + 8
    D.statusDot.Position = Vector2.new(x + PAD, footY + 3)
    D.statusDot.Color = S.statusOk and COL.accent or COL.danger
    D.statusDot.Visible = true
    D.statusTx.Position = Vector2.new(x + PAD + 14, footY)
    D.statusTx.Text = trunc(S.status, 72)
    D.statusTx.Color = S.statusOk and COL.muted or COL.danger
    D.statusTx.Visible = true

    UI.moved = false
    S.uiDirty = false
end

local function mousePos()
    local ok, m = pcall(function() return Players.LocalPlayer:GetMouse() end)
    if ok and m then return m.X or 0, m.Y or 0 end
    return -1, -1
end

local function keyEdge(vk)
    local down = iskeypressed(vk)
    local prev = UI.prevKeys[vk] or false
    UI.prevKeys[vk] = down
    return down and not prev
end

local function pollSearchInput()
    if not UI.searchFocused then return end
    if keyEdge(0x1B) or keyEdge(0x0D) then -- Esc / Enter
        UI.searchFocused = false
        S.uiDirty = true
        return
    end
    if keyEdge(0x08) and #UI.search > 0 then -- Backspace
        UI.search = string.sub(UI.search, 1, #UI.search - 1)
        UI.leftScroll, UI.rightScroll, S.uiDirty = 0, 0, true
    end
    if keyEdge(0x20) and #UI.search < 32 then -- Space
        UI.search = UI.search .. " "
        UI.leftScroll, UI.rightScroll, S.uiDirty = 0, 0, true
    end
    local shift = iskeypressed(0x10)
    for vk = 0x41, 0x5A do -- A-Z
        if keyEdge(vk) and #UI.search < 32 then
            local ch = string.char(vk + (shift and 0 or 32))
            UI.search = UI.search .. ch
            UI.leftScroll, UI.rightScroll, S.uiDirty = 0, 0, true
        end
    end
    for vk = 0x30, 0x39 do -- 0-9
        if keyEdge(vk) and #UI.search < 32 then
            UI.search = UI.search .. string.char(vk)
            UI.leftScroll, UI.rightScroll, S.uiDirty = 0, 0, true
        end
    end
end

local function hitTest(mx, my)
    for i = #UI.hitboxes, 1, -1 do
        local h = UI.hitboxes[i]
        if mx >= h.x and mx <= h.x + h.w and my >= h.y and my <= h.y + h.h then
            return h
        end
    end
    return nil
end

local function handleClick(hit, mx, my)
    if not hit then
        if UI.searchFocused then UI.searchFocused = false S.uiDirty = true end
        return
    end
    if hit.id ~= "search" and UI.searchFocused then
        UI.searchFocused = false
        S.uiDirty = true
    end
    if hit.id == "drag" then
        UI.dragging = true
        UI.dragOX = mx - UI.x
        UI.dragOY = my - UI.y
    elseif hit.id == "search" then
        UI.searchFocused = true
        S.uiDirty = true
    elseif hit.id == "btn:close" then
        UI.open = false
        S.uiDirty = true
    elseif hit.id == "btn:toggle" then
        S.enabled = not S.enabled
        S.needsWork, S.uiDirty = 10, true
        setStatus(true, S.enabled and "Enabled" or "Disabled (restoring)")
        saveUIState()
    elseif hit.id == "btn:restore" then
        S.desired = {}
        S.cos.desired = { charm = {}, finisher = {} }
        savePicks()
        saveCos()
        S.queue[#S.queue + 1] = { cmd = "restoreall" }
        S.desiredChanged, S.uiDirty, S.needsWork = true, true, 10
        setStatus(true, "All skins restored")
    elseif hit.id == "btn:eqonly" then
        UI.onlyEquipped = not UI.onlyEquipped
        UI.leftScroll, S.uiDirty = 0, true
    elseif hit.id == "btn:clear" then
        UI.search = ""
        UI.leftScroll, UI.rightScroll, S.uiDirty = 0, 0, true
    elseif hit.id == "btn:lup" then
        UI.leftScroll = math.max(0, UI.leftScroll - 3)
        S.uiDirty = true
    elseif hit.id == "btn:ldn" then
        UI.leftScroll = math.min(math.max(0, #UI.leftItems - CFG.rows), UI.leftScroll + 3)
        S.uiDirty = true
    elseif hit.id == "btn:rup" then
        UI.rightScroll = math.max(0, UI.rightScroll - 3)
        S.uiDirty = true
    elseif hit.id == "btn:rdn" then
        UI.rightScroll = math.min(math.max(0, #UI.rightItems - CFG.rows), UI.rightScroll + 3)
        S.uiDirty = true
    elseif string.sub(hit.id, 1, 4) == "tab:" then
        UI.cat = string.sub(hit.id, 5)
        UI.sel = nil
        UI.leftScroll, UI.rightScroll, S.uiDirty = 0, 0, true
    elseif string.sub(hit.id, 1, 5) == "left:" then
        UI.sel = hit.item
        UI.rightScroll, S.uiDirty = 0, true
    elseif string.sub(hit.id, 1, 6) == "right:" then
        if UI.sel and hit.item then choose(UI.sel, hit.item) end
    end
end

local function stepUI()
    local active = isrbxactive()
    if active and keyEdge(CFG.toggleKey) then
        UI.open = not UI.open
        UI.searchFocused = false
        S.uiDirty = true
    end

    if not UI.open then
        if D.bg.Visible then setUIVisible(false) end
        UI.prevMouse1 = ismouse1pressed()
        return
    end

    if active then
        pollSearchInput()
        if keyEdge(0x26) then -- Up arrow
            UI.rightScroll = math.max(0, UI.rightScroll - 1)
            S.uiDirty = true
        elseif keyEdge(0x28) then -- Down arrow
            UI.rightScroll = math.min(math.max(0, #UI.rightItems - CFG.rows), UI.rightScroll + 1)
            S.uiDirty = true
        elseif keyEdge(0x21) then -- PageUp
            UI.leftScroll = math.max(0, UI.leftScroll - CFG.rows)
            S.uiDirty = true
        elseif keyEdge(0x22) then -- PageDown
            UI.leftScroll = math.min(math.max(0, #UI.leftItems - CFG.rows), UI.leftScroll + CFG.rows)
            S.uiDirty = true
        end
    end

    local mx, my = mousePos()
    local m1 = active and ismouse1pressed() or false
    local pressed = m1 and not UI.prevMouse1
    UI.prevMouse1 = m1

    if UI.dragging then
        if m1 then
            local nx, ny = math.max(4, mx - UI.dragOX), math.max(4, my - UI.dragOY)
            if nx ~= UI.x or ny ~= UI.y then
                UI.x, UI.y, UI.moved = nx, ny, true
            end
        else
            UI.dragging = false
            saveUIState()
        end
    end

    local hit = hitTest(mx, my)
    local newHover = hit and hit.id or nil
    if newHover ~= UI.hoverId then
        UI.hoverId = newHover
        S.uiDirty = true
    end

    if pressed then handleClick(hit, mx, my) end
    if S.uiDirty or UI.moved then layoutAndDraw() end
end

local function stop()
    if S.dead then return end
    S.stopReq, S.running = true, false
    local deadline = os.clock() + 0.35
    while S.inTick and os.clock() < deadline do task.wait(0.01) end
    pcall(Core.restoreAll)
    pcall(writeJournal)
    for i = 1, #D.all do pcall(D.all[i].Remove, D.all[i]) end
    D.all = {}
    S.dead = true
    if _G.RivalsSkins == PREV then _G.RivalsSkins = nil end
end

-- Bootstrap
loadUIState()
loadPicks()
loadCos()
initDrawings()
if UI.open then S.uiDirty = true end

local handle = {
    stop = stop,
    toggle = function() UI.open = not UI.open S.uiDirty = true end,
    setEnabled = function(v) S.enabled = v ~= false S.needsWork, S.uiDirty = 10, true saveUIState() end,
    logs = function() return logBuf end,
    status = function() return S.status, S.statusOk end,
}
PREV = handle
_G.RivalsSkins = handle

-- Background worker thread (never stalls UI rendering)
task.spawn(function()
    while S.running and not S.stopReq do
        local ok, err = pcall(tick)
        if not ok then
            S.inTick = false
            log("tick err: %s", tostring(err))
            setStatus(false, "err: %s", tostring(err))
        end
        task.wait(S.needsWork > 0 and 0.05 or 0.15)
    end
end)

-- Smooth UI / input thread
task.spawn(function()
    while S.running and not S.stopReq do
        local ok, err = pcall(stepUI)
        if not ok then log("ui err: %s", tostring(err)) end
        task.wait()
    end
end)

pcall(notify, "Loaded! Press Right Shift to toggle menu.", "Rivals Skins", 3)
```
