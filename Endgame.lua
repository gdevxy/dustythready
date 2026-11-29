-- DustyThready: Mooncloth cooldowns for all your tailors.
-- Stored account-wide in DustyThreadyDB.mooncloth["Name-Realm"] =
--   { readyAt = epoch seconds (0 = ready / never seen), class = "MAGE" }
-- so any character can see when each tailor can make Mooncloth again.
local _, ns = ...
local L = ns.L

local Endgame = {}
ns.Endgame = Endgame

local function now()
    if GetServerTime then
        local ok, t = pcall(GetServerTime)
        if ok and type(t) == "number" then return t end
    end
    return time()
end
Endgame.Now = now

local function charKey()
    local name = UnitName("player") or "?"
    local realm = (GetRealmName and GetRealmName()) or ""
    return name .. "-" .. realm, name
end
Endgame.CharKey = charKey

local function store()
    if not ns.db then return nil end
    if type(ns.db.mooncloth) ~= "table" then ns.db.mooncloth = {} end
    return ns.db.mooncloth
end

-- Seconds left on the Mooncloth cooldown as the game reports it, or nil
-- when the client gives us nothing usable (we then keep what we stored).
local function readRemaining()
    local spell = ns.MOONCLOTH.spell
    local clean = ns.clean
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, spell)
        if ok and type(info) == "table" then
            local s, d = clean(info.startTime), clean(info.duration)
            if type(s) == "number" and type(d) == "number" and s > 0 and d > 60 then
                return s + d - GetTime()
            end
        end
    elseif GetSpellCooldown then
        local ok, s, d = pcall(GetSpellCooldown, spell)
        if ok then
            s, d = clean(s), clean(d)
            if type(s) == "number" and type(d) == "number" and s > 0 and d > 60 then
                return s + d - GetTime()
            end
        end
    end
    if C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown then
        local ok, cd = pcall(C_TradeSkillUI.GetRecipeCooldown, spell)
        if ok then
            cd = clean(cd)
            if type(cd) == "number" and cd > 60 then return cd end
        end
    end
    return nil
end

function Endgame.KnowsMooncloth()
    return ns.KnowsSpell(ns.MOONCLOTH.spell)
end

-- Reads the live cooldown and saves it for this character (only if they know Mooncloth).
function Endgame.UpdateMooncloth()
    local db = store()
    if not db then return end
    local key = charKey()
    local rec = db[key]
    if not Endgame.KnowsMooncloth() and not rec then return end
    if not rec then
        rec = { readyAt = 0 }
        db[key] = rec
    end
    local _, class = UnitClass("player")
    rec.class = class
    local left = readRemaining()
    if left and left > 0 then
        local readyAt = math.floor(now() + left + 0.5)
        if math.abs((rec.readyAt or 0) - readyAt) > 30 then
            rec.readyAt = readyAt
            ns:RequestRefresh()
        end
    end
end

-- { key, name, realm, class, readyAt, left (seconds, 0 when ready), me } sorted: me first, then soonest.
function Endgame.Tailors()
    local db = store()
    local out = {}
    if not db then return out end
    local me = charKey()
    local t = now()
    for key, rec in pairs(db) do
        if type(rec) == "table" then
            local name, realm = key:match("^(.-)%-(.*)$")
            local left = math.max(0, (rec.readyAt or 0) - t)
            table.insert(out, { key = key, name = name or key, realm = realm or "", class = rec.class,
                                readyAt = rec.readyAt or 0, left = left, me = key == me })
        end
    end
    table.sort(out, function(a, b)
        if a.me ~= b.me then return a.me end
        if a.left ~= b.left then return a.left < b.left end
        return a.key < b.key
    end)
    return out
end

function Endgame.FormatLeft(sec)
    if not sec or sec <= 0 then return ns.Color("good", L["Ready now"]) end
    local d = math.floor(sec / 86400)
    local h = math.floor((sec % 86400) / 3600)
    local m = math.floor((sec % 3600) / 60)
    local text
    if d > 0 then text = ("%dd %dh"):format(d, h)
    elseif h > 0 then text = ("%dh %dm"):format(h, m)
    else text = ("%dm"):format(math.max(1, m)) end
    return ns.Color("muted", L["ready in"] .. " ") .. text
end

-- Name colored by class.
function Endgame.ClassName(entry)
    local c = entry.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.class]
    if c and c.colorStr then return "|c" .. c.colorStr .. entry.name .. "|r" end
    return entry.name
end

---------------------------------------------------------------------------
-- Alerts: one line at login if Mooncloth is ready, one when it comes off
-- cooldown during the session.
---------------------------------------------------------------------------
local wasWaiting = false

local function myLeft()
    local db = store()
    local rec = db and db[charKey()]
    if not rec then return nil end
    return math.max(0, (rec.readyAt or 0) - now())
end

local function loginAlert()
    if not Endgame.KnowsMooncloth() then return end
    Endgame.UpdateMooncloth()
    local left = myLeft()
    if not left then return end
    if left > 0 then wasWaiting = true return end
    local others = {}
    for _, e in ipairs(Endgame.Tailors()) do
        if not e.me and e.left <= 0 then table.insert(others, e.name) end
    end
    local felcloth = ns.Count(ns.MOONCLOTH.felcloth)
    local line = ns.Color("good", L["Mooncloth is ready"]) .. " " ..
        (felcloth >= 2 and L["(you have %d Felcloth)"]:format(felcloth) or L["(you need 2 Felcloth)"])
    if #others > 0 then line = line .. ". " .. L["Also ready on: %s"]:format(table.concat(others, ", ")) end
    ns.Say(line .. ".")
end

local function tick()
    local left = myLeft()
    if not left then return end
    if left > 0 then
        wasWaiting = true
    elseif wasWaiting then
        wasWaiting = false
        ns.Say(ns.Color("good", L["Mooncloth is off cooldown."]) .. " " .. L["2 Felcloth make 1 Mooncloth."])
        ns:RequestRefresh()
    end
end

ns:On("PLAYER_LOGIN", function()
    C_Timer.After(8, function()
        local ok, err = pcall(loginAlert)
        if not ok then geterrorhandler()(err) end
    end)
    if C_Timer.NewTicker then C_Timer.NewTicker(60, function() pcall(tick) end) end
end)

-- A fresh craft: store the fallback duration now, then trust the game's own number.
ns:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
    spellID = ns.clean(spellID)
    if unit ~= "player" or spellID ~= ns.MOONCLOTH.spell then return end
    local db = store()
    if not db then return end
    local key = charKey()
    db[key] = db[key] or {}
    db[key].readyAt = now() + ns.MOONCLOTH.cooldown
    local _, class = UnitClass("player")
    db[key].class = class
    wasWaiting = true
    C_Timer.After(1, Endgame.UpdateMooncloth)
    ns:RequestRefresh()
end)

ns:On("TRADE_SKILL_LIST_UPDATE", function() Endgame.UpdateMooncloth() end)
ns:On("SPELLS_CHANGED", function() Endgame.UpdateMooncloth() end)

---------------------------------------------------------------------------
-- Best enchants per character: spec and equipped enchants are saved in
-- ns.db.chars[key] (rec.spec, rec.noTalents, rec.gear, rec.gearSeen) at login
-- and when gear or talents change, never at logout. Formula words come only
-- from the character you are logged in on.
---------------------------------------------------------------------------

-- Timesaver spec names by talent tree index (the keys of ns.BEST_ENCHANTS).
Endgame.SPEC_ORDER = {
    WARRIOR = { "Arms", "Fury", "Protection" },
    PALADIN = { "Holy", "Protection", "Retribution" },
    HUNTER  = { "Beast Mastery", "Marksmanship", "Survival" },
    ROGUE   = { "Assassination", "Combat", "Subtlety" },
    PRIEST  = { "Discipline", "Holy", "Shadow" },
    SHAMAN  = { "Elemental", "Enhancement", "Restoration" },
    MAGE    = { "Arcane", "Fire", "Frost" },
    WARLOCK = { "Affliction", "Demonology", "Destruction" },
    DRUID   = { "Balance", "Feral", "Restoration" },
}

-- Timesaver slot names and the inventory slot each one reads, in row order.
Endgame.SLOT_ORDER = {
    { slot = "Back", inv = 15 }, { slot = "Chest", inv = 5 }, { slot = "Wrist", inv = 9 },
    { slot = "Hands", inv = 10 }, { slot = "Feet", inv = 8 }, { slot = "Main Hand", inv = 16 },
    { slot = "Off Hand", inv = 17 },
}
local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
Endgame.CLASS_ORDER = CLASS_ORDER

local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant

local function myClass()
    local ok, _, class = pcall(UnitClass, "player")
    class = ok and ns.clean(class) or nil
    if type(class) == "string" and class ~= "" then return class end
    return nil
end

-- Points spent in talent tree i (5th return of GetTalentTabInfo), 0 when unknown.
local function treePoints(i)
    local ok, _, _, _, _, points = pcall(GetTalentTabInfo, i)
    points = ok and tonumber(ns.clean(points)) or 0
    return points or 0
end

-- Spec from the talent tree with the most points (ties: lowest index).
-- Returns specName, noTalents. No points (or no API): first spec, true.
function Endgame.MySpec()
    local order = Endgame.SPEC_ORDER[myClass() or ""]
    if not order then return nil, true end
    local best, bestPoints = 1, 0
    if type(GetTalentTabInfo) == "function" then
        for i = 1, 3 do
            local points = treePoints(i)
            if points > bestPoints then best, bestPoints = i, points end
        end
    end
    if bestPoints <= 0 then return order[1], true end
    return order[best] or order[1], false
end

-- { item, loc, enchant } for one equipped slot, or nil when it's empty.
local function readSlot(inv)
    local ok, link = pcall(GetInventoryItemLink, "player", inv)
    link = ok and ns.clean(link) or nil
    if type(link) ~= "string" then return nil end
    local item, enchant = link:match("item:(%d+):(%d*)")
    item = tonumber(item)
    if not item then return nil end
    local loc
    if GetItemInfoInstant then
        local okI, _, _, _, equipLoc = pcall(GetItemInfoInstant, item)
        equipLoc = okI and ns.clean(equipLoc) or nil
        if type(equipLoc) == "string" and equipLoc ~= "" then loc = equipLoc end
    end
    return { item = item, loc = loc, enchant = tonumber(enchant) or 0 }
end

local function captureGear()
    if not ns.db or not ns.MyRecord then return end
    local rec = ns.MyRecord()
    if not rec then return end
    rec.spec, rec.noTalents = Endgame.MySpec()
    local gear = {}
    for _, s in ipairs(Endgame.SLOT_ORDER) do gear[s.inv] = readSlot(s.inv) end
    rec.gear = gear
    rec.gearSeen = time()
    ns:RequestRefresh()
end
Endgame.CaptureGear = captureGear

local capturePending = false
local function requestCapture()
    if capturePending then return end
    capturePending = true
    C_Timer.After(2, function()
        capturePending = false
        local ok, err = pcall(captureGear)
        if not ok then geterrorhandler()(err) end
    end)
end

-- No capture at PLAYER_LOGOUT (the client may report gear half-gone by then).
-- ns:On registers through pcall, so an event this client lacks is harmless.
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_TALENT_UPDATE",
                      "CHARACTER_POINTS_CHANGED" }) do
    ns:On(ev, requestCapture)
end
-- Enchanting an equipped item may not fire PLAYER_EQUIPMENT_CHANGED.
ns:On("UNIT_INVENTORY_CHANGED", function(unit)
    if unit == "player" then requestCapture() end
end)

-- Characters for the dropdown: { key, name, class, spec, noTalents, gearSeen, me },
-- the current one first, then by name. Only records with a class.
function Endgame.Characters()
    local out = {}
    local chars = ns.db and ns.db.chars
    if type(chars) ~= "table" then return out end
    local mine = ns.MyEntry and ns.MyEntry()
    for key, rec in pairs(chars) do
        if type(rec) == "table" and type(rec.class) == "string" then
            local me = rec == mine
            local spec, noTalents = rec.spec, rec.noTalents
            if me then spec, noTalents = Endgame.MySpec() end
            if not spec then
                local order = Endgame.SPEC_ORDER[rec.class]
                spec, noTalents = order and order[1], true
            end
            table.insert(out, { key = key, name = type(rec.name) == "string" and rec.name or key,
                                class = rec.class, spec = spec, noTalents = noTalents and true or false,
                                gearSeen = rec.gearSeen, me = me })
        end
    end
    table.sort(out, function(a, b)
        if a.me ~= b.me then return a.me end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    return out
end

-- Every effect ID that some best formula puts on gear (built once: static data).
local allEffects
local function effectSet()
    if allEffects then return allEffects end
    allEffects = {}
    for _, f in pairs(ns.BEST_FORMULAS or {}) do
        local e = f.effect
        if type(e) == "number" then
            allEffects[e] = true
        elseif type(e) == "table" then
            for _, v in ipairs(e) do allEffects[v] = true end
        end
    end
    return allEffects
end

local function hasEffect(f, enchant)
    local e = f.effect
    if type(e) == "number" then return e == enchant end
    if type(e) == "table" then
        for _, v in ipairs(e) do
            if v == enchant then return true end
        end
    end
    return false
end

-- Equip locations (set of INVTYPE_*) a pick fits, or nil.
local function pickLocs(spell, f)
    if type(f.locs) == "table" then return f.locs end
    local slot = ns.EnchantSlotInfo(ns.EnchantSlotKey(spell, f.name))
    return slot and slot.locs or nil
end

-- "done" | "upgrade" | "empty" | "noitem" | "enchanted", or nil with no saved gear.
local function gearWord(rec, inv, spell, f)
    if type(rec.gear) ~= "table" then return nil end
    local g = rec.gear[inv]
    if type(g) ~= "table" or not g.item then return "noitem" end
    local locs = pickLocs(spell, f)
    if not locs then return "noitem" end
    local loc = g.loc
    if not loc then
        local ok, _, _, _, equipLoc = pcall(GetItemInfoInstant, g.item)
        loc = ok and equipLoc or nil
        if loc == "" then loc = nil end
    end
    if not loc then return nil end
    if not locs[loc] then return "noitem" end
    local enchant = tonumber(g.enchant) or 0
    if enchant == 0 then return "empty" end
    if hasEffect(f, enchant) then return "done" end
    if effectSet()[enchant] then return "upgrade" end
    return "enchanted"
end

-- "known" | "learn" | "early" for the logged-in character, nil without Enchanting.
-- `ench` is ns.ProfessionSkill("ENCHANTING"), read once by each caller.
local function formulaWord(ench, spell, f)
    if not ench then return nil end
    if ns.KnowsSpell(spell) then return "known" end
    if (ench.skill or 0) >= (f.skill or 0) then return "learn" end
    return "early"
end

-- Rows for one character (a ns.db.chars key) in slot order, slots without a pick skipped:
-- { slot, inv, spell, f, gear = word or nil, formula = word or nil, skill }.
function Endgame.BestRows(key)
    local out = {}
    local chars = ns.db and ns.db.chars
    local rec = type(chars) == "table" and key and chars[key]
    if type(rec) ~= "table" or type(rec.class) ~= "string" then return out end
    local spec = rec.spec
    if ns.MyEntry and rec == ns.MyEntry() then spec = Endgame.MySpec() end
    local order = Endgame.SPEC_ORDER[rec.class]
    spec = spec or (order and order[1])
    local specs = ns.BEST_ENCHANTS and ns.BEST_ENCHANTS[rec.class]
    local cells = specs and spec and specs[spec]
    if type(cells) ~= "table" then return out end
    local ench = ns.ProfessionSkill("ENCHANTING")
    for _, s in ipairs(Endgame.SLOT_ORDER) do
        local spell = cells[s.slot]
        local f = spell and ns.BEST_FORMULAS and ns.BEST_FORMULAS[spell]
        if f then
            table.insert(out, { slot = s.slot, inv = s.inv, spell = spell, f = f,
                                gear = gearWord(rec, s.inv, spell, f),
                                formula = formulaWord(ench, spell, f), skill = f.skill or 0 })
        end
    end
    return out
end

-- grid[slot][classFile] = { spell, extra, formula }: the spell most of that class's
-- specs pick for the slot (ties: lowest spell ID); extra = other distinct picks.
-- A class with no pick for a slot has no cell.
function Endgame.BestGrid()
    local grid = {}
    local ench = ns.ProfessionSkill("ENCHANTING")
    for _, s in ipairs(Endgame.SLOT_ORDER) do
        local row = {}
        grid[s.slot] = row
        for _, class in ipairs(CLASS_ORDER) do
            local counts, distinct = {}, 0
            for _, cells in pairs((ns.BEST_ENCHANTS and ns.BEST_ENCHANTS[class]) or {}) do
                local spell = type(cells) == "table" and cells[s.slot] or nil
                if spell then
                    if not counts[spell] then distinct = distinct + 1 end
                    counts[spell] = (counts[spell] or 0) + 1
                end
            end
            local best, bestN = nil, 0
            for spell, n in pairs(counts) do
                if not best or n > bestN or (n == bestN and spell < best) then best, bestN = spell, n end
            end
            if best then
                local f = ns.BEST_FORMULAS and ns.BEST_FORMULAS[best]
                row[class] = { spell = best, extra = distinct - 1,
                               formula = f and formulaWord(ench, best, f) or nil }
            end
        end
    end
    return grid
end

-- Up to n (default 4) spell IDs the logged-in character doesn't know, most specs
-- first; {} without Enchanting. BestFormulaRows(1000) returns every formula.
function Endgame.MostWanted(n)
    n = n or 4
    local out = {}
    if not ns.ProfessionSkill("ENCHANTING") then return out end
    local rows = ns.BestFormulaRows(1000)
    for _, r in ipairs(rows) do
        if #out >= n then break end
        if not r.known and (r.specs or 0) > 0 then table.insert(out, r.spell) end
    end
    return out
end
