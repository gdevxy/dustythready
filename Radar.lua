-- DustyThready: Thread Radar logic. Which cloth a mob drops (Data\ClothDrops.lua,
-- plus what you looted from mobs missing there), and whether your Tailoring
-- path still needs it up to your trainer cap. The nameplate icons listen to
-- "DT_RADAR" and ask Radar.ForNpc(npcID).
-- Setting: ns.db.radar (default on, nil = on).
local _, ns = ...

local Radar = {}
ns.Radar = Radar

local issecret = _G.issecretvalue

local IS_CLOTH = {}
for _, id in ipairs(ns.CLOTHS or {}) do IS_CLOTH[id] = true end

---------------------------------------------------------------------------
-- Need cache: cloth still missing up to the cap, rebuilt lazily after DT_REFRESH
---------------------------------------------------------------------------
local need = {}          -- clothID -> count still missing
local hasTailoring = false
local dirty = true

-- CapNeeds counts the path's bolt steps: their cloth is in totals and their
-- bolts in produced. CapMissing(bolt) is what the path needs beyond the bolts
-- it sews itself and the ones in your bags: you'll sew those too, so add
-- their cloth (same rule as the bank list in UI\Bank.lua).
-- Returns the new need table and whether the character has Tailoring.
local function compute()
    local fresh = {}
    local snap = ns.Snapshot()
    if snap.tailoring == nil then return fresh, false end
    local totals, _, _, produced = ns.CapNeeds("tailoring", snap)
    for _, id in ipairs(ns.CLOTHS or {}) do
        local want = totals[id] or 0
        for _, b in ipairs(ns.BOLTS or {}) do
            if b.cloth == id and b.bolt and b.n and totals[b.bolt] then
                want = want + ns.CapMissing(totals, produced, b.bolt) * b.n
            end
        end
        fresh[id] = math.max(0, want - (produced[id] or 0) - ns.Count(id))
    end
    return fresh, true
end

-- Only a successful rebuild clears "dirty": if it throws (data not ready yet),
-- the next call tries again instead of keeping an empty cache.
local function ensure()
    if not dirty then return end
    local ok, fresh, has = pcall(compute)
    if ok then
        need, hasTailoring, dirty = fresh, has, false
    end
end

function Radar.Enabled()
    if not ns.db or ns.db.radar == false then return false end
    ensure()
    return hasTailoring
end

function Radar.Need(clothID)
    ensure()
    return need[clothID] or 0
end

---------------------------------------------------------------------------
-- NPC IDs
---------------------------------------------------------------------------
-- "Creature-0-1465-0-2105-448-000043F59F" -> 448 (also Vignette-). nil otherwise.
function Radar.NpcID(guid)
    if issecret and issecret(guid) then return nil end
    if guid == nil then return nil end
    if type(guid) ~= "string" then return nil end
    local kind, id = guid:match("^(%a+)%-[^%-]*%-[^%-]*%-[^%-]*%-[^%-]*%-(%d+)")
    if kind ~= "Creature" and kind ~= "Vignette" then return nil end
    return tonumber(id)
end

---------------------------------------------------------------------------
-- What a mob drops: { cloth, pct (nil = learned from your loot), need, state }
---------------------------------------------------------------------------
-- True when candidate (pct a) ranks above (pct b): a learned drop (nil) ranks
-- below any Wowhead percentage.
local function better(a, b)
    if a == nil then return false end
    if b == nil then return true end
    return a > b
end

function Radar.ForNpc(npcID)
    if not npcID or not Radar.Enabled() then return nil end
    local drops = ns.CLOTH_DROPS and ns.CLOTH_DROPS[npcID]
    local learned = ns.db.clothLearned and ns.db.clothLearned[npcID]
    if not drops and not learned then return nil end
    local bestNeed, bestNeedPct, bestAny, bestAnyPct
    for _, id in ipairs(ns.CLOTHS or {}) do
        local pct = drops and drops[id]
        if pct or (learned and learned[id]) then
            if not bestAny or better(pct, bestAnyPct) then bestAny, bestAnyPct = id, pct end
            if (need[id] or 0) > 0 and (not bestNeed or better(pct, bestNeedPct)) then
                bestNeed, bestNeedPct = id, pct
            end
        end
    end
    if bestNeed then
        return { cloth = bestNeed, pct = bestNeedPct, need = need[bestNeed], state = "need" }
    end
    if bestAny then
        return { cloth = bestAny, pct = bestAnyPct, need = need[bestAny] or 0, state = "gold" }
    end
    return nil
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
-- Bags or skill changed: drop the cache; listeners call ForNpc, which rebuilds once.
ns:On("DT_REFRESH", function()
    dirty = true
    ns:Fire("DT_RADAR")
end)

-- Learning: cloth looted from a mob the Wowhead data doesn't list. Read on
-- LOOT_READY (fast autoloot can empty the slots before LOOT_OPENED), with
-- LOOT_OPENED as a fallback; once per loot window (reset on LOOT_CLOSED).
local readThisLoot = false

local function learn()
    if readThisLoot then return end
    if not ns.db or type(GetNumLootItems) ~= "function" or type(GetLootSlotLink) ~= "function"
        or type(GetLootSourceInfo) ~= "function" then return end
    ns.db.clothLearned = ns.db.clothLearned or {}
    local ok, count = pcall(GetNumLootItems)
    count = ok and ns.clean(count) or nil
    if type(count) ~= "number" or count < 1 then return end
    local changed = false
    for slot = 1, count do
        local okLink, link = pcall(GetLootSlotLink, slot)
        link = okLink and ns.clean(link) or nil
        if link ~= nil then readThisLoot = true end
        local itemID = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
        if itemID and IS_CLOTH[itemID] then
            local src = { pcall(GetLootSourceInfo, slot) }
            if src[1] then
                -- src[2], src[3] = guid, quantity; src[4], src[5] = ...
                for i = 2, #src, 2 do
                    local npcID = Radar.NpcID(src[i])
                    if npcID and not (ns.CLOTH_DROPS and ns.CLOTH_DROPS[npcID]) then
                        local t = ns.db.clothLearned[npcID]
                        if not t then t = {} ns.db.clothLearned[npcID] = t end
                        if not t[itemID] then t[itemID] = true changed = true end
                    end
                end
            end
        end
    end
    if changed then ns:Fire("DT_RADAR") end
end

ns:On("LOOT_READY", learn)
ns:On("LOOT_OPENED", learn)
ns:On("LOOT_CLOSED", function() readThisLoot = false end)
