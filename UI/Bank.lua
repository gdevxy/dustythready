-- DustyThready: "For your next steps" panel, docked to the right of the bank
-- window. Craft only uses what's in your bags, so this lists what your steps
-- need that sits in the bank (minus what's already in your bags and what
-- you'll sew yourself) and takes it out in one click: just this step's share,
-- or everything up to the trainer cap.
-- Items move with C_Container pickups (split for partial stacks), one every
-- 0.3 s, into empty slots of your normal bags. Never in combat.
-- No secure frames here; the panel hangs off UIParent, never our main window.
-- Character bank only: no guild bank (it never fires the banker events).
local _, ns = ...
local L = ns.L
local UI, C = ns.UI, ns.C

local W, PAD, ROW_H = 290, 10, 26
local MOVE_DELAY = 0.3
local panel
local bankOpen = false
local moving = false
local bagsFull = false

local PROF_LABEL = { tailoring = "Tailoring", enchanting = "Enchanting" }

local function inCombat()
    return InCombatLockdown and InCombatLockdown() and true or false
end

local function hasCursorItem()
    if not CursorHasItem then return false end
    local ok, has = pcall(CursorHasItem)
    return ok and has and true or false
end

---------------------------------------------------------------------------
-- Containers
---------------------------------------------------------------------------
local CC = C_Container

local function numSlots(bag)
    if not (CC and CC.GetContainerNumSlots) then return 0 end
    local ok, n = pcall(CC.GetContainerNumSlots, bag)
    return (ok and tonumber(ns.clean(n))) or 0
end

-- itemID, stack size, locked (nil when the slot is empty).
local function slotInfo(bag, slot)
    if not (CC and CC.GetContainerItemInfo) then return nil end
    local ok, info = pcall(CC.GetContainerItemInfo, bag, slot)
    if ok and type(info) == "table" then
        local id = ns.clean(info.itemID)
        if id then
            return id, tonumber(ns.clean(info.stackCount)) or 1, ns.clean(info.isLocked) and true or false
        end
    end
    return nil
end

-- The character's bank containers on this client: the modern character bank
-- tabs (Enum.BagIndex.CharacterBankTab_1..), else the old bank (-1) and its
-- bag slots. Containers that don't exist just have 0 slots.
local function bankBags()
    local list, seen = {}, {}
    local function add(b)
        if type(b) == "number" and not seen[b] then
            seen[b] = true
            table.insert(list, b)
        end
    end
    local BI = Enum and Enum.BagIndex
    add(BI and BI.Bank)
    add(_G.BANK_CONTAINER)
    if BI and BI.CharacterBankTab_1 then
        local i = 1
        while BI["CharacterBankTab_" .. i] do
            add(BI["CharacterBankTab_" .. i])
            i = i + 1
        end
    elseif BI and BI.BankBag_1 then
        local i = 1
        while BI["BankBag_" .. i] do
            add(BI["BankBag_" .. i])
            i = i + 1
        end
    else
        -- after the backpack bags and the reagent bag (slot 5 on modern clients)
        local first = (tonumber(_G.NUM_TOTAL_EQUIPPED_BAG_SLOTS) or tonumber(_G.NUM_BAG_SLOTS) or 4) + 1
        for b = first, first + (tonumber(_G.NUM_BANKBAGSLOTS) or 7) - 1 do add(b) end
    end
    add(BI and BI.Reagentbank)
    return list
end

-- itemID -> count in the bank (only while it is open).
local function scanBank()
    local counts = {}
    for _, bag in ipairs(bankBags()) do
        for slot = 1, numSlots(bag) do
            local id, n = slotInfo(bag, slot)
            if id then counts[id] = (counts[id] or 0) + n end
        end
    end
    return counts
end

-- A bank stack of this item: whole stacks that fit in `left` first (no split
-- needed), then any unlocked one. Returns bag, slot, stack, locked.
local function findBankStack(id, left)
    local anyBag, anySlot, anyN
    local lockedBag, lockedSlot, lockedN
    for _, bag in ipairs(bankBags()) do
        for slot = 1, numSlots(bag) do
            local cur, n, locked = slotInfo(bag, slot)
            if cur == id then
                if locked then
                    if not lockedBag then lockedBag, lockedSlot, lockedN = bag, slot, n end
                elseif n <= left then
                    return bag, slot, n, false
                elseif not anyBag then
                    anyBag, anySlot, anyN = bag, slot, n
                end
            end
        end
    end
    if anyBag then return anyBag, anySlot, anyN, false end
    if lockedBag then return lockedBag, lockedSlot, lockedN, true end
    return nil
end

local function lastBag()
    local n = Constants and Constants.InventoryConstants and Constants.InventoryConstants.NumBagSlots
    return tonumber(n) or tonumber(_G.NUM_BAG_SLOTS) or 4
end

-- Normal bags only (no profession bags): free slot count, or the first free
-- slot not in `reserved`.
local function bagFamilyFree(bag)
    if not (CC and CC.GetContainerNumFreeSlots) then return 0, 0 end
    local ok, free, family = pcall(CC.GetContainerNumFreeSlots, bag)
    if not ok then return 0, 0 end
    return tonumber(ns.clean(free)) or 0, tonumber(ns.clean(family)) or 0
end

local function freeBagSlots()
    local total = 0
    for bag = 0, lastBag() do
        local free, family = bagFamilyFree(bag)
        if family == 0 then total = total + free end
    end
    return total
end

local function freeBagSlot(reserved)
    for bag = 0, lastBag() do
        local free, family = bagFamilyFree(bag)
        if family == 0 and free > 0 then
            for slot = 1, numSlots(bag) do
                if not reserved[bag * 1000 + slot] and not slotInfo(bag, slot) then return bag, slot end
            end
        end
    end
    return nil
end

local GetItemCount = (C_Item and C_Item.GetItemCount) or _G.GetItemCount

local function bagCount(id)
    if not GetItemCount then return 0 end
    local ok, n = pcall(GetItemCount, id, false) -- bags only
    return (ok and tonumber(ns.clean(n))) or 0
end

---------------------------------------------------------------------------
-- What to take out: { id, now (this step), cap (up to the cap), bank }
-- Numbers follow Today's chips (ns.ChooseStep + its crafts) and the vendor
-- panel's cap totals (ns.CapNeeds, minus what your own steps make).
---------------------------------------------------------------------------
local function takeList(snap)
    local totals, produced, order, capText = {}, {}, {}, {}
    local stepNeed, stepOrder = {}, {}
    for _, prof in ipairs({ "tailoring", "enchanting" }) do
        local p = snap[prof]
        if p then
            local t, o, cap, pr = ns.CapNeeds(prof, snap)
            local ch = ns.ChooseStep(prof, p.skill)
            if ch and ch.step then
                local crafts = ch.crafts or ns.RemainingCrafts(ch.step, p.skill)
                for _, m in ipairs(ch.step.mats) do
                    if not stepNeed[m[1]] then stepNeed[m[1]] = 0 table.insert(stepOrder, m[1]) end
                    stepNeed[m[1]] = stepNeed[m[1]] + m[2] * crafts
                end
            end
            table.insert(capText, L["%s to %d"]:format(L[PROF_LABEL[prof]], cap))
            for _, id in ipairs(o) do
                if not totals[id] then totals[id] = 0 table.insert(order, id) end
                totals[id] = totals[id] + t[id]
            end
            for id, n in pairs(pr) do produced[id] = (produced[id] or 0) + n end
        end
    end
    -- An alternative recipe Today picked may use mats the guide's steps don't.
    for _, id in ipairs(stepOrder) do
        if not totals[id] then
            totals[id] = stepNeed[id]
            table.insert(order, id)
        end
    end
    -- Bolts you're short of: you'll sew them (Today's "Sew N bolts"), so take
    -- out the cloth they're made of.
    for _, b in ipairs(ns.BOLTS or {}) do
        if b.bolt and b.cloth and b.n then
            local have = ns.Count(b.bolt)
            local stepShort = math.max(0, (stepNeed[b.bolt] or 0) - have)
            local capShort = math.max(0, (totals[b.bolt] or 0) - (produced[b.bolt] or 0) - have)
            local short = math.max(stepShort, capShort)
            if short > 0 then
                if not totals[b.cloth] then totals[b.cloth] = 0 table.insert(order, b.cloth) end
                totals[b.cloth] = totals[b.cloth] + short * b.n
                if stepShort > 0 then
                    stepNeed[b.cloth] = (stepNeed[b.cloth] or 0) + stepShort * b.n
                end
            end
        end
    end

    local bank = scanBank()
    local list = {}
    for _, id in ipairs(order) do
        local inBank = bank[id] or 0
        if inBank > 0 then
            local bags = bagCount(id)
            local capNeed = math.max(0, totals[id] - (produced[id] or 0) - bags)
            if capNeed > 0 then
                local cap = math.min(inBank, capNeed)
                local now = math.min(cap, math.max(0, (stepNeed[id] or 0) - bags))
                table.insert(list, { id = id, now = now, cap = cap, bank = inBank })
            end
        end
    end
    return list, table.concat(capText, ", ")
end

---------------------------------------------------------------------------
-- Moving: one stack (or split) every MOVE_DELAY seconds into an empty slot
-- of your normal bags. Stops when the bank closes, in combat, or when the
-- bags are full. The panel recounts afterwards: click again for leftovers.
---------------------------------------------------------------------------
local update -- forward

local function takeOut(want)
    if moving or not bankOpen or inCombat() then return end
    if not (CC and CC.PickupContainerItem and CC.SplitContainerItem) then return end
    if hasCursorItem() then return end -- the player is holding something: don't drop it anywhere
    local left, ids = {}, {}
    for _, e in ipairs(want) do
        if e.n > 0 then
            left[e.id] = (left[e.id] or 0) + e.n
            table.insert(ids, e.id)
        end
    end
    if #ids == 0 then return end
    moving, bagsFull = true, false
    local reserved, waits = {}, 0

    local function finish()
        moving = false
        if hasCursorItem() and ClearCursor then pcall(ClearCursor) end
        ns:RequestRefresh()
        if update then update() end
    end

    local function tick()
        if not bankOpen or inCombat() then return finish() end
        local id
        for _, i in ipairs(ids) do
            if left[i] > 0 then id = i break end
        end
        if not id then return finish() end
        local bag, slot, stack, locked = findBankStack(id, left[id])
        if not bag then
            left[id] = 0 -- nothing (more) of it in the bank
            return C_Timer.After(0.05, tick)
        end
        if locked or hasCursorItem() then
            waits = waits + 1
            if waits > 20 then return finish() end -- something is stuck: stop, the panel recounts
            return C_Timer.After(0.2, tick)
        end
        waits = 0
        local fb, fs = freeBagSlot(reserved)
        if not fb then
            bagsFull = true
            return finish()
        end
        local n = math.min(stack, left[id])
        if n >= stack then
            pcall(CC.PickupContainerItem, bag, slot)
        else
            pcall(CC.SplitContainerItem, bag, slot, n)
        end
        if hasCursorItem() then
            pcall(CC.PickupContainerItem, fb, fs)
            reserved[fb * 1000 + fs] = true
        end
        if hasCursorItem() and ClearCursor then pcall(ClearCursor) end -- it goes back where it was
        left[id] = left[id] - n
        C_Timer.After(MOVE_DELAY, tick)
    end

    if update then update() end
    tick()
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
local function makeRow(p)
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(W - 2 * PAD, ROW_H)
    r.icon = UI.ItemButton(r, 22)
    r.icon:SetPoint("LEFT", 0, 0)
    r.bank = UI.Text(r, 11, C.text, "RIGHT")
    r.bank:SetPoint("RIGHT", 0, 0)
    r.bank:SetWordWrap(false)
    r.name = UI.Text(r, 12, C.text)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 1)
    r.name:SetPoint("RIGHT", r.bank, "LEFT", -6, 0)
    r.name:SetWordWrap(false)
    r.sub = UI.Text(r, 10, C.muted)
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1)
    r.sub:SetPoint("RIGHT", r.bank, "LEFT", -6, 0)
    r.sub:SetWordWrap(false)
    return r
end

-- The bank window on this client (the first one shown), or nil (a bag addon
-- may replace it).
local function bankWindow()
    for _, name in ipairs({ "BankFrame", "BankPanel", "AccountBankPanel" }) do
        local f = _G[name]
        if f and f.IsShown then
            local ok, shown = pcall(f.IsShown, f)
            if ok and shown then return f end
        end
    end
end

local function dock(p)
    p:ClearAllPoints()
    local f = bankWindow()
    if f then
        p:SetPoint("TOPLEFT", f, "TOPRIGHT", 4, 0)
    else
        p:SetPoint("CENTER", UIParent, "CENTER", 300, 0)
    end
end

local function build()
    local p = UI.Panel(UIParent, C.bg, C.violet, 0.97)
    panel = p
    p:SetWidth(W)
    p:SetHeight(80)
    p:SetFrameStrata("HIGH")
    p:EnableMouse(true)
    p:SetClampedToScreen(true)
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

    p.step = UI.Button(p, L["Take out for this step"], W - 2 * PAD, 26, nil, "primary")
    p.all = UI.Button(p, L["Everything to the cap"], W - 2 * PAD, 22, nil, "ghost")
    p.status = UI.Text(p, 11, C.bad)
    p.status:SetWidth(W - 2 * PAD)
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

-- Fills the panel; returns false when nothing in the bank is needed.
local function fill(p)
    local snap = ns.Snapshot()
    local list, caps = takeList(snap)
    if #list == 0 then return false end

    p.rows:Release()
    p.caps:SetText(L["Counted up to: %s"]:format(caps))
    local y = 27 + p.caps:GetStringHeight() + 8

    local forStep, forCap = {}, {}
    local stepTotal, capTotal = 0, 0
    for _, e in ipairs(list) do
        local r = p.rows:Get()
        r:SetPoint("TOPLEFT", PAD, -y)
        r.icon:SetItem(e.id)
        r.name:SetText(ns.ItemText(e.id))
        if e.now > 0 and e.now < e.cap then
            r.sub:SetText(L["%d for this step, %d to the cap"]:format(e.now, e.cap))
        elseif e.now > 0 then
            r.sub:SetText(L["%d for this step"]:format(e.now))
        else
            r.sub:SetText(L["%d for later steps"]:format(e.cap))
        end
        r.bank:SetText(L["In bank: %d"]:format(e.bank))
        if e.now > 0 then table.insert(forStep, { id = e.id, n = e.now }) end
        table.insert(forCap, { id = e.id, n = e.cap })
        stepTotal, capTotal = stepTotal + e.now, capTotal + e.cap
        y = y + ROW_H + 2
    end

    local free = freeBagSlots()
    if free > 0 and not moving then bagsFull = false end
    local combat = inCombat()
    local can = bankOpen and not moving and not combat and free > 0

    -- Bright: just what the current steps need. Quiet: everything up to the cap.
    y = y + 4
    p.step:Hide()
    p.all:Hide()
    if #forStep > 0 then
        p.step:ClearAllPoints()
        p.step:SetPoint("TOPLEFT", PAD, -y)
        p.step:Show()
        p.step:SetLabel(moving and L["Taking out..."] or L["Take out for this step"])
        p.step.tip = L["Moves just what your current steps need from the bank to your bags."]
        setEnabledLook(p.step, can)
        p.step:SetScript("OnClick", function() takeOut(forStep) end)
        y = y + 26 + 4
    end
    -- Same as "this step"? Then one button is enough.
    if capTotal > stepTotal then
        p.all:ClearAllPoints()
        p.all:SetPoint("TOPLEFT", PAD, -y)
        p.all:Show()
        p.all:SetLabel((moving and #forStep == 0) and L["Taking out..."] or L["Everything to the cap"])
        p.all.tip = L["Moves everything listed above from the bank to your bags."]
        setEnabledLook(p.all, can)
        p.all:SetScript("OnClick", function() takeOut(forCap) end)
        y = y + 22 + 4
    end

    local status
    if combat then status = L["Not during combat."]
    elseif bagsFull or free == 0 then status = L["Bags full: make room first."] end
    if status then
        p.status:ClearAllPoints()
        p.status:SetPoint("TOPLEFT", PAD, -(y + 2))
        p.status:SetText(status)
        p.status:Show()
        y = y + 2 + p.status:GetStringHeight() + 4
    else
        p.status:Hide()
    end

    p.note:ClearAllPoints()
    p.note:SetPoint("TOPLEFT", PAD, -(y + 4))
    p.note:SetText(L["Minus what's already in your bags, and what you'll sew yourself."])
    y = y + 4 + p.note:GetStringHeight() + 8
    p:SetHeight(y)
    return true
end

---------------------------------------------------------------------------
-- When to show
---------------------------------------------------------------------------
update = function()
    if not bankOpen then
        if panel then panel:Hide() end
        return
    end
    local snap = ns.Snapshot()
    if not (snap.tailoring or snap.enchanting) then return end
    local p = panel or build()
    if p.dismissed then return end
    if fill(p) then
        if not p:IsShown() then dock(p) end
        p:Show()
    else
        p:Hide()
    end
end

local function opened()
    if bankOpen then return end -- both events fire on modern clients
    bankOpen = true
    bagsFull = false
    if panel then panel.dismissed = false end
    C_Timer.After(0.2, update) -- the bank's contents arrive a moment later
end

local function closed()
    bankOpen = false
    update()
end

ns:On("BANKFRAME_OPENED", opened)
ns:On("BANKFRAME_CLOSED", closed)
local PIT = Enum and Enum.PlayerInteractionType
ns:On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind)
    if PIT and kind and kind == PIT.Banker then opened() end
end)
ns:On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
    if PIT and kind and kind == PIT.Banker then closed() end
end)
ns:On("PLAYERBANKSLOTS_CHANGED", function() if bankOpen then ns:RequestRefresh() end end)
ns:On("PLAYER_REGEN_DISABLED", function() if bankOpen then update() end end)
ns:On("PLAYER_REGEN_ENABLED", function() if bankOpen then update() end end)
ns:On("DT_REFRESH", function() if bankOpen then update() end end)
