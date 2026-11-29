-- DustyThready: "Endgame" - what now, once Tailoring or Enchanting reaches
-- 250+: Mooncloth cooldowns for all your tailors, the crafts that pay at the
-- top, and the famous patterns / formulas with where they come from.
-- Only shown in the tab bar when one of the two professions is 250 or more.
local _, ns = ...
local L = ns.L
local UI, C = ns.UI, ns.C

local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t"

local function makeCard(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Backdrop(f, C.panel, C.edge, 0.9)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(24, 24)
    f.icon:SetPoint("TOPLEFT", 12, -10)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.title = UI.Text(f, 14, C.gold)
    f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -1)
    f.lead = UI.Text(f, 11, C.muted)
    f.lead:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -3)
    f.body = UI.Text(f, 12, C.text)
    f.body:SetSpacing(4)
    ns.EnableNpcLinks(f)
    f:HookScript("OnHyperlinkEnter", function(self, link) ns.EndgameLinkEnter(self, link) end)
    f:HookScript("OnHyperlinkClick", function(self, link) ns.EndgameLinkClick(self, link) end)
    return f
end

---------------------------------------------------------------------------
-- Links in the cards: "dtench:<spell>" (Best enchants) and "dtitem:<item>"
-- (Patterns worth chasing). Hover shows a tooltip, shift-click links in chat.
---------------------------------------------------------------------------
local CLASS_TEX = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"

local function classIcon(class, size)
    local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if c then
        return ("|T%s:%d:%d:0:0:256:256:%d:%d:%d:%d|t"):format(CLASS_TEX, size, size,
            math.floor(c[1] * 256 + 0.5), math.floor(c[2] * 256 + 0.5), math.floor(c[3] * 256 + 0.5), math.floor(c[4] * 256 + 0.5))
    end
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local letter = class:sub(1, 1)
    return (cc and cc.colorStr) and ("|c" .. cc.colorStr .. letter .. "|r") or letter
end

local function className(class)
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
    return (cc and cc.colorStr) and ("|c" .. cc.colorStr .. name .. "|r") or name
end

-- Item name (quality colour) that shows the item's tooltip on hover.
local function itemLink(id)
    return ("|Hdtitem:%d|h%s|h"):format(id, ns.ItemText(id))
end

local function muted(tip, text)
    tip:AddLine(text, C.muted[1], C.muted[2], C.muted[3], true)
end

function ns.EndgameLinkEnter(self, link)
    local spell = tonumber(link:match("^dtench:(%d+)$") or "")
    local item = tonumber(link:match("^dtitem:(%d+)$") or "")
    if not (spell or item) then return end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    if item then
        pcall(GameTooltip.SetItemByID, GameTooltip, item)
        muted(GameTooltip, L["Shift-click: link the item."])
        GameTooltip:Show()
        return
    end
    local f = ns.BEST_FORMULAS and ns.BEST_FORMULAS[spell] or {}
    if not pcall(GameTooltip.SetSpellByID, GameTooltip, spell) then
        GameTooltip:AddLine(ns.SpellName(spell, f.name), 1, 1, 1)
    end
    local who = ns.BestClassesFor(spell)
    if #who > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Best for:"], C.gold[1], C.gold[2], C.gold[3])
    end
    for _, w in ipairs(who) do
        local specs = {}
        for i, s in ipairs(w.specs) do specs[i] = L[s] end
        GameTooltip:AddLine(classIcon(w.class, 14) .. " " .. className(w.class) .. ns.Color("muted", ": " .. table.concat(specs, ", ")))
    end
    if f.src then
        GameTooltip:AddLine(" ")
        local where = f.where and L[f.where] or ""
        if f.npc then where = where ~= "" and (f.npc .. ", " .. where) or f.npc end
        GameTooltip:AddLine(ns.Color("gold", L[f.src] .. ":") .. " " .. where, 1, 1, 1, true)
        if f.rep and not f.unsure then muted(GameTooltip, L[f.rep]) end
        if f.skill then muted(GameTooltip, L["skill %d"]:format(f.skill)) end
    end
    if f.npc and ns.NPC_COORDS and ns.NPC_COORDS[f.npc] then muted(GameTooltip, L["Click to show on your map."]) end
    muted(GameTooltip, L["Shift-click: link the recipe."])
    GameTooltip:Show()
end

function ns.EndgameLinkClick(self, link)
    local spell = tonumber(link:match("^dtench:(%d+)$") or "")
    local item = tonumber(link:match("^dtitem:(%d+)$") or "")
    if not (spell or item) then return end
    self.dtLinkClicked = GetTime()
    if IsShiftKeyDown() then
        if item then
            local info = ns.ItemInfo(item)
            ns.InsertLink(info and info.link)
        else
            ns.InsertLink(ns.RecipeLink(spell))
        end
        return
    end
    local f = spell and ns.BEST_FORMULAS and ns.BEST_FORMULAS[spell]
    if f and f.npc and ns.NPC_COORDS and ns.NPC_COORDS[f.npc] then ns.ShowNpcOnMap(f.npc) end
end

local function spellIcon(spellID)
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, icon = pcall(C_Spell.GetSpellTexture, spellID)
        if ok and icon then return icon end
    end
    return 136244
end

local function whereText(p)
    local where = p.where and L[p.where] or ""
    if p.npc then
        local link = ns.NpcLink(p.npc, p.npc, "text")
        where = where ~= "" and (link .. ", " .. where) or link
    end
    return ns.Color("gold", L[p.src] .. ":") .. " " .. ns.Color("muted", where)
end

local function profitText(craft, snap)
    local p = snap[craft.prof]
    if not p then return ns.Color("muted", L["needs %s"]:format(L[craft.prof == "tailoring" and "Tailoring" or "Enchanting"])) end
    local r = ns.CraftProfit(craft)
    local status
    if r.profit then
        status = r.profit > 0 and ns.Color("good", L["%s each"]:format("+" .. ns.Money(r.profit, true)))
            or ns.Color("bad", L["%s each"]:format(ns.Money(r.profit, true)))
    elseif r.sale then
        status = ns.Color("text", L["sells ~%s"]:format(ns.Money(r.sale, true)))
    else
        status = ns.Color("muted", L["no AH data yet"])
    end
    if p.skill < craft.skill then status = status .. ns.Color("muted", "  (" .. L["at skill %d"]:format(craft.skill) .. ")") end
    return status
end

---------------------------------------------------------------------------
-- Cards
---------------------------------------------------------------------------
local function moonclothCard(snap)
    local M = ns.MOONCLOTH
    local E = ns.Endgame
    E.UpdateMooncloth()
    local tailors = E.Tailors()
    local t = snap.tailoring
    if not t and #tailors == 0 then return nil end

    local lines = {}
    local known = t and E.KnowsMooncloth()
    if t then
        if known then
            local mine
            for _, e in ipairs(tailors) do if e.me then mine = e end end
            local felcloth = ns.Count(M.felcloth)
            table.insert(lines, ("%s: %s   %s"):format(ns.Color("text", L["You"]), E.FormatLeft(mine and mine.left or 0),
                ns.Color(felcloth >= 2 and "muted" or "warn", L["you have %d Felcloth"]:format(felcloth))))
        else
            table.insert(lines, L["Learn it: %s from %s, %s%s."]:format(itemLink(M.pattern), ns.NpcLink(M.vendor, M.vendor, "text"),
                L[M.where], t.skill < M.skill and (" " .. L["(needs Tailoring %d)"]:format(M.skill)) or ""))
        end
    end
    local realm = (GetRealmName and GetRealmName()) or ""
    for _, e in ipairs(tailors) do
        if not e.me then
            local who = E.ClassName(e) .. ((e.realm ~= "" and e.realm ~= realm) and ns.Color("muted", " - " .. e.realm) or "")
            table.insert(lines, ("%s: %s"):format(who, E.FormatLeft(e.left)))
        end
    end
    local craft = ns.ENDGAME_CRAFTS[1]
    local r = ns.CraftProfit(craft)
    if r.sale then
        table.insert(lines, ns.Color("muted", L["Mooncloth sells ~%s on the AH%s."]:format(ns.Money(r.sale, true),
            r.cost and L[", 2 Felcloth cost ~%s"]:format(ns.Money(r.cost, true)) or "")))
    end

    return { icon = ns.ItemIcon(M.item), title = ns.ItemName(M.item),
        lead = L["2 Felcloth into 1 Mooncloth, once every 4 days per tailor. Every Mooncloth recipe needs it."],
        body = table.concat(lines, "\n") }
end

local function craftsCard(snap)
    local lines = {}
    for _, craft in ipairs(ns.ENDGAME_CRAFTS) do
        if snap[craft.prof] then
            table.insert(lines, ("%s %s  %s\n     %s"):format(ns.IconString(ns.ItemIcon(craft.out), 14),
                itemLink(craft.out), profitText(craft, snap), ns.Color("muted", L[craft.why])))
        end
    end
    if #lines == 0 then return nil end
    return { icon = 133784, title = L["Crafts that pay at the top"],
        lead = L["Profit = AH price after the 5% cut, minus what the mats would cost you."],
        body = table.concat(lines, "\n") }
end

local function patternsCard(snap)
    if not snap.tailoring then return nil end
    local lines = {}
    for _, p in ipairs(ns.ENDGAME_PATTERNS.tailoring) do
        local known = ns.KnowsSpell(p.spell)
        table.insert(lines, ("%s %s%s  %s\n     %s"):format(ns.IconString(ns.ItemIcon(p.out), 14),
            itemLink(p.out),
            known and ("  " .. CHECK) or "", ns.Color("muted", L["skill %d"]:format(p.skill)), whereText(p)))
    end
    return { icon = ns.ItemIcon(14152), title = L["Patterns worth chasing"],
        lead = L["The robes and bags people still ask for. A check mark means you know it."],
        body = table.concat(lines, "\n") }
end

local function bestEnchantsCard(snap)
    local e = snap.enchanting
    if not e then return nil end
    local rows, later = ns.BestFormulaRows(e.skill)
    if #rows == 0 and not later then return nil end
    local lines = {}
    for _, r in ipairs(rows) do
        local f = r.f
        local name = ("|Hdtench:%d|h%s|h"):format(r.spell, ns.Color("violet", ns.SpellName(r.spell, f.name)))
        local icons = {}
        for _, w in ipairs(ns.BestClassesFor(r.spell)) do table.insert(icons, classIcon(w.class, 14)) end
        table.insert(lines, ("%s %s%s  %s\n     %s"):format(ns.IconString(spellIcon(r.spell), 14), name,
            r.known and ("  " .. CHECK) or "", table.concat(icons, " "), whereText(f)))
    end
    if later then
        local lf = ns.BEST_FORMULAS and ns.BEST_FORMULAS[later.next]
        local nextSkill = lf and lf.skill or 0
        local nextName = ns.SpellName(later.next, lf and lf.name)
        local text = later.count == 1 and L["Later: 1 more formula, at skill %d: %s"]:format(nextSkill, nextName)
            or L["Later: %d more formulas, next at skill %d: %s"]:format(later.count, nextSkill, nextName)
        table.insert(lines, ns.Color("muted", text))
    end
    return { icon = 136244, title = L["Best enchants"],
        lead = L["Who wants each enchant (Timesaver, %s). Hover a name for details."]:format(ns.BEST_ENCHANTS_DATE or "?"),
        body = table.concat(lines, "\n") }
end

---------------------------------------------------------------------------
local function build(page)
    page.scroll = UI.Scroll(page)
    page.scroll:SetPoint("TOPLEFT")
    page.scroll:SetPoint("BOTTOMRIGHT", -8, 0)
    page.cards = UI.Pool(function() return makeCard(page.scroll.child) end)
end

local function refresh(page, snap)
    page.cards:Release()
    local w = page.scroll:GetWidth()
    if w < 50 then w = 660 end
    local list = {}
    for _, fn in ipairs({ moonclothCard, craftsCard, patternsCard, bestEnchantsCard }) do
        local ok, d = pcall(fn, snap)
        if ok and d then table.insert(list, d)
        elseif not ok then geterrorhandler()(d) end
    end
    local y = 0
    for _, d in ipairs(list) do
        local f = page.cards:Get()
        f:SetPoint("TOPLEFT", 0, -y)
        f:SetWidth(w)
        f.icon:SetTexture(d.icon)
        f.title:SetWidth(w - 12 - 24 - 8 - 12)
        f.lead:SetWidth(w - 12 - 24 - 8 - 12)
        f.title:SetText(d.title)
        f.lead:SetText(d.lead or "")
        local top = math.max(34, 12 + f.title:GetStringHeight() + 3 + f.lead:GetStringHeight())
        f.body:ClearAllPoints()
        f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -(top + 10))
        f.body:SetWidth(w - 24)
        f.body:SetText(d.body or "")
        local h = top + 10 + f.body:GetStringHeight() + 14
        f:SetHeight(h)
        y = y + h + 8
    end
    page.scroll:SetContentHeight(y)
end

local function visible(snap)
    local t, e = snap.tailoring, snap.enchanting
    return (t and t.skill >= 250) or (e and e.skill >= 250) or false
end

ns.RegisterTab("endgame", { label = "Endgame", icon = "Interface\\Icons\\INV_Fabric_Moonrag_01",
    build = build, refresh = refresh, visible = visible })
