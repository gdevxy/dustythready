-- DustyThready: "For your next steps" panel, docked to the right of the vendor
-- window. Lists what this vendor sells that your steps up to the trainer cap
-- still need (thread, vials, dye...), minus what you have (bags + bank) and
-- what you'll sew yourself, and buys it all in one click. Patterns and
-- formulas on your path get their own Buy button and are never part of
-- the cap button (some are limited stock).
-- No secure frames here; it hangs off MerchantFrame, never our main window.
local _, ns = ...
local L = ns.L
local UI, C = ns.UI, ns.C

local W, PAD, ROW_H = 290, 10, 26
local panel
local merchantShown = false
local buying = false

---------------------------------------------------------------------------
-- What this vendor sells: itemID -> { index, price (per purchase), stack
-- (items per purchase), avail (-1 = unlimited) }. Gold-only items.
---------------------------------------------------------------------------
local function itemInfo(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
        if ok and type(info) == "table" then
            return ns.clean(info.price), ns.clean(info.stackCount), ns.clean(info.numAvailable), ns.clean(info.hasExtendedCost)
        end
    end
    if GetMerchantItemInfo then
        local ok, _, _, price, stack, avail, _, _, ext = pcall(GetMerchantItemInfo, i)
        if ok then return ns.clean(price), ns.clean(stack), ns.clean(avail), ns.clean(ext) end
    end
end

local function merchantItems()
    local out = {}
    if not (GetMerchantNumItems and GetMerchantItemID) then return out end
    local okN, n = pcall(GetMerchantNumItems)
    n = okN and ns.clean(n) or 0
    for i = 1, n do
        local ok, id = pcall(GetMerchantItemID, i)
        id = ok and ns.clean(id) or nil
        if id and not out[id] then
            local price, stack, avail, ext = itemInfo(i)
            if type(price) == "number" and price > 0 and not ext then
                out[id] = { index = i, price = price, stack = math.max(1, tonumber(stack) or 1),
                            avail = tonumber(avail) or -1 }
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- What to buy here: supplies { id, n, cost, label } and recipes { id, cost,
-- limited, label }, plus the caps they are counted up to.
---------------------------------------------------------------------------
local PROF_LABEL = { tailoring = "Tailoring", enchanting = "Enchanting" }

local function shoppingList(snap, sold)
    local totals, produced, order, capText = {}, {}, {}, {}
    local recipes, seenRecipe = {}, {}
    local stepNeed = {}
    for _, prof in ipairs({ "tailoring", "enchanting" }) do
        local p = snap[prof]
        if p then
            local t, o, cap, pr = ns.CapNeeds(prof, snap)
            -- What the step Today shows needs (the cheap "Buy for this step").
            local ch = ns.ChooseStep(prof, p.skill)
            if ch and ch.step then
                local crafts = ch.crafts or ns.RemainingCrafts(ch.step, p.skill)
                for _, m in ipairs(ch.step.mats) do stepNeed[m[1]] = (stepNeed[m[1]] or 0) + m[2] * crafts end
            end
            table.insert(capText, L["%s to %d"]:format(L[PROF_LABEL[prof]], cap))
            for _, id in ipairs(o) do
                if not totals[id] then totals[id] = 0 table.insert(order, id) end
                totals[id] = totals[id] + t[id]
            end
            for id, n in pairs(pr) do produced[id] = (produced[id] or 0) + n end
            for _, s in ipairs(ns.Steps(prof)) do
                if p.skill < s.to and s.from < cap then
                    local item = ns.MissingRecipe(s)
                    local m = item and sold[item]
                    if m and not seenRecipe[item] and ns.Count(item) == 0 then
                        seenRecipe[item] = true
                        table.insert(recipes, { id = item, index = m.index, cost = m.price, limited = m.avail >= 0,
                            label = ("%s %d-%d"):format(L[PROF_LABEL[prof]], s.from, s.to) })
                    end
                end
            end
        end
    end
    local supplies, forStep = {}, {}
    for _, id in ipairs(order) do
        local m = sold[id]
        if m and m.avail < 0 then -- unlimited stock only
            local missing = ns.CapMissing(totals, produced, id)
            if missing > 0 then
                local buys = math.ceil(missing / m.stack)
                local e = { id = id, index = m.index, stack = m.stack, n = buys * m.stack, missing = missing,
                    buys = buys, cost = buys * m.price }
                -- This step's share (never more than the cap's).
                local now = math.min(missing, math.max(0, (stepNeed[id] or 0) - ns.Count(id)))
                e.now = now
                if now > 0 then
                    local sb = math.ceil(now / m.stack)
                    table.insert(forStep, { id = id, index = m.index, stack = m.stack, n = sb * m.stack,
                        buys = sb, cost = sb * m.price })
                end
                table.insert(supplies, e)
            end
        end
    end
    return supplies, recipes, table.concat(capText, ", "), forStep
end

---------------------------------------------------------------------------
-- Buying: one purchase every 0.25 s, checking that the slot still sells the
-- same item. Items sold one at a time are bought in stacks (up to the
-- vendor's max stack); bundles ("x5") one bundle per purchase.
---------------------------------------------------------------------------
local function maxStack(index)
    if not GetMerchantItemMaxStack then return 1 end
    local ok, n = pcall(GetMerchantItemMaxStack, index)
    n = ok and tonumber(ns.clean(n)) or nil
    return (n and n > 0) and n or 1
end

local function buyList(list)
    if buying or not merchantShown or not BuyMerchantItem then return end
    local queue = {}
    for _, e in ipairs(list) do
        if e.stack > 1 then
            for _ = 1, e.buys do table.insert(queue, { id = e.id, index = e.index, qty = nil }) end
        else
            local left, chunk = e.n, maxStack(e.index)
            while left > 0 do
                local q = math.min(left, chunk)
                table.insert(queue, { id = e.id, index = e.index, qty = q })
                left = left - q
            end
        end
    end
    if #queue == 0 then return end
    buying = true
    local i = 0
    local function step()
        i = i + 1
        local q = queue[i]
        if not q or not merchantShown then
            buying = false
            ns:RequestRefresh()
            return
        end
        local ok, cur = pcall(GetMerchantItemID, q.index)
        if ok and ns.clean(cur) == q.id then
            if q.qty then pcall(BuyMerchantItem, q.index, q.qty) else pcall(BuyMerchantItem, q.index) end
            C_Timer.After(0.25, step)
        else
            buying = false -- the vendor's list changed: stop, the panel recounts
            ns:RequestRefresh()
        end
    end
    step()
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
local function makeRow(p)
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(W - 2 * PAD, ROW_H)
    r.icon = UI.ItemButton(r, 22)
    r.icon:SetPoint("LEFT", 0, 0)
    r.btn = UI.Button(r, L["Buy"], 44, 20, nil, "ghost")
    r.btn:SetPoint("RIGHT", 0, 0)
    r.cost = UI.Text(r, 11, C.text, "RIGHT")
    r.cost:SetPoint("RIGHT", r.btn, "LEFT", -6, 0)
    r.cost:SetWidth(64)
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
    local parent = _G.MerchantFrame or UIParent
    local p = UI.Panel(parent, C.bg, C.violet, 0.97)
    panel = p
    p:SetWidth(W)
    p:SetHeight(80)
    p:EnableMouse(true)
    p:SetClampedToScreen(true)
    if _G.MerchantFrame then
        p:SetPoint("TOPLEFT", _G.MerchantFrame, "TOPRIGHT", 4, 0)
    else
        p:SetPoint("CENTER", UIParent, "CENTER", 300, 0)
    end
    p:Hide()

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

    p.step = UI.Button(p, L["Buy for this step"], W - 2 * PAD, 26, nil, "primary")
    p.all = UI.Button(p, L["Buy to the cap"], W - 2 * PAD, 22, nil, "ghost")
    p.note = UI.Text(p, 10, C.muted)
    p.note:SetWidth(W - 2 * PAD)
    p.note:SetSpacing(2)

    p.rows = UI.Pool(function() return makeRow(p) end)
    return p
end

local function setEnabledLook(b, on)
    b:SetEnabled(on)
    b:SetAlpha(on and 1 or 0.55)
end

-- Fills the panel; returns false when there is nothing to buy here.
local function fill(p)
    local snap = ns.Snapshot()
    local supplies, recipes, caps, forStep = shoppingList(snap, merchantItems())
    if #supplies == 0 and #recipes == 0 then return false end

    p.rows:Release()
    p.caps:SetText(L["Counted up to: %s"]:format(caps))
    local y = 27 + p.caps:GetStringHeight() + 8
    local money = ns.clean(GetMoney and GetMoney()) or 0

    local total = 0
    for _, e in ipairs(supplies) do
        local r = p.rows:Get()
        r:SetPoint("TOPLEFT", PAD, -y)
        r.icon:SetItem(e.id)
        r.name:SetText(ns.ItemText(e.id))
        if e.now > 0 and e.now < e.missing then
            r.sub:SetText(L["%d for this step, %d to the cap (you have %d)"]:format(e.now, e.missing, ns.Count(e.id)))
        elseif e.now > 0 then
            r.sub:SetText(L["%d for this step (you have %d)"]:format(e.now, ns.Count(e.id)))
        else
            r.sub:SetText(L["%d for later steps (you have %d)"]:format(e.missing, ns.Count(e.id)))
        end
        r.cost:SetText("x" .. e.n .. "  " .. ns.Money(e.cost, true))
        r.btn:Hide()
        r.cost:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.cost:SetWidth(0) -- sizes to its text: "x75  3g 38s" is never cut
        total = total + e.cost
        y = y + ROW_H + 2
    end

    -- Bright: just what the current step needs (cheap). Quiet: everything up to the cap.
    p.step:Hide()
    p.all:Hide()
    if #supplies > 0 then
        y = y + 4
        local stepTotal = 0
        for _, e in ipairs(forStep) do stepTotal = stepTotal + e.cost end
        if #forStep > 0 then
            p.step:ClearAllPoints()
            p.step:SetPoint("TOPLEFT", PAD, -y)
            p.step:Show()
            local ok = stepTotal <= money
            p.step:SetLabel(L["Buy for this step (%s)"]:format(ns.Money(stepTotal, true)))
            p.step.tip = ok and L["Buys only what your current step needs."]
                or L["You have %s: not enough for all of it."]:format(ns.Money(money, true))
            setEnabledLook(p.step, ok and not buying)
            p.step:SetScript("OnClick", function() buyList(forStep) end)
            y = y + 26 + 4
        end
        -- Same as "this step"? Then one button is enough.
        if math.abs(total - stepTotal) > 0 then
            p.all:ClearAllPoints()
            p.all:SetPoint("TOPLEFT", PAD, -y)
            p.all:Show()
            local afford = total <= money
            p.all:SetLabel(L["Buy to the cap (%s)"]:format(ns.Money(total, true)))
            p.all.tip = afford and L["Buys everything listed above from this vendor."]
                or L["You have %s: not enough for all of it."]:format(ns.Money(money, true))
            setEnabledLook(p.all, afford and not buying)
            p.all:SetScript("OnClick", function() buyList(supplies) end)
            y = y + 22 + 4
        end
        y = y + 6
    end

    for _, e in ipairs(recipes) do
        local r = p.rows:Get()
        r:SetPoint("TOPLEFT", PAD, -y)
        r.icon:SetItem(e.id)
        r.name:SetText(ns.ItemText(e.id))
        r.sub:SetText(e.label .. (e.limited and ("  ·  " .. ns.Color("warn", L["limited stock"])) or ""))
        r.cost:SetPoint("RIGHT", r.btn, "LEFT", -6, 0)
        r.cost:SetWidth(0)
        r.cost:SetText(ns.Money(e.cost, true))
        r.btn:Show()
        r.btn.tip = L["Buys this recipe (you learn it from your bags)."]
        setEnabledLook(r.btn, e.cost <= money and not buying)
        local index, id = e.index, e.id
        r.btn:SetScript("OnClick", function()
            if not merchantShown or buying then return end
            local ok, cur = pcall(GetMerchantItemID, index)
            if ok and ns.clean(cur) == id then pcall(BuyMerchantItem, index, 1) end
            C_Timer.After(0.3, function() ns:RequestRefresh() end)
        end)
        y = y + ROW_H + 2
    end

    p.note:ClearAllPoints()
    p.note:SetPoint("TOPLEFT", PAD, -(y + 2))
    p.note:SetText(L["Minus what's in your bags and bank, and what you'll sew yourself."])
    y = y + 2 + p.note:GetStringHeight() + 8
    p:SetHeight(y)
    return true
end

---------------------------------------------------------------------------
-- When to show
---------------------------------------------------------------------------
local function update()
    if not merchantShown then
        if panel then panel:Hide() end
        return
    end
    local snap = ns.Snapshot()
    if not (snap.tailoring or snap.enchanting) then return end
    local p = panel or build()
    if p.dismissed then return end
    if fill(p) then p:Show() else p:Hide() end
end

ns:On("MERCHANT_SHOW", function()
    merchantShown = true
    if panel then panel.dismissed = false end
    C_Timer.After(0.1, update) -- the vendor's list fills a moment later
end)
ns:On("MERCHANT_UPDATE", function() if merchantShown then update() end end)
ns:On("MERCHANT_CLOSED", function()
    merchantShown = false
    update()
end)
ns:On("DT_REFRESH", function() if merchantShown then update() end end)
