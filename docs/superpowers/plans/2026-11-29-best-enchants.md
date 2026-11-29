# Best Enchants per Class Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a *Best enchants* card (Endgame tab) and class-aware picks in the trade panel, from Timesaver's per-spec best-enchant table.

**Architecture:** One new data file `Data/BestEnchants.lua` (spec table + formula rows). Two pure helpers in `Service.lua` read it. `UI/TabEndgame.lua` swaps its enchant card for the new one, and `UI/Trade.lua` reorders, tags and adds one "Their best" line.

**Tech Stack:** Lua 5.1 WoW addon (Interface 16001, WoW Forever). No Lua interpreter and no test runner on this machine: "tests" are a static check plus scripted in-game checks after `/reload` (the addon folder is junctioned into the game, so edits are live).

**Spec:** `docs/superpowers/specs/2026-11-29-best-enchants-design.md`

## Global Constraints

- Lua 5.1: no `goto`, no `//`, no integer division operators.
- UI strings: Latin-1 only (no arrows, no check marks, no curly quotes, no ellipsis character).
- Game data only in `Data/`, logic in `Service.lua`, UI in `UI/`.
- Every new UI string goes through `L[...]` and gets a `Locales/deDE.lua` and `Locales/frFR.lua` entry. Keep `%s`/`%d` order.
- Never put a SecureActionButton inside the main window.
- No new settings, no new tab.
- Skill and source per formula come from Wowhead Forever (`https://www.wowhead.com/forever/spell=<id>`), never from vanilla memory. If a source can't be confirmed, set `unsure = true` and phrase `where` as "..., check the AH".

**Static check (used by every task):** run in Git Bash from the repo root:
```bash
grep -nP '[^\x00-\xFF]' Data/BestEnchants.lua Service.lua UI/TabEndgame.lua UI/Trade.lua Locales/*.lua README.md CHANGELOG.md || echo LATIN1-OK
```
Expected: `LATIN1-OK`. Also re-read each changed function for balanced `end`s and commas in tables.

## Review Focus

1. **Trade partner with no class** (`UnitClass("NPC")` returns nil, or trading with someone out of range): the panel behaves exactly as today, with no tag and no "Their best" line. Covered by Task 4, step 4.
2. **A formula in the table whose spell ID the client doesn't know** (`ns.SpellName` returns nil before the cache warms up): the row falls back to the English `name` in the data, with no blank row or error. Covered by Task 3, step 3.
3. **Character with Enchanting skill 300 that knows every formula:** the card has no "Later" line, and the trade panel shows no "Their best" line. Covered by Task 3, step 4.
4. **Enchanting not learned / below 250:** the Endgame tab is hidden as today, the card code is never reached, and the trade panel still doesn't show without Enchanting. Covered by Task 3, step 5.
5. **A 2H item from a dual-wield class** (Rogue trades a staff): picks whose slot doesn't fit `INVTYPE_2HWEAPON` are not tagged. Only enchants whose slot matches the item are considered. Covered by Task 4, step 5.

---

### Task 1: Data file `Data/BestEnchants.lua`

**Files:**
- Create: `Data/BestEnchants.lua`
- Modify: `DustyThready.toc` (add `Data\BestEnchants.lua` right after `Data\Endgame.lua`)
- Modify: `Data/EnchantSlots.lua` (add any spell ID used below that's missing from `BY_SLOT`)
- Modify: `Data/Endgame.lua` (delete `ns.ENDGAME_PATTERNS.enchanting`, keep `tailoring`)

**Interfaces:**
- Produces:
  - `ns.BEST_ENCHANTS_DATE = "2026-11-23"`
  - `ns.BEST_ENCHANTS[classFile][specName][slot] = spellID`. `classFile` is the English token from `UnitClass` (`"WARRIOR"`, `"PALADIN"`, `"HUNTER"`, `"ROGUE"`, `"PRIEST"`, `"SHAMAN"`, `"MAGE"`, `"WARLOCK"`, `"DRUID"`). `specName` is Timesaver's English spec name (`"Arms"`, `"Holy"`, ...). `slot` is one of `"Back"`, `"Chest"`, `"Wrist"`, `"Hands"`, `"Feet"`, `"Main Hand"`, `"Off Hand"`. "—" cells are simply absent.
  - `ns.BEST_FORMULAS[spellID] = { name = "Enchant Cloak - Superior Defense", short = "+70 Armor", skill = 285, src = "Vendor"|"Drop"|"Rep"|"Trainer"|"Quest", where = "...", npc = "<ns.NPC_COORDS key>" or nil, rep = "Timbermaw Hold, Honored" or nil, unsure = true or nil }`. One entry per distinct spell ID in `ns.BEST_ENCHANTS`.

- [ ] **Step 1: Copy the table.** Open `https://timesaver.gg/tools/wow-forever/bis/enchants` in the built-in browser (`get_page_text`). Transcribe all 27 specs × 7 slots into `ns.BEST_ENCHANTS`, using enchant names as temporary placeholders.
- [ ] **Step 2: Resolve spell IDs.** For each distinct enchant name (about 35), search Wowhead Forever (`https://www.wowhead.com/forever/search?q=Enchant+Cloak+-+Superior+Defense`). Take the Enchanting spell ID, required skill, and the formula's source (vendor + reputation, drop, quest or trainer), and where possible an NPC from `ns.NPC_COORDS` (`Data/Coords.lua`). Resolve "Main Hand" picks to the right Weapon vs 2H Weapon spell by checking which one the page means: a 2H-only name like *Superior Impact* or *Major Intellect* is 2H. Resolve the casters' "Off Hand: Wisdom": if it isn't an enchant for `INVTYPE_SHIELD`/`INVTYPE_HOLDABLE` that can be cast on an item, keep it in `ns.BEST_FORMULAS` but leave it out of the trade logic, using Task 2's slot check. Replace the placeholders with IDs, each followed by `-- Enchant <Slot> - <Name>` on the same line.
- [ ] **Step 3: Fill `ns.BEST_FORMULAS`** with the fields above. The 5 entries removed from `ns.ENDGAME_PATTERNS.enchanting` keep their `where`/`npc` text if Wowhead agrees, and keep their existing `UNSURE` comments as `unsure = true` if it doesn't.
- [ ] **Step 4: Add missing spell IDs to `Data/EnchantSlots.lua`** under the right slot key.
- [ ] **Step 5: Static check + consistency check.** Run the static check. Then confirm every spell ID in `ns.BEST_ENCHANTS` has a `ns.BEST_FORMULAS` row:
```bash
diff <(grep -oP '= \K\d{4,6}(?=, -- Enchant)' Data/BestEnchants.lua | sort -u) <(grep -oP '^\s*\[\K\d{4,6}(?=\] = \{)' Data/BestEnchants.lua | sort -u) && echo IDS-OK
```
Expected: `IDS-OK`.
- [ ] **Step 6: In game:** `/reload` gives no Lua error, and the Endgame tab still opens (it has no enchant card until Task 3, and must not error).
- [ ] **Step 7: Commit** `Data/BestEnchants.lua DustyThready.toc Data/EnchantSlots.lua Data/Endgame.lua` with message `Best enchants data from Timesaver (2026-11-23) with Forever sources`.

### Task 2: Helpers in `Service.lua`

**Files:**
- Modify: `Service.lua` (new section after `ns.EnchantsFor`, around line 135)

**Interfaces:**
- Consumes: `ns.BEST_ENCHANTS`, `ns.BEST_FORMULAS` (Task 1). Existing `ns.KnowsSpell(id)`, `ns.EnchantSlotKey(spell, name)`, `ns.EnchantSlotInfo(key)` (returns `{ locs = {INVTYPE_*=true}, ... }`), `ns.SpellName(id, fallback)`.
- Produces:
  - `ns.BestFormulaRows(skill) -> rows, later`. `rows` lists `{ spell, f = BEST_FORMULAS row, specs = N, known = bool }` for every formula with `known` or `f.skill <= skill`, sorted by `specs` descending, then `f.skill` ascending, then `spell`. `later` is `nil` when none are left, else `{ count = N, next = spellID }` for the formulas with `f.skill > skill` and not known, where `next` has the lowest `f.skill` (ties broken by `specs` descending).
  - `ns.BestForClass(classFile, equipLoc) -> picks`. `picks` lists `{ spell, specs = { "Holy", "Protection" }, known = bool, skill = f.skill }`, one per distinct spell that is some spec's pick for a slot whose `EnchantSlotInfo(EnchantSlotKey(spell, f.name)).locs[equipLoc]` is true. Sorted by `#specs` descending, then spell. Returns `{}` for an unknown class or a nil `equipLoc`.
  - `ns.TradePartnerClass() -> classFile or nil`, implemented as `pcall(UnitClass, "NPC")`, using the second return.

- [ ] **Step 1: Write the in-game check first** (it fails until step 3). Paste into chat on an Enchanting character:
```
/run local r,l=DustyThready_Test.rows(300) print(#r, l and l.count or "nil")
/run local p=DustyThready_Test.cls("MAGE","INVTYPE_HAND") for _,x in ipairs(p) do print(x.spell, table.concat(x.specs,","), x.known) end
```
Expose them temporarily at the end of `Service.lua`: `DustyThready_Test = { rows = ns.BestFormulaRows, cls = ns.BestForClass }`. Before step 3 this errors with "attempt to call a nil value".
- [ ] **Step 2: `/reload`, run them, and confirm they fail.**
- [ ] **Step 3: Implement the three functions.** Count `specs` by walking `ns.BEST_ENCHANTS` once and caching the result in a local table on first call (the data is static).
- [ ] **Step 4: `/reload`, run again.** Expected:
  - First line: the number of distinct formulas, then `nil` (at skill 300 nothing is later).
  - Second command: one line per Mage glove pick: Arcane Power `Arcane`, Fire Power `Fire`, Frost Power `Frost`.
  - Also run `cls("ROGUE","INVTYPE_2HWEAPON")`: it prints only picks whose slot accepts 2H (Review Focus 5).
- [ ] **Step 5: Remove the `DustyThready_Test` global**, run the static check, and commit `Service.lua` with message `Best enchants helpers: rows by skill, picks by class`.

### Task 3: Endgame card

**Files:**
- Modify: `UI/TabEndgame.lua:133-147` (replace `enchantsCard`)
- Modify: `Locales/deDE.lua`, `Locales/frFR.lua`

**Interfaces:**
- Consumes: `ns.BestFormulaRows(skill)` (Task 2), `snap.enchanting.skill`, the existing `whereText(p)`, `spellIcon`, `CHECK`, `ns.SpellName`.

New strings (exact English):
- title `"Best enchants"`
- lead `"What players want on each slot (Timesaver, %s). A check mark means you know it."` (`%s` = `ns.BEST_ENCHANTS_DATE`)
- `"Best for %d specs"`, `"Best for 1 spec"`
- `"Later: %d more formulas, next at skill %d: %s"`, `"Later: 1 more formula, at skill %d: %s"`
- `"Rep"` (source label, next to the existing `"Vendor"`/`"Drop"`/`"Trainer"`/`"Quest"`)

- [ ] **Step 1: Write the in-game check list** (fails until step 2): on a character with Enchanting 250+, the Endgame tab shows a card titled *Best enchants* in place of *Enchants people pay for*.
- [ ] **Step 2: Implement `bestEnchantsCard(snap)`** and put it in the `refresh` list where `enchantsCard` was. Each row uses the old card's two-line format: icon, violet name (`ns.SpellName(spell, f.name)`), check mark if known, muted `f.short · Best for N specs`, then `whereText(f)` (with `f.rep` appended after the where text when set). If `rows` is empty and `later` is set, show only the Later line. The Later line is muted, one line, with the spell's name.
- [ ] **Step 3: In game, Review Focus 2:** `/reload` and open the Endgame tab right away. No row may show a blank name.
- [ ] **Step 4: In game, Review Focus 3:** at skill 300, there's no Later line. Below 300, the Later line's number equals the formulas above your skill.
- [ ] **Step 5: In game, Review Focus 4:** on an alt without Enchanting, or below 250, the tab and the card are absent and there's no error.
- [ ] **Step 6: Add the deDE/frFR strings**, run the static check, and commit `UI/TabEndgame.lua Locales/deDE.lua Locales/frFR.lua` with message `Endgame: Best enchants card, later formulas folded into one line`.

### Task 4: Trade panel picks by class

**Files:**
- Modify: `UI/Trade.lua` (`refresh`, around lines 200-280, and `fillRow` for the tag)
- Modify: `Locales/deDE.lua`, `Locales/frFR.lua`

**Interfaces:**
- Consumes: `ns.BestForClass(classFile, equipLoc)`, `ns.TradePartnerClass()` (Task 2), the existing `list = ns.EnchantsFor(item.equipLoc)` (entries have `.spell`).

New strings (exact English):
- tag `"Best for %s"` (`%s` = the localized class name from `UnitClass("NPC")`'s first return when every spec of that class agrees, else the comma-joined spec names)
- `"Their best: %s: you don't know it yet."`, `"Their best: %s: you don't know them yet."`
- `"%s (at skill %d)"`

- [ ] **Step 1: Write the in-game check list** (fails until step 2): trade with a Mage alt or friend who puts gloves in the "Will not be traded" slot. If you know Fire Power, its row is first and tagged *Best for Fire*.
- [ ] **Step 2: Implement.** After `list` is built, when `ns.TradePartnerClass()` is non-nil, call `ns.BestForClass` and stable-sort `list` so known picks come first, keeping today's order otherwise. Give those rows `e.bestTag`, which `fillRow` shows in the muted info line. Picks that aren't known become one muted line under `status`: each name formatted `"<name> (<Spec>, <Spec>)"`, wrapped with `"%s (at skill %d)"` when `skill > ns.ProfessionSkill("ENCHANTING")`, joined with `", "`. Skip the line when the item already has a pending enchant.
- [ ] **Step 3: In game:** the step 1 case passes. A Paladin's gloves show Healing Power tagged *Best for Holy, Protection* and the "Their best" line names *Superior Strength (Retribution)* if it's unknown.
- [ ] **Step 4: In game, Review Focus 1:** trade with an NPC-less case (open the trade, have the partner walk out of range, or test with `/run` that `UnitClass("NPC")` is nil after the trade closes). The panel shows no tag and no "Their best" line, and no error.
- [ ] **Step 5: In game, Review Focus 5:** a Rogue trades a 2H staff. Only enchants that fit a 2H weapon get a tag.
- [ ] **Step 6: Add the deDE/frFR strings**, run the static check, and commit `UI/Trade.lua Locales/deDE.lua Locales/frFR.lua` with message `Trade panel: lead with the customer's best enchant for their class`.

### Task 5: Docs and release notes

**Files:**
- Modify: `README.md` (Endgame row of the feature table, "Enchanting for others" bullet, "Data sources": credit Timesaver with the date)
- Modify: `CHANGELOG.md` (new `## v1.6.0` section, via the `changelog` skill)
- Modify: `docs/DEVELOPMENT.md` (add the Task 3 and Task 4 in-game checks to the manual checklist, and a line on refreshing `Data/BestEnchants.lua` from Timesaver)

- [ ] **Step 1: Edit README and DEVELOPMENT** as listed.
- [ ] **Step 2: Write the changelog entry** with the `changelog` skill (few words per line).
- [ ] **Step 3: Static check, commit** with message `Docs and changelog for best enchants`.
