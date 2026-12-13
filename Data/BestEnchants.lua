-- DustyThready: best pre-raid enchant per class, spec and slot (level 60 content).
-- Picks come from timesaver.gg/tools/wow-forever/bis/enchants (checked 2026-11-23),
-- one spell ID per cell; a missing cell means "no enchant". Spell IDs and recipe
-- sources come from wowhead.com/forever. Slot names are Timesaver's columns.
-- Spec names are Timesaver's English names; class keys are UnitClass tokens.
--
-- Main Hand: a "Weapon" spell also fits two-handers on this client (see
-- ns.EnchantSlotInfo in Craft.lua), so it is used unless the pick only exists
-- as a 2H spell (Spellblasting). Hunters get "Weapon - Agility" for that reason.
-- Off Hand: shield enchants for tanks/healers with a shield; casters get
-- "Off-Hand - Wisdom" (a held-in-off-hand item enchant, not in ns.ENCHANT_SLOT).
local _, ns = ...

ns.BEST_ENCHANTS_DATE = "2026-11-23"

ns.BEST_ENCHANTS = {
    WARRIOR = {
        ["Arms"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 20010, -- Enchant Bracer - Superior Strength
            ["Hands"] = 1248640, -- Enchant Gloves - Superior Strength
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 20034, -- Enchant Weapon - Crusader
        },
        ["Fury"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 20010, -- Enchant Bracer - Superior Strength
            ["Hands"] = 1248640, -- Enchant Gloves - Superior Strength
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 20034, -- Enchant Weapon - Crusader
        },
        ["Protection"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 1248599, -- Enchant Bracer - Superior Agility
            ["Hands"] = 25080, -- Enchant Gloves - Superior Agility
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 20034, -- Enchant Weapon - Crusader
            ["Off Hand"] = 20017, -- Enchant Shield - Greater Stamina
        },
    },
    PALADIN = {
        ["Holy"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 23802, -- Enchant Bracer - Healing Power
            ["Hands"] = 25079, -- Enchant Gloves - Healing Power
            ["Feet"] = 20020, -- Enchant Boots - Greater Stamina
            ["Main Hand"] = 22750, -- Enchant Weapon - Healing Power
            ["Off Hand"] = 20016, -- Enchant Shield - Superior Spirit
        },
        ["Protection"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20026, -- Enchant Chest - Major Stamina
            ["Wrist"] = 20011, -- Enchant Bracer - Superior Stamina
            ["Hands"] = 25079, -- Enchant Gloves - Healing Power
            ["Feet"] = 20020, -- Enchant Boots - Greater Stamina
            ["Main Hand"] = 22749, -- Enchant Weapon - Spell Power
            ["Off Hand"] = 20017, -- Enchant Shield - Greater Stamina
        },
        ["Retribution"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 1220624, -- Enchant Bracer - Greater Spellpower
            ["Hands"] = 1248640, -- Enchant Gloves - Superior Strength
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 1219580, -- Enchant 2H Weapon - Spellblasting
        },
    },
    HUNTER = {
        ["Beast Mastery"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 1248599, -- Enchant Bracer - Superior Agility
            ["Hands"] = 25080, -- Enchant Gloves - Superior Agility
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 23800, -- Enchant Weapon - Agility
        },
        ["Marksmanship"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 1248599, -- Enchant Bracer - Superior Agility
            ["Hands"] = 25080, -- Enchant Gloves - Superior Agility
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 23800, -- Enchant Weapon - Agility
        },
        ["Survival"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 1248599, -- Enchant Bracer - Superior Agility
            ["Hands"] = 25080, -- Enchant Gloves - Superior Agility
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 23800, -- Enchant Weapon - Agility
        },
    },
    ROGUE = {
        ["Assassination"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 1248599, -- Enchant Bracer - Superior Agility
            ["Hands"] = 25080, -- Enchant Gloves - Superior Agility
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 20031, -- Enchant Weapon - Superior Striking
        },
        ["Combat"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 1248599, -- Enchant Bracer - Superior Agility
            ["Hands"] = 25080, -- Enchant Gloves - Superior Agility
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 20034, -- Enchant Weapon - Crusader
        },
        ["Subtlety"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 1248599, -- Enchant Bracer - Superior Agility
            ["Hands"] = 25080, -- Enchant Gloves - Superior Agility
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 20031, -- Enchant Weapon - Superior Striking
        },
    },
    PRIEST = {
        ["Discipline"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 23802, -- Enchant Bracer - Healing Power
            ["Hands"] = 25079, -- Enchant Gloves - Healing Power
            ["Feet"] = 20024, -- Enchant Boots - Spirit
            ["Main Hand"] = 22750, -- Enchant Weapon - Healing Power
            ["Off Hand"] = 1219579, -- Enchant Off-Hand - Wisdom
        },
        ["Holy"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 23802, -- Enchant Bracer - Healing Power
            ["Hands"] = 25079, -- Enchant Gloves - Healing Power
            ["Feet"] = 20024, -- Enchant Boots - Spirit
            ["Main Hand"] = 22750, -- Enchant Weapon - Healing Power
            ["Off Hand"] = 1219579, -- Enchant Off-Hand - Wisdom
        },
        ["Shadow"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 1220624, -- Enchant Bracer - Greater Spellpower
            ["Hands"] = 25073, -- Enchant Gloves - Shadow Power
            ["Feet"] = 20024, -- Enchant Boots - Spirit
            ["Main Hand"] = 22749, -- Enchant Weapon - Spell Power
            ["Off Hand"] = 1219579, -- Enchant Off-Hand - Wisdom
        },
    },
    SHAMAN = {
        ["Elemental"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 1220624, -- Enchant Bracer - Greater Spellpower
            ["Hands"] = 1248645, -- Enchant Gloves - Natural Power
            ["Feet"] = 20020, -- Enchant Boots - Greater Stamina
            ["Main Hand"] = 22749, -- Enchant Weapon - Spell Power
            ["Off Hand"] = 20017, -- Enchant Shield - Greater Stamina
        },
        ["Enhancement"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 20010, -- Enchant Bracer - Superior Strength
            ["Hands"] = 1248640, -- Enchant Gloves - Superior Strength
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 20034, -- Enchant Weapon - Crusader
        },
        ["Restoration"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 23802, -- Enchant Bracer - Healing Power
            ["Hands"] = 25079, -- Enchant Gloves - Healing Power
            ["Feet"] = 20020, -- Enchant Boots - Greater Stamina
            ["Main Hand"] = 22750, -- Enchant Weapon - Healing Power
            ["Off Hand"] = 20016, -- Enchant Shield - Superior Spirit
        },
    },
    MAGE = {
        ["Arcane"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 1220624, -- Enchant Bracer - Greater Spellpower
            ["Hands"] = 1213626, -- Enchant Gloves - Arcane Power
            ["Feet"] = 20020, -- Enchant Boots - Greater Stamina
            ["Main Hand"] = 22749, -- Enchant Weapon - Spell Power
            ["Off Hand"] = 1219579, -- Enchant Off-Hand - Wisdom
        },
        ["Fire"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 1220624, -- Enchant Bracer - Greater Spellpower
            ["Hands"] = 25078, -- Enchant Gloves - Fire Power
            ["Feet"] = 20020, -- Enchant Boots - Greater Stamina
            ["Main Hand"] = 22749, -- Enchant Weapon - Spell Power
            ["Off Hand"] = 1219579, -- Enchant Off-Hand - Wisdom
        },
        ["Frost"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 1220624, -- Enchant Bracer - Greater Spellpower
            ["Hands"] = 25074, -- Enchant Gloves - Frost Power
            ["Feet"] = 20020, -- Enchant Boots - Greater Stamina
            ["Main Hand"] = 22749, -- Enchant Weapon - Spell Power
            ["Off Hand"] = 1219579, -- Enchant Off-Hand - Wisdom
        },
    },
    WARLOCK = {
        ["Affliction"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 1220624, -- Enchant Bracer - Greater Spellpower
            ["Hands"] = 25073, -- Enchant Gloves - Shadow Power
            ["Feet"] = 20020, -- Enchant Boots - Greater Stamina
            ["Main Hand"] = 22749, -- Enchant Weapon - Spell Power
            ["Off Hand"] = 1219579, -- Enchant Off-Hand - Wisdom
        },
        ["Demonology"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 1220624, -- Enchant Bracer - Greater Spellpower
            ["Hands"] = 25073, -- Enchant Gloves - Shadow Power
            ["Feet"] = 20020, -- Enchant Boots - Greater Stamina
            ["Main Hand"] = 22749, -- Enchant Weapon - Spell Power
            ["Off Hand"] = 1219579, -- Enchant Off-Hand - Wisdom
        },
        ["Destruction"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 1220624, -- Enchant Bracer - Greater Spellpower
            ["Hands"] = 25073, -- Enchant Gloves - Shadow Power
            ["Feet"] = 20020, -- Enchant Boots - Greater Stamina
            ["Main Hand"] = 22749, -- Enchant Weapon - Spell Power
            ["Off Hand"] = 1219579, -- Enchant Off-Hand - Wisdom
        },
    },
    DRUID = {
        ["Balance"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20028, -- Enchant Chest - Major Intellect
            ["Wrist"] = 1220624, -- Enchant Bracer - Greater Spellpower
            ["Hands"] = 1213626, -- Enchant Gloves - Arcane Power
            ["Feet"] = 20020, -- Enchant Boots - Greater Stamina
            ["Main Hand"] = 22749, -- Enchant Weapon - Spell Power
            ["Off Hand"] = 1219579, -- Enchant Off-Hand - Wisdom
        },
        ["Feral"] = {
            ["Back"] = 1219587, -- Enchant Cloak - Agility
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 1248599, -- Enchant Bracer - Superior Agility
            ["Hands"] = 25080, -- Enchant Gloves - Superior Agility
            ["Feet"] = 20023, -- Enchant Boots - Greater Agility
            ["Main Hand"] = 20034, -- Enchant Weapon - Crusader
        },
        ["Restoration"] = {
            ["Back"] = 20015, -- Enchant Cloak - Superior Defense
            ["Chest"] = 20025, -- Enchant Chest - Greater Stats
            ["Wrist"] = 23802, -- Enchant Bracer - Healing Power
            ["Hands"] = 25079, -- Enchant Gloves - Healing Power
            ["Feet"] = 20024, -- Enchant Boots - Spirit
            ["Main Hand"] = 22750, -- Enchant Weapon - Healing Power
            ["Off Hand"] = 1219579, -- Enchant Off-Hand - Wisdom
        },
    },
}

-- One row per spell ID used above.
-- src = "Vendor" | "Drop" | "Rep" | "Trainer" | "Quest"; npc = key in ns.NPC_COORDS (map link).
-- unsure = true when Forever's exact source could not be confirmed.
-- rep = { faction = ID (or per player faction), standing = 5 Friendly / 6 Honored / 7 Revered, name = fallback }
local MF = "Merchant's Favor quartermaster (Alynsia for Alliance, Beneris for Horde)"
local MF_REP = { faction = { Alliance = 2586, Horde = 2587 }, standing = 6,
    name = { Alliance = "Azeroth Commerce Authority", Horde = "Durotar Supply and Logistics" } }
ns.BEST_FORMULAS = {
    [1219587] = { effect = 7667, name = "Enchant Cloak - Agility", short = "Agility", skill = 300, src = "Rep",
        where = MF, rep = MF_REP },
    [20015] = { effect = 1889, name = "Enchant Cloak - Superior Defense", short = "+70 Armor", skill = 285, src = "Vendor", npc = "Lorelae Wintersong",
        where = "Moonglade (or Gordok Mage-Lords, Dire Maul)" },
    [20025] = { effect = 1891, name = "Enchant Chest - Greater Stats", short = "+4 all stats", skill = 300, src = "Drop", unsure = true,
        where = "Rare drop from level 55+ mobs, check the AH" },
    [20028] = { effect = 1893, name = "Enchant Chest - Major Intellect", short = "Intellect", skill = 290, src = "Drop",
        where = "Scarlet Enchanters, Eastern Plaguelands" },
    [20026] = { effect = 1892, name = "Enchant Chest - Major Stamina", short = "Stamina", skill = 275, src = "Vendor", npc = "Qia",
        where = "Everlook, Winterspring (or Blackrock Sorcerers)" },
    [20010] = { effect = 1885, name = "Enchant Bracer - Superior Strength", short = "+9 Strength", skill = 295, src = "Drop",
        where = "Deadwind Warlocks, Deadwind Pass" },
    [1248599] = { effect = 7656, name = "Enchant Bracer - Superior Agility", short = "Agility", skill = 295, src = "Drop",
        where = "Thuzadin Acolytes, Stratholme" },
    [23802] = { effect = 2566, name = "Enchant Bracer - Healing Power", short = "healing", skill = 300, src = "Rep",
        where = "Argent Dawn quartermasters, Eastern Plaguelands", rep = { faction = 529, standing = 7, name = "Argent Dawn" } },
    [20011] = { effect = 1886, name = "Enchant Bracer - Superior Stamina", short = "+9 Stamina", skill = 300, src = "Drop", unsure = true,
        where = "World drop, check the AH" },
    [1220624] = { effect = 7665, name = "Enchant Bracer - Greater Spellpower", short = "spell power", skill = 300, src = "Rep",
        where = MF, rep = MF_REP },
    [1248640] = { effect = 2563, name = "Enchant Gloves - Superior Strength", short = "Strength", skill = 300, src = "Rep",
        where = MF, rep = MF_REP },
    [25080] = { effect = 2564, name = "Enchant Gloves - Superior Agility", short = "+15 Agility", skill = 300, src = "Drop", unsure = true,
        where = "Rare drop, check the AH" },
    [25079] = { effect = 2617, name = "Enchant Gloves - Healing Power", short = "+30 healing", skill = 300, src = "Drop", unsure = true,
        where = "Rare drop, check the AH" },
    [25073] = { effect = 2614, name = "Enchant Gloves - Shadow Power", short = "+20 shadow damage", skill = 300, src = "Drop", unsure = true,
        where = "Ahn'Qiraj raid drop, check the AH" },
    [1248645] = { effect = 8213, name = "Enchant Gloves - Natural Power", short = "nature damage", skill = 300, src = "Rep",
        where = MF, rep = MF_REP },
    [1213626] = { effect = 7647, name = "Enchant Gloves - Arcane Power", short = "arcane damage", skill = 300, src = "Rep",
        where = MF, rep = MF_REP },
    [25078] = { effect = 2616, name = "Enchant Gloves - Fire Power", short = "+20 fire damage", skill = 300, src = "Drop", unsure = true,
        where = "Ahn'Qiraj raid drop, check the AH" },
    [25074] = { effect = 2615, name = "Enchant Gloves - Frost Power", short = "+20 frost damage", skill = 300, src = "Drop", unsure = true,
        where = "Rare drop, check the AH" },
    [20023] = { effect = 1887, name = "Enchant Boots - Greater Agility", short = "+7 Agility", skill = 295, src = "Drop", unsure = true,
        where = "World drop, check the AH" },
    [20020] = { effect = 929, name = "Enchant Boots - Greater Stamina", short = "+7 Stamina", skill = 260, src = "Drop", unsure = true,
        where = "World drop, check the AH" },
    [20024] = { effect = 851, name = "Enchant Boots - Spirit", short = "+5 Spirit", skill = 275, src = "Drop", unsure = true,
        where = "World drop, check the AH" },
    [20034] = { effect = 1900, name = "Enchant Weapon - Crusader", short = "+100 Strength and heal procs", skill = 300, src = "Drop",
        where = "Scarlet Spellbinders, Western Plaguelands" },
    [22750] = { effect = 2505, name = "Enchant Weapon - Healing Power", short = "+55 healing", skill = 300, src = "Drop",
        where = "Magmadar, Molten Core" },
    [22749] = { effect = 2504, name = "Enchant Weapon - Spell Power", short = "+30 spell damage", skill = 300, src = "Drop",
        where = "Molten Core trash" },
    [1219580] = { effect = 7662, name = "Enchant 2H Weapon - Spellblasting", short = "spell damage", skill = 300, src = "Rep",
        where = MF, rep = MF_REP },
    [23800] = { effect = 2564, name = "Enchant Weapon - Agility", short = "+15 Agility", skill = 290, src = "Rep",
        where = "Meilosh, Timbermaw Hold, Felwood", rep = { faction = 576, standing = 6, name = "Timbermaw Hold" } },
    [20031] = { effect = 1897, name = "Enchant Weapon - Superior Striking", short = "+5 weapon damage", skill = 300, src = "Drop",
        where = "Spirestone Warlords, Lower Blackrock Spire" },
    [20017] = { effect = { 929, 1886 }, name = "Enchant Shield - Greater Stamina", short = "+7 Stamina", skill = 265, src = "Vendor", npc = "Mythrin'dir",
        where = "Darnassus (or Daniel Bartlett, Undercity)" },
    [20016] = { effect = 1890, name = "Enchant Shield - Superior Spirit", short = "+9 Spirit", skill = 280, src = "Drop",
        where = "Scarlet Warders, Eastern Plaguelands" },
    -- Off-hand item enchant (held in the off hand): not an INVTYPE_SHIELD enchant, so it stays out of the trade picks.
    [1219579] = { locs = { INVTYPE_HOLDABLE = true }, name = "Enchant Off-Hand - Wisdom", short = "mana and spirit", skill = 300, src = "Rep",
        where = MF, rep = MF_REP },
}
