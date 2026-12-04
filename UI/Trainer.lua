-- DustyThready: "For your next steps" panel, docked to the right of the trainer
-- window. At a Tailoring or Enchanting trainer it lists what this trainer
-- teaches that your path needs: the rank to train now (ns.TrainingNeed) and
-- the path recipes (alternatives included) you can learn now, earliest step
-- first, and learns them all in one click ("Learn these").
-- No secure frames here; it hangs off ClassTrainerFrame, never our main window.
--
-- Trainer API on WoW Forever (from QuestieTrace / RXPGuides / Leatrix Plus):
-- GetTrainerServiceInfo(i) answers name, type, icon, level, rank there (the
-- classic order is name, rank, type: both are read). Learning a service
-- reorders the list, so every purchase looks its service up again by spell.
local _, ns = ...
local L = ns.L
local UI, C = ns.UI, ns.C

local W, PAD, ROW_H = 290, 10, 26
local BUY_DELAY = 0.5 -- seconds between two purchases (the list refreshes in between)
local panel
local trainerShown = false
local learning = false
local result       -- what a "Learn these" run left (text), until the window closes
local idCache = {} -- "name|rank" -> { spellID, itemID } for this visit (tooltips are costly)
local pending = false

local PROF_LABEL = { tailoring = "Tailoring", enchanting = "Enchanting" }
local PROFS = { "tailoring", "enchanting" }
local TYPES = { available = true, unavailable = true, used = true }
-- The rank spells (what the trainer sells as "Journeyman", "Expert"...).
local RANK_SPELLS = {
    tailoring  = { apprentice = 3908, journeyman = 3909, expert = 3910, artisan = 12180 },
    enchanting = { apprentice = 7411, journeyman = 7412, expert = 7413, artisan = 13920 },
}

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------
local function unpackOk(ok, ...)
    if ok then return ... end
end

-- pcall that returns the function's values (nothing when it fails or is missing).
local function try(fn, ...)
    if type(fn) ~= "function" then return nil end
    return unpackOk(pcall(fn, ...))
end

local function low(s)
    if type(s) ~= "string" or s == "" then return nil end
    return s:lower()
end

local function money()
    return tonumber(ns.clean((try(GetMoney)))) or 0
end

local function inCombat()
    return InCombatLockdown and InCombatLockdown() and true or false
end

local function spellSubtext(id)
    local fn = (C_Spell and C_Spell.GetSpellSubtext) or _G.GetSpellSubtext
    local s = ns.clean((try(fn, id)))
    return type(s) == "string" and s ~= "" and s or nil
end

---------------------------------------------------------------------------
-- Reading the trainer: one service = { index, name, sub, kind, cost, req,
-- spellID, itemID }. kind: "available" | "unavailable" | "used".
---------------------------------------------------------------------------
local function serviceIDs(i, key)
    local c = idCache[key]
    if c then return c[1], c[2] end
    local spellID, itemID
    if C_TooltipInfo and C_TooltipInfo.GetTrainerService and Enum and Enum.TooltipDataType then
        local data = try(C_TooltipInfo.GetTrainerService, i)
        if type(data) == "table" then
            local id = tonumber(ns.clean(data.id))
            local t = ns.clean(data.type)
            if t == Enum.TooltipDataType.Spell then spellID = id
            elseif t == Enum.TooltipDataType.Item then itemID = id end
        end
    end
    if not itemID then
        local link = ns.clean((try(_G.GetTrainerServiceItemLink, i)))
        if type(link) == "string" then itemID = tonumber(link:match("item:(%d+)")) end
    end
    if spellID or itemID then idCache[key] = { spellID, itemID } end
    return spellID, itemID
end

local function readService(i)
    local a, b, c, _, e = try(GetTrainerServiceInfo, i)
    a, b, c, e = ns.clean(a), ns.clean(b), ns.clean(c), ns.clean(e)
    local name, kind, sub
    if TYPES[b] then
        name, kind, sub = a, b, e      -- Forever: name, type, icon, level, rank
    elseif TYPES[c] then
        name, sub, kind = a, b, c      -- classic: name, rank, type
    end
    if type(name) ~= "string" or name == "" or not kind then return nil end -- headers, not loaded yet
    if type(sub) ~= "string" or sub == "" then sub = nil end
    local cost = tonumber(ns.clean((try(GetTrainerServiceCost, i)))) or 0
    local _, req = try(GetTrainerServiceSkillReq, i)
    req = tonumber(ns.clean(req))
    -- Ranks can share a name ("Tailoring"): requirement and cost tell them apart.
    local key = name .. "|" .. (sub or "") .. "|" .. tostring(req or 0) .. "|" .. tostring(cost)
    local spellID, itemID = serviceIDs(i, key)
    return { index = i, name = name, sub = sub, kind = kind, cost = cost, req = req,
             spellID = spellID, itemID = itemID }
end

-- false only when the client says this is a class or pet trainer.
local function maybeTradeskillTrainer()
    if C_Trainer and C_Trainer.GetTrainerType then
        local t = tonumber(ns.clean((try(C_Trainer.GetTrainerType))))
        if t then return t ~= 0 and t ~= 3 end -- Forever: 0 general, 2 tradeskills, 3 pet
    end
    if IsTradeskillTrainer then
        local ok, v = pcall(IsTradeskillTrainer)
        if ok then return ns.clean(v) and true or false end
    end
    return true
end

---------------------------------------------------------------------------
-- Matching services to the path
---------------------------------------------------------------------------
-- Path recipes of a profession, one entry per spell: { spell, step, from, to }
-- (the skill range covers every step that uses it), found by spell, crafted
-- item or (localized) name.
local function pathIndex(prof)
    local bySpell, byItem, byName = {}, {}, {}
    local function add(s)
        local e = bySpell[s.spell]
        if e then
            e.from, e.to = math.min(e.from, s.from), math.max(e.to, s.to)
            return
        end
        e = { spell = s.spell, step = s, from = s.from, to = s.to }
        bySpell[s.spell] = e
        if s.out then
            byItem[s.out] = byItem[s.out] or e
            local n = low(ns.ItemName(s.out))
            if n then byName[n] = byName[n] or e end
        end
        local n = low(ns.SpellName(s.spell, s.name))
        if n then byName[n] = byName[n] or e end
        n = low(s.name)
        if n then byName[n] = byName[n] or e end
    end
    for _, s in ipairs(ns.Steps(prof) or {}) do
        add(s)
        if s.alts then
            for _, a in ipairs(s.alts) do add(a) end
        end
    end
    return { bySpell = bySpell, byItem = byItem, byName = byName }
end

-- Which rank (ns.RANKS entry) a service teaches, or nil.
local function rankOf(prof, svc)
    local spells = RANK_SPELLS[prof]
    if svc.spellID then
        for _, r in ipairs(ns.RANKS) do
            if spells[r.key] == svc.spellID then return r end
        end
    end
    -- No ID: the service carries the rank spell's name ("Tailoring", maybe the
    -- same for every rank); its rank text or skill requirement tells them apart.
    local nm = low(svc.name)
    local hits = {}
    for _, r in ipairs(ns.RANKS) do
        if spells[r.key] and low(ns.SpellName(spells[r.key], "")) == nm then table.insert(hits, r) end
    end
    if #hits <= 1 then return hits[1] end
    local sub = low(svc.sub)
    if sub then
        for _, r in ipairs(hits) do
            if low(spellSubtext(spells[r.key])) == sub then return r end
        end
        for _, r in ipairs(hits) do
            local word = low(L[r.name])
            if (word and sub:find(word, 1, true)) or sub:find(r.name:lower(), 1, true) then return r end
        end
    end
    for _, r in ipairs(hits) do
        if svc.req and r.at > 0 and svc.req == r.at then return r end
    end
    return nil
end

-- Everything the panel needs, or nil when this trainer teaches neither path.
-- { prof, skill, rank = { r, svc } | nil, missingRank = r | nil, now = { {e, svc} },
--   laterSkill = n, laterSkillAt = minimum skill, laterOther = n, byKey = { key -> svc } }
local function scan(snap)
    if not maybeTradeskillTrainer() then return nil end
    local n = tonumber(ns.clean((try(GetNumTrainerServices)))) or 0
    if n <= 0 then return nil end
    local idx, found = {}, {}
    for _, prof in ipairs(PROFS) do
        idx[prof] = pathIndex(prof)
        found[prof] = { ranks = {}, recipes = {}, hits = 0 }
    end
    for i = 1, n do
        local svc = readService(i)
        if svc then
            for _, prof in ipairs(PROFS) do
                local f = found[prof]
                local r = rankOf(prof, svc)
                if r then
                    f.ranks[r.key] = f.ranks[r.key] or svc
                    f.hits = f.hits + 1
                else
                    local ix = idx[prof]
                    local e = (svc.spellID and ix.bySpell[svc.spellID]) or (svc.itemID and ix.byItem[svc.itemID])
                        or ix.byName[low(svc.name) or ""]
                    if e then
                        table.insert(f.recipes, { e = e, svc = svc })
                        f.hits = f.hits + 1
                    end
                end
            end
        end
    end
    -- One trainer, one profession: the one with the most matches.
    local prof
    for _, p in ipairs(PROFS) do
        if found[p].hits > 0 and (not prof or found[p].hits > found[prof].hits) then prof = p end
    end
    if not prof then return nil end

    local f = found[prof]
    local skill = snap[prof] and snap[prof].skill or 0
    local res = { prof = prof, skill = skill, now = {}, laterSkill = 0, laterOther = 0, byKey = {} }
    for key, svc in pairs(f.ranks) do res.byKey["rank:" .. key] = svc end

    local train = ns.TrainingNeed(prof, snap)
    if train and train.ready then
        local svc = f.ranks[train.rank.key]
        if svc and svc.kind == "available" then
            res.rank = { r = train.rank, svc = svc }
        elseif not svc then
            res.missingRank = train.rank -- this trainer can't teach it (or not yet)
        end
    end

    local seen = {}
    for _, m in ipairs(f.recipes) do
        local e, svc = m.e, m.svc
        if not seen[e.spell] and svc.kind ~= "used" and e.to > skill and not ns.KnowsSpell(e.spell) then
            seen[e.spell] = true
            res.byKey["spell:" .. e.spell] = svc
            if svc.kind == "available" then
                table.insert(res.now, m)
            elseif svc.req and svc.req > skill then
                res.laterSkill = res.laterSkill + 1
                res.laterSkillAt = math.min(res.laterSkillAt or svc.req, svc.req)
            else
                res.laterOther = res.laterOther + 1 -- needs the next rank (or a level)
            end
        end
    end
    table.sort(res.now, function(x, y)
        if x.e.from ~= y.e.from then return x.e.from < y.e.from end
        if x.svc.cost ~= y.svc.cost then return x.svc.cost < y.svc.cost end
        return x.e.spell < y.e.spell
    end)
    return res
end

-- The "Learn these" list, in order: { key, cost }.
local function planOf(res)
    local plan = {}
    if res.rank then table.insert(plan, { key = "rank:" .. res.rank.r.key, cost = res.rank.svc.cost }) end
    for _, m in ipairs(res.now) do
        table.insert(plan, { key = "spell:" .. m.e.spell, cost = m.svc.cost })
    end
    return plan
end

---------------------------------------------------------------------------
-- Learning: one purchase every BUY_DELAY seconds. Before each one the list is
-- read again and the service found by its spell (indexes move after a buy).
-- Stops at the first one you can't afford and says what's left.
---------------------------------------------------------------------------
local update -- forward

local function learnList(plan)
    if learning or not trainerShown or inCombat() or not BuyTrainerService or #plan == 0 then return end
    learning = true
    result = nil
    local pos = 0
    local function finish(leftFrom)
        learning = false
        if leftFrom then
            local n, cost = 0, 0
            for j = leftFrom, #plan do n = n + 1 cost = cost + plan[j].cost end
            if n == 1 then
                result = L["Not enough money for the last one (%s)."]:format(ns.Money(cost, true))
            else
                result = L["Not enough money for the last %d (%s)."]:format(n, ns.Money(cost, true))
            end
        end
        ns:RequestRefresh()
        if update then update() end
    end
    local function nextOne()
        if not trainerShown then return finish() end
        if inCombat() then
            learning = false
            result = L["Stopped: you're in combat."]
            if update then update() end
            return
        end
        pos = pos + 1
        local item = plan[pos]
        if not item then return finish() end
        local res = scan(ns.Snapshot())
        local svc = res and res.byKey[item.key]
        if not (svc and svc.kind == "available") then
            return nextOne() -- learned already, or gone from the list: the next one
        end
        if svc.cost > money() then return finish(pos) end
        pcall(BuyTrainerService, svc.index)
        C_Timer.After(BUY_DELAY, nextOne)
    end
    if update then update() end -- buttons off while learning
    nextOne()
end

local function learnOne(key)
    if learning or not trainerShown or inCombat() or not BuyTrainerService then return end
    local res = scan(ns.Snapshot())
    local svc = res and res.byKey[key]
    if svc and svc.kind == "available" and svc.cost <= money() then
        pcall(BuyTrainerService, svc.index)
    end
    C_Timer.After(0.3, function() ns:RequestRefresh() end)
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
local function makeRow(p)
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(W - 2 * PAD, ROW_H)
    r.icon = UI.ItemButton(r, 22)
    r.icon:SetPoint("LEFT", 0, 0)
    r.btn = UI.Button(r, L["Learn"], 50, 20, nil, "ghost")
    r.btn:SetPoint("RIGHT", 0, 0)
    r.cost = UI.Text(r, 11, C.text, "RIGHT")
    r.cost:SetWordWrap(false)
    r.name = UI.Text(r, 12, C.text)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 1)
    r.name:SetPoint("RIGHT", r.cost, "LEFT", -6, 0)
    r.name:SetWordWrap(false)
    r.sub = UI.Text(r, 10, C.muted)
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1)
    r.sub:SetPoint("RIGHT", r.cost, "LEFT", -6, 0)
    r.sub:SetWordWrap(false)
    return r
end

local function build()
    local p = UI.Panel(UIParent, C.bg, C.violet, 0.97)
    panel = p
    p:SetWidth(W)
    p:SetHeight(80)
    p:EnableMouse(true)
    p:SetClampedToScreen(true)
    p:Hide()
    if ns.EnableNpcLinks then ns.EnableNpcLinks(p) end -- "Go to <trainer>" in the note

    p.close = UI.Button(p, "x", 18, 18, function() p.dismissed = true p:Hide() end, "ghost")
    p.close:SetPoint("TOPRIGHT", -6, -6)
    p.close.tip = L["Hide for this visit."]

    p.title = UI.Text(p, 13, C.violet)
    p.title:SetPoint("TOPLEFT", PAD, -9)
    p.title:SetPoint("RIGHT", p.close, "LEFT", -6, 0)
    p.title:SetWordWrap(false)
    p.title:SetText(L["For your next steps"])

    p.caps = UI.Text(p, 10, C.muted)
    p.caps:SetPoint("TOPLEFT", PAD, -27)
    p.caps:SetWidth(W - 2 * PAD)

    p.learn = UI.Button(p, "", W - 2 * PAD, 26, nil, "primary")
    p.later = UI.Text(p, 10, C.muted)
    p.later:SetWidth(W - 2 * PAD)
    p.later:SetSpacing(2)
    p.note = UI.Text(p, 10, C.warn)
    p.note:SetWidth(W - 2 * PAD)
    p.note:SetSpacing(2)

    p.rows = UI.Pool(function() return makeRow(p) end)
    return p
end

-- Docked to the trainer window when it is there (another UI may replace it).
local function dock(p)
    local tf = _G.ClassTrainerFrame
    if tf and tf:IsShown() then
        if p:GetParent() ~= tf then p:SetParent(tf) end
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", tf, "TOPRIGHT", 4, 0)
    else
        if p:GetParent() ~= UIParent then p:SetParent(UIParent) end
        p:ClearAllPoints()
        p:SetPoint("CENTER", UIParent, "CENTER", 300, 0)
    end
end

local function setEnabledLook(b, on)
    b:SetEnabled(on)
    b:SetAlpha(on and 1 or 0.55)
end

local function placeRow(p, r, y, cost, key, showBtn, cash, combat)
    r:SetPoint("TOPLEFT", PAD, -y)
    r.cost:ClearAllPoints()
    if showBtn then
        r.btn:Show()
        r.cost:SetPoint("RIGHT", r.btn, "LEFT", -6, 0)
        r.btn.tip = L["Learns this one now."]
        setEnabledLook(r.btn, cost <= cash and not learning and not combat)
        r.btn:SetScript("OnClick", function() learnOne(key) end)
    else
        r.btn:Hide()
        r.cost:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    end
    r.cost:SetWidth(0) -- sizes to its text
    r.cost:SetText(cost > 0 and ns.Money(cost, true) or L["free"])
end

-- Fills the panel; returns false when there is nothing on the path to learn here.
local function fill(p)
    local snap = ns.Snapshot()
    local res = scan(snap)
    if not res then return false end
    local plan = planOf(res)
    local trainersHint
    if res.missingRank then
        local t = ns.TrainersFor(res.prof, res.missingRank.key, snap.faction)[1]
        if t then
            trainersHint = L["%s isn't taught here. Go to %s, %s."]:format(L[res.missingRank.name],
                ns.NpcLink and ns.NpcLink(t[1]) or t[1], ns.ZoneName(t[2]))
        else
            trainersHint = L["%s isn't taught here."]:format(L[res.missingRank.name])
        end
    end
    if #plan == 0 and not trainersHint then return false end

    dock(p)
    p.rows:Release()
    p.caps:SetText(L["%s at %d: what your path learns here, earliest first."]:format(L[PROF_LABEL[res.prof]], res.skill))
    local y = 27 + p.caps:GetStringHeight() + 8
    local cash = money()
    local combat = inCombat()
    local many = #plan > 1

    if res.rank then
        local r = p.rows:Get()
        local rk, svc = res.rank.r, res.rank.svc
        r.icon:SetSpellIcon(RANK_SPELLS[res.prof][rk.key])
        r.name:SetText(L["Train %s"]:format(L[rk.name]))
        r.sub:SetText(L["Raises your skill cap to %d"]:format(rk.cap))
        placeRow(p, r, y, svc.cost, "rank:" .. rk.key, many, cash, combat)
        y = y + ROW_H + 2
    end

    for _, m in ipairs(res.now) do
        local r = p.rows:Get()
        local e, svc = m.e, m.svc
        if e.step.out then r.icon:SetItem(e.step.out) else r.icon:SetSpellIcon(e.spell) end
        r.name:SetText(ns.RecipeText(e.step, ns.RecipeColor(e.spell, res.skill)))
        r.sub:SetText(L["used at %d-%d"]:format(e.from, e.to))
        placeRow(p, r, y, svc.cost, "spell:" .. e.spell, many, cash, combat)
        y = y + ROW_H + 2
    end

    -- One bright button: the rank + every path recipe, in order.
    p.learn:Hide()
    if #plan > 0 then
        local total = 0
        for _, it in ipairs(plan) do total = total + it.cost end
        y = y + 4
        p.learn:ClearAllPoints()
        p.learn:SetPoint("TOPLEFT", PAD, -y)
        p.learn:Show()
        if combat then
            p.learn:SetLabel(L["In combat"])
        elseif learning then
            p.learn:SetLabel(L["Learning..."])
        else
            p.learn:SetLabel((many and L["Learn these (%s)"] or L["Learn it (%s)"]):format(ns.Money(total, true)))
        end
        p.learn.tip = (total <= cash) and L["Learns everything listed above, in order."]
            or L["You have %s: learns in order until the money runs out."]:format(ns.Money(cash, true))
        setEnabledLook(p.learn, not combat and not learning and (plan[1].cost <= cash))
        p.learn:SetScript("OnClick", function() learnList(plan) end)
        y = y + 26 + 6
    end

    -- Quiet: what this trainer will teach you later.
    local laterLines = {}
    if res.laterSkill > 0 then
        table.insert(laterLines, res.laterSkill == 1 and L["Later: 1 more at skill %d+"]:format(res.laterSkillAt)
            or L["Later: %d more at skill %d+"]:format(res.laterSkill, res.laterSkillAt))
    end
    if res.laterOther > 0 then
        table.insert(laterLines, res.laterOther == 1 and L["Later: 1 more after your next rank."]
            or L["Later: %d more after your next rank."]:format(res.laterOther))
    end
    if trainersHint then table.insert(laterLines, trainersHint) end
    p.later:ClearAllPoints()
    if #laterLines > 0 then
        p.later:SetPoint("TOPLEFT", PAD, -y)
        p.later:SetText(table.concat(laterLines, "\n"))
        p.later:Show()
        y = y + p.later:GetStringHeight() + 6
    else
        p.later:Hide()
    end

    p.note:ClearAllPoints()
    if result then
        p.note:SetPoint("TOPLEFT", PAD, -y)
        p.note:SetText(result)
        p.note:Show()
        y = y + p.note:GetStringHeight() + 6
    else
        p.note:Hide()
    end

    p:SetHeight(y + 4)
    return true
end

---------------------------------------------------------------------------
-- When to show
---------------------------------------------------------------------------
update = function()
    if not trainerShown then
        if panel then panel:Hide() end
        return
    end
    local p = panel or build()
    if p.dismissed then return end
    local ok, shown = pcall(fill, p)
    if not ok then geterrorhandler()(shown) shown = false end
    if shown then p:Show() else p:Hide() end
end

-- Coalesce TRAINER_UPDATE bursts (and wait for the list to fill).
local function later()
    if pending then return end
    pending = true
    C_Timer.After(0.15, function()
        pending = false
        update()
    end)
end

local function opened()
    if trainerShown then return later() end
    trainerShown = true
    result = nil
    idCache = {}
    if panel then panel.dismissed = false end
    later()
end

local function closed()
    if not trainerShown then return end
    trainerShown = false
    -- learning stays set: a pending purchase timer sees the window closed and
    -- finishes (clearing it), so reopening quickly can't start a second run.
    result = nil
    update()
end

local function isTrainerInteraction(kind)
    local E = Enum and Enum.PlayerInteractionType
    return E and E.Trainer and kind == E.Trainer
end

ns:On("TRAINER_SHOW", opened)
ns:On("TRAINER_CLOSED", closed)
ns:On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind) if isTrainerInteraction(kind) then opened() end end)
ns:On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind) if isTrainerInteraction(kind) then closed() end end)
ns:On("TRAINER_UPDATE", function() if trainerShown then later() end end)
ns:On("TRAINER_SERVICE_INFO_NAME_UPDATE", function() if trainerShown then later() end end)
ns:On("PLAYER_REGEN_DISABLED", function() if trainerShown then update() end end)
ns:On("PLAYER_REGEN_ENABLED", function() if trainerShown then update() end end)
ns:On("DT_REFRESH", function() if trainerShown and not learning then later() end end)
