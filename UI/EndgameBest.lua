-- DustyThready: the Endgame "Best enchants" card. For one of your characters:
-- the best enchant per slot for its spec, with what's on the gear and whether
-- you (the character you're on) know the formula. Or, for enchanting
-- customers, every class at once in a grid. Built from frames: TabEndgame.lua
-- hosts it as a custom card (see refresh there).
local _, ns = ...
local L = ns.L
local UI, C = ns.UI, ns.C

local WHITE = "Interface\\Buttons\\WHITE8x8"
local CLASS_TEX = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local ALL = "\001all"   -- dropdown value of the All classes view (never a character key)
local DAY = 86400
local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12:0:0|t "   -- raid star before Maxed

-- Layout (pixels)
local ROW_H, ROW_GAP = 20, 2        -- character view rows
local LABEL_W = 70                  -- slot label column
local CELL, COL_MAX = 18, 40        -- grid icon, widest grid column
local HEAD_H, GRID_ROW_H = 22, 22   -- grid header row, grid slot rows
local WANT_ICON, WANT_GAP = 20, 8   -- Most wanted icons, gap above that line
local DD_H, DD_MAX = 22, 300        -- dropdown button height, widest it gets

-- Which view: a ns.db.chars key, ALL, or nil (= the character you're on).
-- Back to the current character at every login.
local selected
ns:On("PLAYER_LOGIN", function() selected = nil end)

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------
local function spellIcon(spell)
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, icon = pcall(C_Spell.GetSpellTexture, spell)
        if ok and icon then return icon end
    end
    return 136244
end

local function classColor(class)
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return cc and cc.colorStr
end

local function className(class)
    local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
    local cs = classColor(class)
    return cs and ("|c" .. cs .. name .. "|r") or name
end

local function myClass()
    local ok, _, class = pcall(UnitClass, "player")
    class = ok and ns.clean(class) or nil
    return type(class) == "string" and class or nil
end

-- "Frieza - Mage (Frost)", the class name in its colour.
local function charLabel(ch)
    local s = tostring(ch.name) .. " - " .. className(ch.class)
    if ch.spec then s = s .. " (" .. L[ch.spec] .. ")" end
    return s
end

-- Dropdown entry notes: (no talents), no gear data yet, seen 3d ago.
local function charNote(ch)
    local notes = {}
    if ch.noTalents then table.insert(notes, L["(no talents)"]) end
    if type(ch.gearSeen) ~= "number" then
        table.insert(notes, L["no gear data yet"])
    elseif not ch.me then
        local age = time() - ch.gearSeen
        if age > DAY then table.insert(notes, L["seen %dd ago"]:format(math.floor(age / DAY))) end
    end
    if #notes == 0 then return "" end
    return "  " .. ns.Color("muted", table.concat(notes, "  "))
end

local GetItemCount = (C_Item and C_Item.GetItemCount) or _G.GetItemCount

-- Mats you're short of in your bags for one cast: { {id, n} }.
local function shortMats(spell)
    local short = {}
    for _, m in ipairs(ns.EnchantMats(spell)) do
        local ok, have = pcall(GetItemCount, m[1])
        have = (ok and ns.clean(have)) or 0
        if have < m[2] then table.insert(short, { m[1], m[2] - have }) end
    end
    return short
end

-- The clickable verdict on your own rows: "Enchant now" / "Upgrade now", or nil.
local function actionLabel(r)
    if not r.me or r.formula ~= "known" or (r.short and #r.short > 0) then return nil end
    if r.gear == "empty" then return L["Enchant now"] end
    if r.gear == "upgrade" then return L["Upgrade now"] end
    return nil
end

-- One word per row: what to do next. Gear first (Done / No item), then the
-- formula of the character you're on; without Enchanting, the gear state alone.
local function statusText(r)
    local g, fm = r.gear, r.formula
    if g == "done" then return STAR .. ns.Color("good", L["Maxed"]) end
    if g == "noitem" then return ns.Color("muted", L["No item"]) end
    if fm == "learn" then return ns.Color("warn", L["Learn it"]) end
    if fm == "early" then return ns.Color("muted", L["At %d"]:format(r.skill or 0)) end
    if fm == "known" then
        if (g == "empty" or g == "upgrade") and r.short and #r.short > 0 then
            return ns.Color("warn", L["Need mats"])
        end
        if g == "empty" then return ns.Color("gold", L["Enchant now"]) end
        if g == "upgrade" then return ns.Color("gold", L["Upgrade now"]) end
        return ns.Color("text", L["Known"])
    end
    if g == "empty" then return ns.Color("bad", L["Empty"]) end
    if g == "upgrade" then return ns.Color("warn", L["Upgrade"]) end
    return ""
end

-- Tooltip lines under the enchant: the gear and the formula behind the verdict.
local GEAR_TIP = { done = { "good", "Best enchant on, nice!" }, upgrade = { "warn", "Other enchant" },
                   empty = { "bad", "Empty" }, noitem = { "muted", "No item" } }
local function addRowLines(r, onButton)
    GameTooltip:AddLine(" ")
    local gt = r.gear and GEAR_TIP[r.gear]
    local gear = gt and ns.Color(gt[1], L[gt[2]]) or ns.Color("muted", L["no gear data yet"])
    GameTooltip:AddLine(ns.Color("muted", L["Gear:"]) .. " " .. gear)
    local fm
    if r.formula == "known" then fm = ns.Color("good", L["Known"])
    elseif r.formula == "learn" then fm = ns.Color("warn", L["Learn now"])
    elseif r.formula == "early" then fm = ns.Color("muted", L["Too early: %d"]:format(r.skill or 0)) end
    if fm then GameTooltip:AddLine(ns.Color("muted", L["Formula:"]) .. " " .. fm) end
    if r.short and #r.short > 0 then
        local parts = {}
        for _, m in ipairs(r.short) do table.insert(parts, m[2] .. " " .. ns.ItemName(m[1])) end
        GameTooltip:AddLine(ns.Color("muted", L["Need:"]) .. " " .. ns.Color("warn", table.concat(parts, ", ")), 1, 1, 1, true)
    end
    if onButton then
        GameTooltip:AddLine(ns.Color("gold", L["Click to enchant."]))
    end
    GameTooltip:Show()
end

-- Hover = enchant tooltip; click = vendor on the map; shift-click = link the recipe.
local function enchantEnter(self)
    if self.spell and ns.ShowEnchantTooltip then
        ns.ShowEnchantTooltip(self, self.spell, self.tipAnchor or "ANCHOR_RIGHT")
        if self.row then addRowLines(self.row) end
    end
end
local function hideTip() GameTooltip:Hide() end
local function enchantClick(self)
    local spell = self.spell
    if not spell then return end
    if IsShiftKeyDown() then
        ns.InsertLink(ns.RecipeLink(spell))
        return
    end
    local f = ns.BEST_FORMULAS and ns.BEST_FORMULAS[spell]
    if f and f.npc and ns.NPC_COORDS and ns.NPC_COORDS[f.npc] then ns.ShowNpcOnMap(f.npc) end
end

---------------------------------------------------------------------------
-- Frames (all plain Frames / Buttons, pooled in the card's container)
---------------------------------------------------------------------------
local function makeRow(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(ROW_H)
    b.tipAnchor = "ANCHOR_CURSOR"
    b.hl = b:CreateTexture(nil, "BACKGROUND")
    b.hl:SetAllPoints()
    b.hl:SetTexture(WHITE)
    b.hl:SetVertexColor(C.violet[1], C.violet[2], C.violet[3], 0.08)
    b.hl:Hide()
    b.slot = UI.Text(b, 11, C.muted)
    b.slot:SetPoint("LEFT", 4, 0)
    b.slot:SetWidth(LABEL_W - 6)
    b.slot:SetWordWrap(false)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT", LABEL_W, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.status = UI.Text(b, 12, C.text, "RIGHT")
    b.status:SetPoint("RIGHT", -4, 0)
    b.status:SetWordWrap(false)
    b.name = UI.Text(b, 12, C.violet)
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.name:SetWordWrap(false)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", function(self) self.hl:Show() enchantEnter(self) end)
    b:SetScript("OnLeave", function(self) self.hl:Hide() hideTip() end)
    b:SetScript("OnClick", enchantClick)
    -- "Enchant now" / "Upgrade now" as a button on your own rows (shown by drawCharacter).
    b.act = UI.Button(b, "", 90, ROW_H - 2, function()
        local r = b.row
        if r and actionLabel(r) then ns.EnchantEquipped(r.spell, r.inv) end
    end, "primary")
    b.act:SetPoint("RIGHT", -2, 0)
    b.act:HookScript("OnEnter", function(self)
        b.hl:Show()
        local r = b.row
        if not r then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(ns.SpellName(r.spell, r.f and r.f.name), 1, 1, 1)
        addRowLines(r, true)
    end)
    b.act:HookScript("OnLeave", function() b.hl:Hide() end)
    b.act:Hide()
    return b
end

local function makeIcon(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.extra = UI.Text(b, 9, { 1, 1, 1 }, "RIGHT", "OUTLINE")
    b.extra:SetPoint("BOTTOMRIGHT", 3, -2)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", enchantEnter)
    b:SetScript("OnLeave", hideTip)
    b:SetScript("OnClick", enchantClick)
    return b
end

local function makeHead(parent)
    local h = CreateFrame("Frame", nil, parent)
    h:SetSize(CELL + 2, CELL + 2)
    h.icon = h:CreateTexture(nil, "ARTWORK")
    h.icon:SetAllPoints()
    h.letter = UI.Text(h, 12, C.text, "CENTER")
    h.letter:SetPoint("CENTER")
    h:EnableMouse(true)
    h:SetScript("OnEnter", function(self)
        if not self.class then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(className(self.class))
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", hideTip)
    return h
end

local function setHead(h, class)
    h.class = class
    local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if tc then
        h.icon:SetTexture(CLASS_TEX)
        h.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        h.icon:Show()
        h.letter:SetText("")
    else
        h.icon:Hide()
        local cs = classColor(class)
        local letter = class:sub(1, 1)
        h.letter:SetText(cs and ("|c" .. cs .. letter .. "|r") or letter)
    end
end

---------------------------------------------------------------------------
-- Dropdown: MenuUtil when the client has it, else a small list of buttons.
---------------------------------------------------------------------------
local function choose(key)
    selected = key
    ns:RequestRefresh()
end

local function entries()
    local list = {}
    for _, ch in ipairs(ns.Endgame.Characters()) do
        table.insert(list, { key = ch.key, text = charLabel(ch) .. charNote(ch) })
    end
    table.insert(list, { key = ALL, text = L["All classes"] })
    return list
end

local function popupList(owner, list)
    local p = owner.popup
    if not p then
        p = CreateFrame("Frame", nil, owner, "BackdropTemplate")
        UI.Backdrop(p, C.panel, C.edge, 0.98)
        p:SetFrameStrata("DIALOG")
        p.buttons = UI.Pool(function()
            local b = UI.Button(p, "", 100, 20, nil, "ghost")
            b.text:ClearAllPoints()
            b.text:SetPoint("LEFT", 8, 0)
            b.text:SetJustifyH("LEFT")
            b.text:SetWordWrap(false)
            b:SetScript("OnClick", function(self) p:Hide() choose(self.key) end)
            return b
        end)
        p:Hide()
        owner.popup = p
    end
    if p:IsShown() then p:Hide() return end
    p.buttons:Release()
    local width = owner:GetWidth()
    local made = {}
    for _, e in ipairs(list) do
        local b = p.buttons:Get()
        b.key = e.key
        local col = (e.key == owner.value) and C.gold or C.text
        b.text:SetTextColor(col[1], col[2], col[3])
        b.text:SetText(e.text)
        width = math.max(width, b.text:GetStringWidth() + 16)
        table.insert(made, b)
    end
    for i, b in ipairs(made) do
        b:SetWidth(width)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 2, -2 - (i - 1) * 20)
    end
    p:ClearAllPoints()
    p:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -2)
    p:SetSize(width + 4, #made * 20 + 4)
    p:Show()
end

local function openMenu(owner)
    local list = entries()
    if MenuUtil and MenuUtil.CreateContextMenu then
        local ok = pcall(MenuUtil.CreateContextMenu, owner, function(_, root)
            for _, e in ipairs(list) do
                root:CreateRadio(e.text, function(v) return v == owner.value end, function(v) choose(v) end, e.key)
            end
        end)
        if ok then return end
    end
    popupList(owner, list)
end

local function makeDropdown(parent)
    local b = UI.Button(parent, "", 160, DD_H, nil, "ghost")
    b.text:ClearAllPoints()
    b.text:SetPoint("LEFT", 8, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b.arrow = b:CreateTexture(nil, "ARTWORK")
    b.arrow:SetSize(16, 16)
    b.arrow:SetPoint("RIGHT", -3, 0)
    b.arrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
    b.arrow:SetTexCoord(0.2, 0.8, 0.2, 0.8)
    b:SetScript("OnClick", function(self) openMenu(self) end)
    return b
end

local function setDropdownText(b, text)
    b.text:SetWidth(0)
    b.text:SetText(text)
    local w = math.min(DD_MAX, math.max(120, b.text:GetStringWidth() + 30))
    b:SetWidth(w)
    b.text:SetWidth(w - 30)
end

---------------------------------------------------------------------------
-- Views. Each returns the height it used.
---------------------------------------------------------------------------
local function setup(c)
    if c.rows then return end
    c.rows = UI.Pool(function() return makeRow(c) end)
    c.cells = UI.Pool(function() return makeIcon(c, CELL) end)
    c.wanted = UI.Pool(function() return makeIcon(c, WANT_ICON) end)
    c.heads = UI.Pool(function() return makeHead(c) end)
    c.labels = UI.Pool(function()
        local fs = UI.Text(c, 11, C.muted)
        fs:SetWidth(LABEL_W - 6)
        fs:SetWordWrap(false)
        return fs
    end)
    c.hl = c:CreateTexture(nil, "BACKGROUND")
    c.hl:SetTexture(WHITE)
    c.hl:SetVertexColor(C.violet[1], C.violet[2], C.violet[3], 0.10)
    c.hl:Hide()
    c.wantLabel = UI.Text(c, 11, C.muted)
    c.wantLabel:SetWordWrap(false)
    c.wantLabel:Hide()
    c.dd = makeDropdown(c)
end

-- One row per slot the character's spec has a pick for. On your own character
-- (me), a known enchant with the mats in your bags gets a button.
local function drawCharacter(c, key, width, me)
    local rows = ns.Endgame.BestRows(key)
    local y = 0
    for _, r in ipairs(rows) do
        local b = c.rows:Get()
        b:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -y)
        b:SetWidth(width)
        r.me = me
        if me and r.formula == "known" and (r.gear == "empty" or r.gear == "upgrade") then
            r.short = shortMats(r.spell)
        end
        b.spell = r.spell
        b.row = r
        b.slot:SetText(L[r.slot])
        b.icon:SetTexture(spellIcon(r.spell))
        local act = actionLabel(r)
        local statusW
        if act then
            b.status:SetText("")
            b.act:SetLabel(act)
            b.act:SetWidth(b.act.text:GetStringWidth() + 16)
            b.act:Show()
            statusW = b.act:GetWidth()
        else
            b.act:Hide()
            b.status:SetText(statusText(r))
            statusW = b.status:GetStringWidth()
        end
        b.name:SetText(ns.SpellName(r.spell, r.f and r.f.name))
        b.name:SetWidth(math.max(40, width - LABEL_W - 16 - 6 - statusW - 12))
        y = y + ROW_H + ROW_GAP
    end
    if #rows == 0 then return 0 end
    return y - ROW_GAP
end

-- Class icons across, slots down; then the formulas you most lack.
local function drawGrid(c, width)
    local E = ns.Endgame
    local classes, slots = E.CLASS_ORDER or {}, E.SLOT_ORDER or {}
    local grid = E.BestGrid()
    local colW = math.max(CELL + 4, math.min(COL_MAX, math.floor((width - LABEL_W) / math.max(1, #classes))))
    local mine = myClass()
    for j, class in ipairs(classes) do
        local x = LABEL_W + (j - 1) * colW
        local h = c.heads:Get()
        setHead(h, class)
        h:SetPoint("TOPLEFT", c, "TOPLEFT", x + math.floor((colW - (CELL + 2)) / 2), -math.floor((HEAD_H - (CELL + 2)) / 2))
        if class == mine then
            c.hl:ClearAllPoints()
            c.hl:SetPoint("TOPLEFT", c, "TOPLEFT", x, 0)
            c.hl:SetSize(colW, HEAD_H + #slots * GRID_ROW_H)
            c.hl:Show()
        end
    end
    for i, s in ipairs(slots) do
        local top = HEAD_H + (i - 1) * GRID_ROW_H
        local fs = c.labels:Get()
        fs:SetPoint("LEFT", c, "TOPLEFT", 4, -(top + GRID_ROW_H / 2))
        fs:SetText(L[s.slot])
        local row = grid[s.slot] or {}
        for j, class in ipairs(classes) do
            local cell = row[class]
            if cell and cell.spell then
                local b = c.cells:Get()
                b.spell = cell.spell
                b.icon:SetTexture(spellIcon(cell.spell))
                local early = cell.formula == "early"
                b.icon:SetDesaturated(early)
                b.icon:SetAlpha(early and 0.4 or (cell.formula == "learn" and 0.7 or 1))
                b.extra:SetText((cell.extra or 0) > 0 and ("+" .. cell.extra) or "")
                b:SetPoint("TOPLEFT", c, "TOPLEFT", LABEL_W + (j - 1) * colW + math.floor((colW - CELL) / 2),
                    -(top + math.floor((GRID_ROW_H - CELL) / 2)))
            end
        end
    end
    local h = HEAD_H + #slots * GRID_ROW_H
    local wanted = E.MostWanted and E.MostWanted(4) or {}
    if #wanted > 0 then
        local top = h + WANT_GAP
        c.wantLabel:SetPoint("LEFT", c, "TOPLEFT", 4, -(top + WANT_ICON / 2))
        c.wantLabel:SetText(L["Most wanted you don't know:"])
        c.wantLabel:Show()
        local x = 4 + c.wantLabel:GetStringWidth() + 8
        for _, spell in ipairs(wanted) do
            local b = c.wanted:Get()
            b.spell = spell
            b.icon:SetTexture(spellIcon(spell))
            b.icon:SetDesaturated(false)
            b.icon:SetAlpha(1)
            b.extra:SetText("")
            b:SetPoint("TOPLEFT", c, "TOPLEFT", x, -top)
            x = x + WANT_ICON + 4
        end
        h = top + WANT_ICON
    end
    return h
end

-- Resolves the selection: ALL, or the key and entry of a listed character
-- (the current one when the selected record is gone).
local function resolve(chars)
    if selected == ALL then return ALL, nil end
    local mine
    for _, ch in ipairs(chars) do
        if selected and ch.key == selected then return ch.key, ch end
        if ch.me then mine = mine or ch end
    end
    mine = mine or chars[1]
    return mine.key, mine
end

local function draw(c, width, chars)
    setup(c)
    c.rows:Release()
    c.cells:Release()
    c.wanted:Release()
    c.heads:Release()
    c.labels:Release()
    c.hl:Hide()
    c.wantLabel:Hide()
    c.wantLabel:ClearAllPoints()
    if c.dd.popup then c.dd.popup:Hide() end

    local key, ch = resolve(chars)
    c.dd.value = key
    setDropdownText(c.dd, key == ALL and L["All classes"] or charLabel(ch))
    c.dd:ClearAllPoints()
    c.dd:SetPoint("TOPRIGHT", c:GetParent(), "TOPRIGHT", -12, -11)
    if key == ALL then return drawGrid(c, width) end
    return drawCharacter(c, key, width, ch and ch.me)
end

-- The card descriptor for UI/TabEndgame.lua, or nil when no character has a class yet.
function ns.EndgameBestCard(snap)
    local E = ns.Endgame
    if not (E and E.Characters and E.BestRows and E.BestGrid) then return nil end
    local chars = E.Characters()
    if #chars == 0 then return nil end
    return { key = "bestEnchants", icon = 136244, title = L["Best enchants"], headerRight = DD_MAX + 8,
             custom = function(c, width) return draw(c, width, chars) end }
end
