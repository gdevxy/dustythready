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

-- What a reward ends up as in the reagent your path needs now (`target` =
-- { id, price }), by one of two routes:
--   "de"      disenchant it: the target reagent it gives, plus the other
--             reagents sold on the AH (5% cut) and turned into the target
--   "vendor"  vendor it and buy the target reagent with the gold
-- Sets e.route, e.units, e.needID, e.worth (units in copper, to compare).
-- How many of the path reagent (`target` = { id, price }) an item ends up as:
-- deN (disenchanted; nil if you can't) and vendorN (vendored, gold spent on
-- it). Used to rank quest rewards for the star.
function ns.PathReagentCounts(pred, vendor, target, snap)
    local p = target.price
    local vendorN = (vendor or 0) / p
    local deN
    if pred and snap and snap.canDisenchant then
        deN = 0
        for _, o in ipairs(pred.outcomes) do
            local avg = o.chance * (o.lo + o.hi) / 2
            if o.id == target.id then
                deN = deN + avg
            else
                local op = ns.AHPrice(o.id)
                if op then deN = deN + avg * op * AH_CUT / p end
            end
        end
    end
    return deN, vendorN
end

local function inPathReagent(e, pred, v, target, snap)
    local p = target.price
    local deN, vendorN = ns.PathReagentCounts(pred, v.vendor, target, snap)
    -- The route follows the Disenchant advice (DESellChoice), so the quest
    -- window and the item tooltip never disagree; only without a verdict
    -- (old prices) the bigger count decides.
    local de
    if not deN or v.best == "vendor" then de = false
    elseif v.best == "progress" or v.best == "gold" then de = true
    else de = deN >= vendorN end
    if de then
        e.route, e.units = "de", deN
    else
        e.route, e.units = "vendor", vendorN
    end
    e.needID = target.id
    e.worth = e.units * p
    -- Old prices behind the count: only a guess.
    e.guess = (ns.IsOldAge(ns.PriceAge(target.id)) or (e.route == "de" and pred.old)) and true or false
end

-- One entry per link: { v, worth (copper), route, units, needN, needID, line, pending, guess }.
-- A nil or uncached link gives { pending = true } (never an error).
local function evaluate(link, snap, target)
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
    -- A reward whose dust your path needs (now or later) is counted in that
    -- dust at its own price, never turned into today's reagent.
    local own = v.need and ns.AHPrice(v.need.id)
    if target and own and own > 0 then target = { id = v.need.id, price = own } end
    if target then
        inPathReagent(e, pred, v, target, snap)
    elseif v.best == "progress" and v.need then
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
    -- The reagent your Enchanting path needs now, with its AH price: every
    -- choice is counted in it (nil: path done, no Enchanting or no price).
    local target = ns.PathReagent and ns.PathReagent(snap)
    local list = {}
    local n = count or table.maxn(links)
    for i = 1, n do list[i] = evaluate(links[i], snap, target) end

    -- With a path reagent, worth is that reagent in copper: the most wins.
    -- Without: 1. a reward whose reagents the path needs beats the rest (most
    -- units wins); 2. else the best worth. A guess only wins when every
    -- choice is a guess.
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
    if e.route then
        -- "» Vendor: ~10 [Dream Dust]": what this reward becomes in the reagent your path needs.
        local icon = ns.IconString(ns.ItemIcon(e.needID), 12)
        local text = (e.route == "de" and L["» DE: ~%s %s"] or L["» Vendor: ~%s %s"]):format(ns.Amount(e.units), icon)
        return ns.Color(e.guess and "muted" or (e.route == "de" and "violet" or "good"), text)
    elseif e.needN and e.needID then
        -- The reagent's icon, not its name: "Dream Dust" doesn't fit under an item name.
        return ns.Color("violet", L["» DE: ~%s %s"]:format(ns.Amount(e.needN), ns.IconString(ns.ItemIcon(e.needID), 12)))
    elseif e.v.best == "gold" then
        return ns.Color("good", L["» DE & sell: ~%s"]:format(ns.Money((e.v.de or 0) * AH_CUT, true)))
    end
    local vendor = ns.Money(e.v.vendor or 0, true)
    if e.guess then return ns.Color("muted", L["Vendor ~%s"]:format(vendor)) end
    return ns.Color("muted", L["Vendor %s"]:format(vendor))
end
