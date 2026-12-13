-- DustyThready: the brains. Pure functions over the data + live game state.
local _, ns = ...
local L = ns.L

table.insert(ns.ALL_ITEM_IDS, 11291)

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

---------------------------------------------------------------------------
-- Steps
---------------------------------------------------------------------------
function ns.Steps(prof)
    if prof == "tailoring" then return ns.TAILORING end
    local route = ns.db and ns.db.enchantRoute or "dust"
    local list = {}
    for _, s in ipairs(ns.ENCHANTING) do
        if not s.route or s.route == route then table.insert(list, s) end
    end
    return list
end

function ns.CurrentStep(prof, skill)
    local steps = ns.Steps(prof)
    for i, s in ipairs(steps) do
        if skill < s.to then return s, i, steps end
    end
    return nil, #steps + 1, steps
end

function ns.RemainingCrafts(step, skill)
    if skill <= step.from then return step.count end
    local span = step.to - step.from
    if span <= 0 then return step.count end
    return max(1, ceil(step.count * (step.to - skill) / span))
end

function ns.Mats(step, crafts)
    local out = {}
    for _, m in ipairs(step.mats) do
        local need = m[2] * crafts
        local have = ns.Count(m[1])
        table.insert(out, { id = m[1], need = need, have = have, ok = have >= need })
    end
    return out
end

function ns.StepStatus(step, skill)
    if not skill then return "future" end
    if skill >= step.to then return "done" end
    if skill >= step.from then return "now" end
    return "future"
end

---------------------------------------------------------------------------
-- Training: what rank must the player go learn next?
-- Returns nil, or { rank = RANKS entry, ready = bool, reason = text }
---------------------------------------------------------------------------
function ns.TrainingNeed(prof, snap)
    local p = snap[prof]
    if not p then
        return { rank = ns.RANKS[1], ready = true, notLearned = true }
    end
    for _, r in ipairs(ns.RANKS) do
        if p.max < r.cap then
            if p.skill >= r.at then
                local lvlOK = snap.level >= r.level
                return { rank = r, ready = lvlOK, levelNeeded = (not lvlOK) and r.level or nil }
            end
            return nil
        end
    end
end

-- Rank whose cap covers this skill (to show "Expert" pills etc.)
function ns.RankForSkill(skill)
    for _, r in ipairs(ns.RANKS) do
        if skill < r.cap then return r end
    end
    return ns.RANKS[#ns.RANKS]
end

function ns.TrainersFor(prof, rankKey, faction)
    local list = ns.TRAINERS[prof] and ns.TRAINERS[prof][rankKey] or {}
    local out = {}
    for _, t in ipairs(list) do
        if t[4] == "N" or t[4] == faction then table.insert(out, t) end
    end
    return out
end

---------------------------------------------------------------------------
-- Recipe needs: formula/pattern the player still has to buy for a step
---------------------------------------------------------------------------
function ns.RecipeSource(itemID)
    for _, r in ipairs(ns.RECIPE_SOURCES) do
        if r.item == itemID then return r end
    end
end

function ns.MissingRecipe(step)
    local item = step.formula or step.pattern
    if not item then return nil end
    if ns.KnowsSpell(step.spell) then return nil end
    return item, ns.RecipeSource(item)
end

-- Vendor reputation gate { faction, standing, npc, name }: nil when your
-- standing is enough, else a line saying what's needed and where you are.
-- A faction you haven't met yet counts as Neutral.
-- Reputation bar hues, a bit brighter to read on the dark panel:
-- red, red, orange, yellow, then greens turning teal as you climb.
local STANDING_HEX = { "ff5a4d", "ff5a4d", "ff8c33", "ffd633", "5ad95a", "4dd98c", "4dcccc", "66b3ff" }
local function standingLabel(n)
    local label = _G["FACTION_STANDING_LABEL" .. n] or tostring(n)
    return "|cff" .. (STANDING_HEX[n] or "ffffff") .. label .. "|r"
end

-- faction and name may be { Alliance = ..., Horde = ... }.
local function forSide(v)
    if type(v) == "table" then return v[UnitFactionGroup("player") or ""] end
    return v
end

-- met, faction name, needed standing label, your standing label.
function ns.RepCheck(rep)
    local id = forSide(rep.faction)
    local name, standing
    if id and C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, d = pcall(C_Reputation.GetFactionDataByID, id)
        if ok and type(d) == "table" then name, standing = d.name, d.reaction end
    elseif id and GetFactionInfoByID then
        local ok, n, _, s = pcall(GetFactionInfoByID, id)
        if ok then name, standing = n, s end
    end
    standing = (type(standing) == "number" and standing > 0) and standing or 4
    if not name or name == "" then name = L[forSide(rep.name) or ""] end
    return standing >= rep.standing, name, standingLabel(rep.standing), standingLabel(standing)
end

function ns.RepNeed(rep)
    if not rep then return nil end
    local met, name, need, have = ns.RepCheck(rep)
    if met then return nil end
    if rep.npc then
        return L["%s needs %s %s: you're %s."]:format(ns.NpcLink(rep.npc, L[rep.npc]), name, need, have)
    end
    return L["Needs %s %s: you're %s."]:format(name, need, have)
end

---------------------------------------------------------------------------
-- Disenchant prediction
-- Returns nil if it can't be disenchanted (or isn't cached yet), else
-- { level, row, outcomes = { {id, lo, hi, chance}, ... }, ev = copper|nil, kind }
---------------------------------------------------------------------------
local function rowFor(level)
    level = max(1, min(60, level))
    for _, r in ipairs(ns.DE_ROWS) do
        if level >= r.lo and level <= r.hi then return r end
    end
    return ns.DE_ROWS[#ns.DE_ROWS]
end
ns.DERowFor = rowFor

function ns.PredictDE(item)
    local info = ns.ItemInfo(item)
    if not info then return nil end
    local q = info.quality or 0
    if q < 2 or q > 4 then return nil end
    local kind
    if info.classID == 2 then kind = "weapon"
    elseif info.classID == 4 then kind = "armor"
    else return nil end
    local loc = info.equipLoc
    if not loc or loc == "" or ns.DE_NEVER_SLOTS[loc] then return nil end

    local level = (info.minLevel and info.minLevel > 0) and info.minLevel or max(1, (info.ilvl or 5) - 5)
    local row = rowFor(level)
    local outcomes = {}
    if q == 2 then
        local odds = ns.DE_ODDS[kind]
        local dust, ess, shard = odds.dust, odds.essence, odds.shard
        if row.noShardFromGreens then
            dust, ess, shard = dust / (dust + ess), ess / (dust + ess), 0
        end
        table.insert(outcomes, { id = row.dust[1], lo = row.dust[2], hi = row.dust[3], chance = dust })
        table.insert(outcomes, { id = row.essence[1], lo = row.essence[2], hi = row.essence[3], chance = ess })
        if shard > 0 then table.insert(outcomes, { id = row.shard, lo = 1, hi = 1, chance = shard }) end
        table.sort(outcomes, function(a, b) return a.chance > b.chance end)
    elseif q == 3 then
        if row.crystal then
            table.insert(outcomes, { id = row.shard, lo = 1, hi = 1, chance = 1 - ns.DE_RARE_CRYSTAL })
            table.insert(outcomes, { id = row.crystal, lo = 1, hi = 1, chance = ns.DE_RARE_CRYSTAL })
        else
            table.insert(outcomes, { id = row.shard, lo = 1, hi = 1, chance = 1 })
        end
    else -- epic
        if level > 50 then
            table.insert(outcomes, { id = 20725, lo = 1, hi = 2, chance = 1 })
        else
            table.insert(outcomes, { id = row.shard, lo = 2, hi = 4, chance = 1 })
        end
    end

    -- old: a likely reagent's AH price is older than ns.PRICE_OLD_DAYS (age = the oldest; nil = weeks).
    local ev, known, old, age = 0, true, false, nil
    for _, o in ipairs(outcomes) do
        local p = ns.AHPrice(o.id) -- AH only: reagents sell to vendors for ~1c, which made vendoring look right
        if p then
            ev = ev + p * o.chance * (o.lo + o.hi) / 2
            if o.chance >= 0.1 then
                local a = ns.PriceAge(o.id)
                if ns.IsOldAge(a) then
                    if not old then age = a
                    elseif age and (not a or a > age) then age = a end
                    old = true
                end
            end
        elseif o.chance >= 0.1 then known = false end
    end
    return {
        level = level, row = row, kind = kind, quality = q, outcomes = outcomes,
        ev = known and ev or nil, sell = info.sellPrice,
        old = (known and old) and true or false, age = age,
    }
end

-- "12", "3.5", "2": one decimal under 10.
function ns.Amount(n)
    if n >= 10 then return tostring(floor(n + 0.5)) end
    return (("%.1f"):format(n):gsub("%.0$", ""))
end

-- "75% 1-2 Soul Dust" style text for one outcome.
function ns.OutcomeText(o, withIcon)
    local qty = (o.lo == o.hi) and tostring(o.lo) or (o.lo .. "-" .. o.hi)
    local pct = o.chance >= 0.995 and "" or (o.chance < 0.01 and "<1% " or ("%d%% "):format(floor(o.chance * 100 + 0.5)))
    local icon = withIcon and (ns.IconString(ns.ItemIcon(o.id), 13) .. " ") or ""
    return ns.Color("muted", pct) .. icon .. qty .. " " .. ns.ItemText(o.id)
end

-- Expected number of the main reagent from one disenchant (for planning).
function ns.ExpectedMain(pred)
    local o = pred.outcomes[1]
    return o.id, o.chance * (o.lo + o.hi) / 2
end

---------------------------------------------------------------------------
-- Synergy: which tailoring crafts feed which enchanting steps
---------------------------------------------------------------------------
local function eachTailoringStep(fn)
    for _, s in ipairs(ns.TAILORING) do
        fn(s, false)
        if s.alts then for _, a in ipairs(s.alts) do fn(a, true) end end
    end
end

-- For a tailoring step: { pred, reagent, perCraft, total } or nil.
function ns.StepDE(step)
    if not step.out then return nil end
    local pred = ns.PredictDE(step.out)
    if not pred then return nil end
    local id, per = ns.ExpectedMain(pred)
    return { pred = pred, reagent = id, perCraft = per, total = per * step.count }
end

-- Enchanting steps (in the chosen route) that consume a given reagent.
function ns.EnchantStepsUsing(itemID)
    local out = {}
    for _, s in ipairs(ns.Steps("enchanting")) do
        for _, m in ipairs(s.mats) do
            if m[1] == itemID then table.insert(out, { step = s, need = m[2] * s.count }) break end
        end
    end
    return out
end

-- Tailoring steps whose crafts disenchant mainly into itemID.
function ns.TailoringSourcesOf(itemID)
    local out = {}
    eachTailoringStep(function(s, isAlt)
        local de = ns.StepDE(s)
        if de and de.reagent == itemID then table.insert(out, { step = s, de = de, alt = isAlt }) end
    end)
    return out
end

-- Total of an item still needed by the remaining steps of a profession.
function ns.RemainingNeed(prof, skill, itemID)
    local total = 0
    for _, s in ipairs(ns.Steps(prof)) do
        if skill < s.to then
            local crafts = ns.RemainingCrafts(s, skill)
            for _, m in ipairs(s.mats) do
                if m[1] == itemID then total = total + m[2] * crafts end
            end
        end
    end
    return total
end

-- The main reagent of an enchanting step (the dust/essence it eats most).
function ns.KeyReagent(step)
    local best, bestN
    for _, m in ipairs(step.mats) do
        local src = ns.SOURCES[m[1]]
        if src and src[1]:find("Disenchant") and (not bestN or m[2] > bestN) then best, bestN = m[1], m[2] end
    end
    return best
end

---------------------------------------------------------------------------
-- Bags: things worth disenchanting
---------------------------------------------------------------------------
local NUM_BAGS = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4)

function ns.ScanBags()
    local out = {}
    if not (C_Container and C_Container.GetContainerNumSlots) then return out end
    for bag = 0, NUM_BAGS do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and not ns.db.ignoredDE[info.itemID] then
                local pred = ns.PredictDE(info.hyperlink or info.itemID)
                if pred then
                    table.insert(out, { bag = bag, slot = slot, id = info.itemID, link = info.hyperlink,
                                        icon = info.iconFileID, pred = pred, count = info.stackCount or 1 })
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.pred.quality ~= b.pred.quality then return a.pred.quality > b.pred.quality end
        return a.pred.level > b.pred.level
    end)
    return out
end

-- Expected totals per reagent from a list of bag candidates.
function ns.ExpectedTotals(list)
    local totals, order = {}, {}
    for _, e in ipairs(list) do
        for _, o in ipairs(e.pred.outcomes) do
            if not totals[o.id] then totals[o.id] = 0 table.insert(order, o.id) end
            totals[o.id] = totals[o.id] + o.chance * (o.lo + o.hi) / 2
        end
    end
    table.sort(order, function(a, b) return totals[a] > totals[b] end)
    return totals, order
end

---------------------------------------------------------------------------
-- Money: craft profit from Auctionator prices
---------------------------------------------------------------------------
local AH_CUT = 0.95

-- Returns { cost, sale, profit } (any may be nil when prices are unknown).
function ns.CraftProfit(craft)
    local cost = 0
    for _, m in ipairs(craft.mats) do
        local p = ns.Price(m[1])
        local src = ns.SOURCES[m[1]]
        if not p then cost = nil break end
        -- Vendor-bought supplies: the vendor buy price is ~4x the sell price.
        if src and src.vendor then
            local _, s = ns.Price(m[1])
            if s == "vendor" then p = p * 4 end
        end
        cost = cost + p * m[2]
    end
    local sale = ns.AHPrice(craft.out)
    local profit = (cost and sale) and (sale * AH_CUT - cost) or nil
    return { cost = cost, sale = sale, profit = profit }
end

---------------------------------------------------------------------------
-- Recipe colour (orange / yellow / green / grey)
--
-- WoW Forever's client reports no recipe difficulty, so colours come only
-- from Data/RecipeSkill.lua (Forever values: { orange, yellow, green, grey },
-- 0 = unknown). Colours only get worse as skill rises.
---------------------------------------------------------------------------
local RANK = { orange = 1, yellow = 2, green = 3, grey = 4 }
ns.DIFF_RANK = RANK
-- The colours the game's profession window uses.
ns.DIFF_HEX = { orange = "ff8040", yellow = "ffff00", green = "40bf40", grey = "808080" }

function ns.DiffText(color, text)
    if not (color and ns.DIFF_HEX[color]) then return text or "" end
    return "|cff" .. ns.DIFF_HEX[color] .. (text or L[color]) .. "|r"
end

-- A recipe's name in its difficulty colour, like the profession window (the
-- item quality stays on the icon border and in the tooltip). Without a colour:
-- plain text colour, so a green item never reads as a green recipe.
function ns.RecipeText(step, color)
    local name = step.out and ns.ItemName(step.out) or ns.SpellName(step.spell, step.name)
    if color and ns.DIFF_HEX[color] then return "|cff" .. ns.DIFF_HEX[color] .. name .. "|r" end
    return name
end

-- "Recipe colour: yellow" for icon tooltips (the word, for anyone who can't tell the colours apart).
function ns.RecipeColorLine(color)
    if not (color and ns.DIFF_HEX[color]) then return nil end
    return L["Recipe colour: %s"]:format(ns.DiffText(color, L[color]))
end

-- Which path uses a recipe spell: "tailoring" | "enchanting" | nil (alternatives included).
local pathSpells
function ns.PathProfession(spell)
    if not pathSpells then
        pathSpells = {}
        for prof, list in pairs({ tailoring = ns.TAILORING, enchanting = ns.ENCHANTING }) do
            for _, s in ipairs(list or {}) do
                pathSpells[s.spell] = prof
                if s.alts then
                    for _, a in ipairs(s.alts) do pathSpells[a.spell] = prof end
                end
            end
        end
    end
    return spell and pathSpells[spell] or nil
end

-- Colour of a recipe at a skill level: "orange" | "yellow" | "green" | "grey" | nil.
function ns.RecipeColor(spell, skill)
    local t = ns.RECIPE_SKILL and spell and ns.RECIPE_SKILL[spell]
    if not (t and skill and t[4] and t[4] > 0) then return nil end
    if skill >= t[4] then return "grey" end
    if t[3] > 0 and skill >= t[3] then return "green" end
    if t[2] > 0 and skill >= t[2] then return "yellow" end
    if t[2] > 0 then return "orange" end
    return nil
end

-- Crafts left for a step, made honest by the recipe colour.
-- Returns n, about (true when scaled up), color.
local YELLOW_PER_POINT, GREEN_PER_POINT = 1.6, 4
function ns.EstimateCrafts(prof, step, skill)
    local base = ns.RemainingCrafts(step, skill or 0)
    local color = skill and ns.RecipeColor(step.spell, skill) or nil
    -- Add up point by point: a recipe that is orange now may turn yellow and
    -- green before the step ends.
    if color and color ~= "grey" then
        local est = 0
        for p = max(skill, step.from), step.to - 1 do
            local c = ns.RecipeColor(step.spell, p)
            if c == "orange" then est = est + 1
            elseif c == "yellow" then est = est + YELLOW_PER_POINT
            elseif c == "green" then est = est + GREEN_PER_POINT
            else break end -- grey: no more skill-ups from this recipe
        end
        est = ceil(est)
        if est > base then return est, true, color end
    end
    return base, false, color
end

---------------------------------------------------------------------------
-- Choosing what to craft now: the guide's step, or one of its alternatives
-- when it's clearly better for you (you know it, it's orange, your bags
-- cover it, or its missing mats are cheaper today).
---------------------------------------------------------------------------
local function knownForSure(prof, s)
    if ns.KnowsSpell(s.spell) then return true end
    return (ns.RecipeLearnedState and ns.RecipeLearnedState(prof, s.spell) == true) or false
end

local function isVendor(id)
    local src = ns.SOURCES and ns.SOURCES[id]
    return src and src.vendor and true or false
end

-- How far bags + bank get you with a step for n crafts:
-- { all, cost (AH copper for what's missing; nil if a price is unknown), key, keyHave }
-- key = the non-vendor mat you hold most of (for "You have 80 Wool Cloth").
local function coverage(s, crafts)
    local res = { all = true, cost = 0 }
    local key, keyHave = nil, -1
    for _, m in ipairs(ns.Mats(s, crafts)) do
        if not isVendor(m.id) and m.have > keyHave then key, keyHave = m.id, m.have end
        if not m.ok then
            res.all = false
            if not isVendor(m.id) then
                local p = ns.AHPrice(m.id)
                if p and res.cost then res.cost = res.cost + p * (m.need - m.have) else res.cost = nil end
            end
        end
    end
    res.key, res.keyHave = key, max(0, keyHave)
    return res
end
ns.StepCoverage = coverage

-- AH copper per skill point for the rest of a step (mats in your bags are free),
-- or nil when a price is unknown. Also returns the coverage.
local function costPerPoint(prof, s, skill)
    local points = s.to - max(skill, s.from)
    if points <= 0 then return nil end
    local cov = coverage(s, (ns.EstimateCrafts(prof, s, skill)))
    if not cov.cost then return nil end
    return cov.cost / points, cov
end

-- Any recipe as a step: the guide's alternative when it is one, else
-- a step of its own from your skill to `to` (or where the recipe turns grey),
-- with the game's reagents. nil without colours or reagents.
local function recipeStep(main, spell, skill, to)
    for _, a in ipairs(main.alts or {}) do
        if a.spell == spell and a.to > skill then return a end
    end
    local t = ns.RECIPE_SKILL and ns.RECIPE_SKILL[spell]
    if not t then return nil end
    to = min(to, t[4])
    -- Yellow now: price it only while it stays yellow (green costs ~4 crafts a point).
    if t[2] and t[3] and skill >= t[2] and t[3] > skill then to = min(to, t[3]) end
    if to <= skill then return nil end
    local mats = ns.EnchantMats and ns.EnchantMats(spell) or {}
    if #mats == 0 then return nil end
    return { from = skill, to = to, spell = spell, name = ns.SpellName(spell), count = to - skill, mats = mats,
             out = ns.RecipeOutput and ns.RecipeOutput(spell) }
end

-- Orange right now: RecipeColor also says "orange" below the recipe's skill (red in
-- the game, no skill-ups), so check its first orange point too (0 = unknown).
local function orangeNow(spell, skill)
    local t = ns.RECIPE_SKILL and ns.RECIPE_SKILL[spell]
    return t and (t[1] == 0 or skill >= t[1]) and ns.RecipeColor(spell, skill) == "orange" or false
end

-- Still gives skill most of the time: "orange", "yellow", or nil.
local function skillUpColor(spell, skill)
    if orangeNow(spell, skill) then return "orange" end
    return ns.RecipeColor(spell, skill) == "yellow" and "yellow" or nil
end

-- Fills e.perPoint, e.cov (missing mats at AH, per point), e.value (all mats at AH,
-- per point, bags included; nil if a price is unknown), e.count (mats per point),
-- or e.noPrice. Yellow points count their misses (EstimateCrafts).
local function priceEntry(prof, e, skill)
    local s = e.step
    local points = s.to - max(skill, s.from)
    if points <= 0 then return e end
    local crafts = (ns.EstimateCrafts(prof, s, skill))
    e.perPoint, e.cov = costPerPoint(prof, s, skill)
    local value, count = 0, 0
    for _, m in ipairs(ns.Mats(s, crafts)) do
        if not isVendor(m.id) then
            local p = ns.AHPrice(m.id)
            if p and value then value = value + p * m.need else value = nil end
            count = count + m.need
            if not e.perPoint and not m.ok and not p and not e.noPrice then e.noPrice = m.id end
        end
    end
    e.value = value and value / points
    e.count = count / points
    return e
end

-- Cheaper per skill point: missing mats first (bags are free), then what all
-- the mats are worth, then how many it eats. Unpriced last.
local function cheaper(a, b)
    if (a.perPoint ~= nil) ~= (b.perPoint ~= nil) then return a.perPoint ~= nil end
    if a.perPoint and a.perPoint ~= b.perPoint then return a.perPoint < b.perPoint end
    if a.value and b.value and a.value ~= b.value then return a.value < b.value end
    if a.count and b.count and a.count ~= b.count then return a.count < b.count end
    return a.spell < b.spell
end

-- Every orange or yellow recipe you know in a profession, cheapest per skill point
-- first (unpriced last): { spell, color, step, perPoint, cov, value, count,
-- noPrice = item ID without an AH price, noMats = true }.
-- `main` = the guide's step for your skill; `to` = where to price up to.
local function knownOranges(prof, main, skill, to)
    local list = {}
    local pool = (prof == "enchanting" and ns.ENCHANT_SKILL) or (prof == "tailoring" and ns.TAILOR_SKILL)
    if not pool then return list end
    for spell in pairs(pool) do
        local color = skillUpColor(spell, skill)
        if color and knownForSure(prof, { spell = spell }) then
            local e = { spell = spell, color = color, step = recipeStep(main, spell, skill, to) }
            if e.step then
                priceEntry(prof, e, skill)
            else
                e.noMats = true
            end
            table.insert(list, e)
        end
    end
    table.sort(list, cheaper)
    return list
end

-- For "/dusty orange": the list above at your skill, priced to the guide step's end.
function ns.KnownOranges(prof, skill)
    local main = skill and ns.CurrentStep(prof, skill)
    if not main then return {} end
    return knownOranges(prof, main, skill, main.to)
end

-- The cheapest orange (or yellow) recipe you know, per skill point, up to `to`.
-- Returns nil or { step, perPoint, cov }. `skip` = spells not to offer;
-- `cur` = the recipe on show: a yellow one is offered only when it beats it.
local function cheapestOrange(prof, main, skill, to, skip, cur)
    for _, e in ipairs(knownOranges(prof, main, skill, to)) do
        if e.perPoint and not skip[e.spell] and (e.color == "orange" or not cur or cheaper(e, cur)) then
            return e
        end
    end
    return nil
end

-- Returns nil when the path is done (or skill unknown), else
-- { main (the guide's step), step (what to craft), idx, steps,
--   reason = nil | "learned" | "color" | "bags" | "cost",
--   crafts, about, color (of step), mainColor, mainCov, cov,
--   grey = true when the guide's recipe is grey and nothing better is known,
--   cheap = { step, perPoint, cov } when other (or step) is the cheapest orange
--           (or better yellow) recipe you know }
function ns.ChooseStep(prof, skill)
    if not skill then return nil end
    local main, idx, steps = ns.CurrentStep(prof, skill)
    if not main then return nil end
    local res = { main = main, step = main, idx = idx, steps = steps }
    local mainColor = ns.RecipeColor(main.spell, skill)
    res.mainColor = mainColor

    local alts = {}
    for _, a in ipairs(main.alts or {}) do
        if a.to > skill and a.spell ~= main.spell then table.insert(alts, a) end
    end
    local function usable(s)
        if s.spell == main.spell or not knownForSure(prof, s) then return false end
        local c = ns.RecipeColor(s.spell, skill)
        if c == "grey" then return false end
        return true, c
    end
    local function finish()
        local picked = ns.char and ns.char.pick and ns.char.pick[prof]
        -- Nothing else on offer: the cheapest other orange recipe you know, or a
        -- yellow one that beats what's shown (its cost shows, so you can compare).
        -- The one you swapped to stays while it is orange or yellow, even if
        -- another got cheaper since.
        if not res.other then
            local skip = { [main.spell] = true, [res.step.spell] = true }
            local c
            if picked and not skip[picked] and skillUpColor(picked, skill)
                and knownForSure(prof, { spell = picked }) then
                local s = recipeStep(main, picked, skill, res.step.to)
                if s then
                    local cpp, cov = costPerPoint(prof, s, skill)
                    c = { step = s, perPoint = cpp, cov = cov }
                end
            end
            if not c then
                local cur = priceEntry(prof, { spell = res.step.spell, step = res.step }, skill)
                c = cheapestOrange(prof, main, skill, res.step.to, skip, cur)
            end
            if c then
                res.other, res.cheap = c.step, c
                -- what the shown recipe costs to the same point, for the Swap tooltip
                local mainCpp, mainCov = costPerPoint(prof, res.step, skill)
                if mainCpp then c.mainCost = mainCov.cost end
            end
        end
        -- The player swapped to the other recipe on Today: honour it while it's still an option.
        if picked and res.other and res.other.spell == picked then
            res.step, res.other = res.other, res.step
            res.reason = (res.step ~= main) and "picked" or nil
        end
        local n, about, color = ns.EstimateCrafts(prof, res.step, skill)
        res.crafts, res.about, res.color = n, about, color
        return res
    end

    -- 1. You don't know the guide's recipe, but you know an alternative.
    local mainLearned = ns.KnowsSpell(main.spell) or (ns.RecipeLearnedState and ns.RecipeLearnedState(prof, main.spell))
    if mainLearned == false then
        for _, a in ipairs(alts) do
            if usable(a) then
                res.step, res.reason = a, "learned"
                return finish()
            end
        end
    end

    -- 2. The guide's recipe turned yellow (or worse) and you know an orange one
    --    (an alternative, or the next step). If it's grey, anything better.
    local mr = mainColor and RANK[mainColor]
    if mr and mr >= 2 then
        local cands = {}
        for _, a in ipairs(alts) do table.insert(cands, a) end
        local nxt = steps[idx + 1]
        if nxt then
            table.insert(cands, nxt)
            for _, a in ipairs(nxt.alts or {}) do table.insert(cands, a) end
        end
        local best, br
        for _, s in ipairs(cands) do
            local ok, c = usable(s)
            local r = c and RANK[c]
            if ok and r and r < mr and (r == 1 or mr == 4) and (not br or r < br) then best, br = s, r end
        end
        if best then
            -- Yellow (not grey) and your bags cover the guide's recipe but not the
            -- orange one: keep crafting what you saved mats for; Today offers the swap.
            if mr < 4 then
                local mainCov = coverage(main, (ns.EstimateCrafts(prof, main, skill)))
                res.mainCov = mainCov
                if mainCov.all and not coverage(best, (ns.EstimateCrafts(prof, best, skill))).all then
                    res.other = best
                    return finish()
                end
            end
            res.step, res.reason = best, "color"
            if mainLearned ~= false and mr < 4 then res.other = main end
            return finish()
        end
        if mr == 4 then res.grey = true end
    end

    -- 3. Bags, then prices, among the step and its alternatives.
    if #alts > 0 then
        local mainCov = coverage(main, (ns.EstimateCrafts(prof, main, skill)))
        res.mainCov = mainCov
        if not mainCov.all then
            local okAlts = {}
            for _, a in ipairs(alts) do
                local ok, c = usable(a)
                -- never trade the guide's recipe for a worse colour
                if ok and not (c and mr and RANK[c] > mr) then table.insert(okAlts, a) end
            end
            local covs = {}
            for i, a in ipairs(okAlts) do
                covs[i] = coverage(a, (ns.EstimateCrafts(prof, a, skill)))
                if covs[i].all then
                    res.step, res.reason, res.cov = a, "bags", covs[i]
                    if mainLearned ~= false then res.other = main end
                    return finish()
                end
            end
            if mainCov.cost and mainCov.cost > 0 then
                local best, bestCov
                for i, a in ipairs(okAlts) do
                    local cov = covs[i]
                    if cov.cost and cov.cost < mainCov.cost * 0.75 and mainCov.cost - cov.cost >= 2000
                        and (not bestCov or cov.cost < bestCov.cost) then
                        best, bestCov = a, cov
                    end
                end
                if best then
                    res.step, res.reason, res.cov = best, "cost", bestCov
                    if mainLearned ~= false then res.other = main end
                    return finish()
                end
            end
        end
    end
    return finish()
end

---------------------------------------------------------------------------
-- What's still needed up to your current trainer cap, and what it costs.
---------------------------------------------------------------------------
-- Returns totals[id], order, cap, produced[id]: what your own remaining steps
-- make (bolts...), which you don't have to buy.
function ns.CapNeeds(prof, snap)
    local p = snap and snap[prof]
    local skill = p and p.skill or 0
    local cap = p and p.max or 75
    if cap <= skill then cap = min(300, skill + 75) end
    local totals, order, produced = {}, {}, {}
    for _, s in ipairs(ns.Steps(prof)) do
        if skill < s.to and s.from < cap then
            local crafts
            if p and skill >= s.from then crafts = ns.EstimateCrafts(prof, s, skill)
            else crafts = ns.RemainingCrafts(s, skill) end
            if s.out then produced[s.out] = (produced[s.out] or 0) + crafts end
            for _, m in ipairs(s.mats) do
                if not totals[m[1]] then totals[m[1]] = 0 table.insert(order, m[1]) end
                totals[m[1]] = totals[m[1]] + m[2] * crafts
            end
        end
    end
    return totals, order, cap, produced
end

-- How many of an item you still have to get (not counting what you'll make).
function ns.CapMissing(totals, produced, id)
    return max(0, (totals[id] or 0) - (produced[id] or 0) - ns.Count(id))
end

-- nil without Auctionator prices, else
-- { cap, cost, unknown (some items unpriced), top (itemID costing most), money, short, done }
function ns.CapBudget(prof, snap)
    if not (snap and snap[prof] and ns.HasAuctionator()) then return nil end
    local totals, order, cap, produced = ns.CapNeeds(prof, snap)
    local cost, unknown, priced, missingAny = 0, false, false, false
    local top, topCost, oldCost = nil, 0, 0
    for _, id in ipairs(order) do
        local missing = ns.CapMissing(totals, produced, id)
        if missing > 0 and not isVendor(id) then
            missingAny = true
            local p = ns.AHPrice(id)
            if p then
                priced = true
                local c = p * missing
                cost = cost + c
                if ns.AHPriceOld(id) then oldCost = oldCost + c end
                if c > topCost then top, topCost = id, c end
            else
                unknown = true
            end
        end
    end
    if missingAny and not priced then return nil end -- no AH scan for these items yet
    local money = snap.money or 0
    return { cap = cap, cost = cost, unknown = unknown, top = top, money = money,
             short = max(0, cost - money), done = not missingAny,
             old = cost > 0 and oldCost * 2 > cost } -- most of the cost uses prices older than 2 days
end

-- "Reaching 225: about 14g at today's prices. You have 9g; short 5g, mostly Silk Cloth."
function ns.BudgetText(b, compact)
    if not b then return nil end
    if b.done then
        return L["Reaching %d: you already have every Auction House mat."]:format(b.cap)
    end
    local plus = b.unknown and "+" or ""
    local s = L["Reaching %d: about %s%s at today's prices."]:format(b.cap, ns.Money(b.cost, true), plus)
    if b.short > 0 then
        local most = b.top and L[", mostly %s"]:format(ns.ItemName(b.top)) or ""
        if compact then
            s = s .. " " .. L["Short %s%s."]:format(ns.Money(b.short, true), most)
        else
            s = s .. " " .. L["You have %s; short %s%s."]:format(ns.Money(b.money, true), ns.Money(b.short, true), most)
        end
    elseif compact then
        s = s .. " " .. L["You can afford it."]
    else
        s = s .. " " .. L["You have %s: you can afford it."]:format(ns.Money(b.money, true))
    end
    if b.old then s = s .. " " .. ns.Color("warn", L["(old prices)"]) end
    return s
end
