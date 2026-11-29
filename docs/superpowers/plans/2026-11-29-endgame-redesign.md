# Endgame Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the Endgame tab into an at-a-glance page: Best enchants per character (with gear state, alt dropdown and an All classes grid), a Mooncloth status tile, crafts/patterns as tables, and short labels.

**Architecture:** Effect IDs join `Data/BestEnchants.lua`. `Endgame.lua` saves each character's spec and gear and computes rows, grid cells and gear verdicts (pure functions over saved records). A new `UI/EndgameBest.lua` draws the Best enchants card as real frames. `UI/TabEndgame.lua` learns to host custom-frame cards and gets the Mooncloth tile and the tables.

**Tech Stack:** Lua 5.1 WoW addon (Interface 16001, WoW Forever). No Lua interpreter or test runner: verification is the static check plus careful reading; in-game checks are listed for the owner (the folder is junctioned into the game, `/reload` picks edits up).

**Spec:** `docs/superpowers/specs/2026-11-29-endgame-redesign-design.md`

## Global Constraints

- Lua 5.1: no `goto`, no `//`; locals defined before use.
- UI strings Latin-1 only; every new string through `L[...]` with `Locales/deDE.lua` and `Locales/frFR.lua` entries, same `%s`/`%d` order.
- Data in `Data/`, logic in `Logic.lua` / `Service.lua` / `Endgame.lua`, UI in `UI/`.
- No SecureActionButton in the main window. No new settings.
- Wowhead may show a human-verification page: never bypass it; stop and leave the rest unknown.
- Never show *Upgrade* or *Empty* by guess: unknown -> *Enchanted*; no saved gear -> no gear word.
- Formula words (*Known*, *Learn now*, *Too early: N*) only from the logged-in character (`ns.KnowsSpell`, `ns.ProfessionSkill("ENCHANTING")`).
- Status colours (`ns.Color` keys): Done `good`, Upgrade `warn`, Empty orange (`bad` if there's no orange key), Known `text`, Learn now `gold`, Too early / No item / Enchanted `muted`.
- Card leads: removed or 6 words at most. Explanations go in tooltips.
- Commit messages end with a blank line and `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

**Static check (every task):** from the repo root in Git Bash:
```bash
grep -nP '[^\x00-\xFF]' Data/*.lua Endgame.lua Service.lua UI/*.lua Locales/*.lua || echo LATIN1-OK
```
Expected: `LATIN1-OK`.

## Review Focus

1. **Alt with no saved gear** (all alts until their next login on this version): rows show only the formula word, and the dropdown says *no gear data yet*. Task 2, step 3; Task 3, step 4.
2. **Non-enchanter logged in** (the tab shows for a 250 tailor): rows show the gear word only; the grid has no bright/dark states and no *Most wanted* line. Task 2, step 3; Task 3, step 5.
3. **Character below level 10 / no talent points:** the class's first spec is used and the dropdown says *(no talents)*; no error from an empty talent tree. Task 2, step 2.
4. **An enchant whose `effect` is unknown, or an unrecognised enchant on the item:** *Enchanted*, never *Upgrade* or *Done*. Task 2, step 3.
5. **Mooncloth not known and no tailor alts:** the tile shows only *Learn: [pattern] from [map] Qia*, no empty chips row or timer. Task 4, step 2.

---

### Task 1: Data (effect IDs, Wisdom locs, Mooncloth users)

**Files:**
- Modify: `Data/BestEnchants.lua` (each `ns.BEST_FORMULAS` row gets `effect = <number>` or `effect = { n, m }`; row 1219579 gets `locs = { INVTYPE_HOLDABLE = true }`)
- Modify: `Data/Endgame.lua` (`mooncloth = true` on `ns.ENDGAME_PATTERNS.tailoring` rows whose recipe uses Mooncloth)

**Interfaces:**
- Produces: `f.effect` (number, list of numbers, or nil), `f.locs` (optional equip-type set), pattern `p.mooncloth` (true or nil).

- [ ] **Step 1:** For each of the 30 formulas, read the "Enchant Item" effect ID from Wowhead Forever (`https://www.wowhead.com/forever/spell=<id>`, built-in browser; the effect section shows e.g. "Enchant Item: Permanent (1900)"). If one enchant has several effect variants on Forever, list them. Stop at a verification page and leave the rest nil.
- [ ] **Step 2:** Add `locs` to 1219579. For each tailoring pattern, check its reagents (Wowhead item/spell page) and set `mooncloth = true` where Mooncloth (14342) is a reagent.
- [ ] **Step 3:** Static check; re-read for commas and braces. In the report, list which formulas have no `effect`.
- [ ] **Step 4:** Commit `Data/BestEnchants.lua Data/Endgame.lua` with message `Endgame data: enchant effect IDs, Mooncloth recipes`.

### Task 2: Saved spec and gear, rows and grid logic

**Files:**
- Modify: `Endgame.lua` (new section after the Mooncloth code)
- Modify: `Core.lua` only if `myRecord` must be exposed (expose it as `ns.MyRecord()`; keep the local name)

**Interfaces:**
- Consumes: `ns.BEST_ENCHANTS`, `ns.BEST_FORMULAS` (with `effect`, `locs` from Task 1), `ns.EnchantSlotKey`, `ns.EnchantSlotInfo`, `ns.KnowsSpell`, `ns.ProfessionSkill("ENCHANTING")` (returns `{skill, max}` or nil), `ns.db.chars`.
- Produces:
  - `Endgame.SPEC_ORDER[classFile] = { "Arms", "Fury", "Protection" }`: Timesaver spec names by talent tree index, for all 9 classes (WARRIOR Arms/Fury/Protection, PALADIN Holy/Protection/Retribution, HUNTER Beast Mastery/Marksmanship/Survival, ROGUE Assassination/Combat/Subtlety, PRIEST Discipline/Holy/Shadow, SHAMAN Elemental/Enhancement/Restoration, MAGE Arcane/Fire/Frost, WARLOCK Affliction/Demonology/Destruction, DRUID Balance/Feral/Restoration). Use the exact strings used as keys in `ns.BEST_ENCHANTS`.
  - `Endgame.MySpec() -> specName, noTalents (bool)`
  - Saved per character: `rec.spec`, `rec.noTalents`, `rec.gear = { [invSlot] = { item = itemID, loc = equipLoc, enchant = effectID or 0 } }`, `rec.gearSeen = time()`, for inventory slots 15 (back), 5 (chest), 9 (wrist), 10 (hands), 8 (feet), 16 (main hand), 17 (off hand).
  - `Endgame.Characters() -> list` of `{ key, name, class, spec, noTalents, gearSeen, me = bool }`, current character first, then by name; only records with a class.
  - `Endgame.BestRows(key) -> rows`: for that character's class and spec, in slot order Back, Chest, Wrist, Hands, Feet, Main Hand, Off Hand, skipping slots with no pick: `{ slot = "Back", inv = 15, spell, gear = "done"|"upgrade"|"empty"|"noitem"|"enchanted"|nil, formula = "known"|"learn"|"early"|nil, skill = N }`.
  - `Endgame.BestGrid() -> grid`: `grid[slot][classFile] = { spell, extra = N (other distinct picks among that class's specs), formula = "known"|"learn"|"early"|nil }`, plus `Endgame.MostWanted(n) -> { spell, ... }`: up to n spells not known by the logged-in character, by spec count (`ns.BestFormulaRows`'s counting), empty when the logged-in character has no Enchanting.

- [ ] **Step 1: Capture.** On `PLAYER_ENTERING_WORLD` and on `PLAYER_EQUIPMENT_CHANGED` (throttled to once per 2 s with `C_Timer.After`) and `PLAYER_TALENT_UPDATE` / `CHARACTER_POINTS_CHANGED`, write `rec.spec`, `rec.noTalents`, `rec.gear`, `rec.gearSeen`. The enchant is the 2nd field of `GetInventoryItemLink("player", inv)` (`item:%d+:(%d*)`), empty means 0. Never write at `PLAYER_LOGOUT`.
- [ ] **Step 2: Spec.** `GetTalentTabInfo(i)` (pcall) for i = 1..3; points spent is the 5th return. Highest wins (ties: lowest index). All zero or the API is missing: first spec, `noTalents = true`.
- [ ] **Step 3: Verdicts.** For one row:
  - gear = nil when `rec.gear` is missing (no saved gear);
  - `noitem` when the slot has no item, or the item's equip type doesn't fit the pick (`f.locs` if present, else `ns.EnchantSlotInfo(ns.EnchantSlotKey(spell, f.name)).locs`);
  - `empty` when the enchant is 0;
  - `done` when the enchant is in the pick's `effect` (number or list);
  - `upgrade` when the enchant equals an `effect` of any other `ns.BEST_FORMULAS` row;
  - else `enchanted`.

  formula = nil when the logged-in character has no Enchanting; else `known` (`ns.KnowsSpell`), `learn` (skill >= `f.skill`), or `early`.
- [ ] **Step 4: Static check; trace by hand in the report:**
  - a Frost Mage with Superior Defense on the cloak (effect in data) gives `done`;
  - a Mage with an unrelated cloak enchant 1234 gives `enchanted`;
  - an alt with no `rec.gear` gives gear nil;
  - a Mage holding no off-hand item gives an Off Hand row of `noitem`;
  - a Rogue has no Off Hand row.
- [ ] **Step 5:** Commit `Endgame.lua` (and `Core.lua` if touched) with message `Endgame: save spec and gear per character, best rows and grid`.

### Task 3: Best enchants card (new UI file)

**Files:**
- Create: `UI/EndgameBest.lua` (add to `DustyThready.toc` right after `UI\TabEndgame.lua`)
- Modify: `UI/TabEndgame.lua`: `refresh` accepts a card descriptor `{ custom = function(frame, width) -> height }` and calls it instead of setting `body`. Custom frames are pooled per card type, and plain cards hide them. Remove `bestEnchantsCard` and the `dtench` row code from the FontString path, but keep `ns.EndgameLinkEnter`'s enchant tooltip as a reusable `ns.ShowEnchantTooltip(owner, spell)`.
- Modify: `Locales/deDE.lua`, `Locales/frFR.lua`

**Interfaces:**
- Consumes: Task 2's `Endgame.Characters`, `Endgame.BestRows`, `Endgame.BestGrid`, `Endgame.MostWanted`; `ns.BestClassesFor(spell)`; `ns.ShowNpcOnMap(name)`; `MenuUtil.CreateContextMenu(owner, function(_, root) root:CreateRadio(text, isSelected, setSelected, data) end)` (Auctionator uses MenuUtil on this client; fall back to a small list of `UI.Button`s if `MenuUtil` is nil).
- Produces: `ns.EndgameBestCard(snap) -> descriptor or nil` (nil only when no character has a class record), used by `UI/TabEndgame.lua` in place of `bestEnchantsCard`.

New strings (exact English): `"Best enchants"` (exists), `"All classes"`, `"Done"`, `"Upgrade"`, `"Empty"`, `"No item"`, `"Enchanted"`, `"Known"`, `"Learn now"`, `"Too early: %d"`, `"no gear data yet"`, `"seen %dd ago"`, `"(no talents)"`, `"Most wanted you don't know:"`, slot labels `"Back"`, `"Chest"`, `"Wrist"`, `"Hands"`, `"Feet"`, `"Main Hand"`, `"Off Hand"` (reuse existing keys if present).

- [ ] **Step 1: Header.** Title *Best enchants* and the dropdown button on the right. Its text is `Name - Class (Spec)`, with the class name in class colour. Each entry adds *(no talents)*, *no gear data yet*, or *seen Nd ago* (when `gearSeen` is older than 86400 s). The last entry is *All classes*. The selection is a file-local variable that resets to the current character on `PLAYER_LOGIN`. No lead line.
- [ ] **Step 2: Character view.** One row frame per `BestRows` entry, laid out like this:
  - slot label (muted, fixed width 70);
  - enchant icon (16) and name in violet;
  - right-aligned status: `Done` alone when gear is done; otherwise the gear word (if any), then two spaces, then the formula word (if any).

  Hovering the row calls `ns.ShowEnchantTooltip`. Clicking pins the vendor when `f.npc` has coordinates; shift-click links via `ns.InsertLink(ns.RecipeLink(spell))`.
- [ ] **Step 3: All classes view.** The grid is a header row of 9 class icons (`CLASS_ICON_TCOORDS` on `Interface\Glues\CharacterCreate\UI-CharacterCreate-Classes`), then 7 rows of slot label plus 9 cells (enchant icon 18). Cell looks:
  - `known`: full;
  - `learn`: alpha 0.85;
  - `early`: desaturated, alpha 0.4;
  - formula nil: full.

  Other details:
  - `extra > 0`: small `+N` in the cell's bottom-right corner;
  - an empty cell is blank;
  - the logged-in character's class column gets a faint highlight texture behind it;
  - cell hover shows `ns.ShowEnchantTooltip`.

  Below the grid, the *Most wanted you don't know:* line with icon buttons (click pins the vendor), hidden when `MostWanted` is empty.
- [ ] **Step 4: Review Focus 1.** An alt with no gear shows only formula words, and its dropdown entry says *no gear data yet*.
- [ ] **Step 5: Review Focus 2.** With no Enchanting: there are no formula words, grid cells are at full alpha, and there's no *Most wanted* line.
- [ ] **Step 6:** Locales, static check, and commit `UI/EndgameBest.lua UI/TabEndgame.lua DustyThready.toc Locales/deDE.lua Locales/frFR.lua` with message `Endgame: Best enchants per character with gear state, alt dropdown, class grid`.

### Task 4: Mooncloth tile, tables, wording

**Files:**
- Modify: `UI/TabEndgame.lua` (`moonclothCard`, `craftsCard`, `patternsCard` become `custom` cards)
- Modify: `Locales/deDE.lua`, `Locales/frFR.lua` (remove keys that are no longer used, after a grep)

**Interfaces:**
- Consumes: the `custom` descriptor from Task 3; `Endgame.Tailors()`, `Endgame.KnowsMooncloth()`, `Endgame.UpdateMooncloth()`, `Endgame.FormatLeft(sec)`, `Endgame.ClassName(entry)`, `ns.CraftProfit(craft)`, pattern `p.mooncloth` (Task 1), `ns.MOONCLOTH`.

New strings (exact English): `"READY"`, `"4-day cooldown"`, `"Used by:"`, `"Learn:"`, `"Sells %s"`, `"2 Felcloth %s"`. Table rows use the existing `"skill %d"`. Leads: Crafts `"Profit after AH cut and mats"`; Patterns: none.

- [ ] **Step 1: Mooncloth tile.** One row:
  - the Mooncloth icon (24) and the name;
  - on the right, the state in a 16-pt font: `READY` in `good`, or `Endgame.FormatLeft` for your own tailor;
  - under the state, `4-day cooldown` in muted.

  Second line: `Used by:` and the icons (16) of the patterns with `mooncloth = true`, with an item tooltip on hover.

  Third line: alt tailors as `Endgame.ClassName(e)` plus their state, separated by `  ·  `, then `Sells 63g · 2 Felcloth 2g` from `ns.CraftProfit(ns.ENDGAME_CRAFTS[1])` (each part only when known).

  When Mooncloth isn't known: `Learn:` with the pattern item link and the `ns.NpcLink` to Qia, and `(Tailoring 250)` when below the skill.
- [ ] **Step 2: Review Focus 5.** Mooncloth not known and no alts: only the Learn line shows.
- [ ] **Step 3: Crafts table.** Rows are icon (16) and name (item tooltip on hover, with `L[craft.why]` added under the item tooltip) | profit right-aligned in a fixed-width column (+green / -red / `sells ~X` / `--` when there's no AH data) | `skill N` right-aligned, muted when `skill > yours`. Only crafts whose profession the character has.
- [ ] **Step 4: Patterns table.** Rows are icon and name (item tooltip on hover; the tooltip adds `L[p.src]: where`) | `Known` (`good`) or `skill N` (muted) | `L[p.src]`. Clicking pins `p.npc` when it has coordinates.
- [ ] **Step 5:** Grep for locale keys that are no longer used (old leads, `why` keys still used in tooltips stay), remove them from deDE/frFR, run the static check, and commit `UI/TabEndgame.lua Locales/deDE.lua Locales/frFR.lua` with message `Endgame: Mooncloth tile, crafts and patterns as tables, shorter labels`.

### Task 5: Docs and changelog

**Files:**
- Modify: `README.md` (Endgame row), `CHANGELOG.md` (rewrite the v1.6.0 Endgame lines with the `changelog` skill), `docs/DEVELOPMENT.md` (replace the Endgame checks with the new ones: dropdown, gear words for the Review Focus cases, grid states, Mooncloth tile, tables; add "check 3 `effect` IDs against item links in game"), `docs/ARCHITECTURE.md` (`UI/EndgameBest.lua` and the saved `spec`/`gear` fields)

- [ ] **Step 1:** Edit the docs as listed; the changelog stays at a few words per line.
- [ ] **Step 2:** Static check, then commit with message `Docs and changelog for the Endgame redesign`.
