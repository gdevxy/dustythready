-- DustyThready: Quest Reward Oracle (logic only, no frames).
-- Ranks the choices of a quest by what each is worth to your professions, so
-- the quest window can mark the best one. Quest rewards are soulbound: no AH
-- price for the item itself, only vendor price or disenchanting.
local _, ns = ...
local L = ns.L

local AH_CUT = 0.95 -- the AH keeps 5% of a sale (reagents from disenchanting are sold there)
local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant

local function itemID(link)
    if GetInstant then
        local ok, id = pcall(GetInstant, link)
        if ok and type(id) == "number" then return id end
    end
    return tonumber(tostring(link):match("item:(%d+)"))
end

-- Expected units of reagent `id` from one disenchant of this prediction.
local function expectedOf(pred, id)
    local n = 0
    for _, o in ipairs(pred and pred.outcomes or {}) do
        if o.id == id then n = n + o.chance * (o.lo + o.hi) / 2 end
    end
    return n
end

-- One entry per link: { v, worth (copper), needN, needID, line, pending, guess }.
-- A nil or uncached link gives { pending = true } (never an error).
local function evaluate(link, snap)
    local e = { worth = 0, pending = false, guess = false }
    local id = link and itemID(link)
    -- By number: ItemInfo only asks the client to load an uncached item for ids.
    local info = id and ns.ItemInfo(id)
    if not (info and id) then
        e.pending = true
        e.line = ns.RewardLine(e)
        return e
    end
    local pred = ns.PredictDE(link)
    local v = ns.DESellChoice(id, link, pred, true, snap)
    -- Not disenchantable (potion, bag...): DESellChoice only knows the vendor
    -- price through the prediction.
    if not pred then v.vendor = info.sellPrice or 0 end
    e.v = v
    if v.best == "progress" and v.need then
        e.needID = v.need.id
        e.needN = expectedOf(pred, v.need.id)
        e.worth = math.max(v.vendor or 0, (v.de or 0) * AH_CUT)
    elseif v.best == "gold" then
        e.worth = math.max(v.vendor or 0, (v.de or 0) * AH_CUT)
    else
        e.worth = v.vendor or 0
        -- Old prices behind the verdict (v.old): the vendor price is only a guess.
        -- A vendor price alone is certain.
        if v.old then e.guess = true end
    end
    e.line = ns.RewardLine(e)
    return e
end

-- Rank the choices of one quest. `links` may have nil holes (uncached items).
-- Returns list, bestIndex (nil when no choice has a known worth).
function ns.RankRewards(links, count)
    local snap = ns.Snapshot()
    local list = {}
    local n = count or table.maxn(links)
    for i = 1, n do list[i] = evaluate(links[i], snap) end

    -- 1. what your Enchanting path needs beats everything: most units wins.
    -- 2. else the best worth; a guess only wins when every choice is a guess.
    local best, bestN
    for i = 1, n do
        local e = list[i]
        if e.needN and (not bestN or e.needN > bestN) then best, bestN = i, e.needN end
    end
    if best then return list, best end
    for _, wantGuess in ipairs({ false, true }) do
        local bestW
        for i = 1, n do
            local e = list[i]
            if not e.pending and e.guess == wantGuess and (not bestW or e.worth > bestW) then
                best, bestW = i, e.worth
            end
        end
        if best then
            if list[best].worth <= 0 then best = nil end
            break
        end
    end
    return list, best
end

-- Short coloured text for one button.
function ns.RewardLine(e)
    if e.pending or not e.v then return ns.Color("muted", "...") end
    if e.needN and e.needID then
        -- The reagent's icon, not its name: "Dream Dust" doesn't fit under an item name.
        return ns.Color("violet", L["» DE: ~%s %s"]:format(ns.Amount(e.needN), ns.IconString(ns.ItemIcon(e.needID), 12)))
    elseif e.v.best == "gold" then
        return ns.Color("good", L["» DE & sell: ~%s"]:format(ns.Money((e.v.de or 0) * AH_CUT, true)))
    end
    local vendor = ns.Money(e.v.vendor or 0, true)
    if e.guess then return ns.Color("muted", L["Vendor ~%s"]:format(vendor)) end
    return ns.Color("muted", L["Vendor %s"]:format(vendor))
end
