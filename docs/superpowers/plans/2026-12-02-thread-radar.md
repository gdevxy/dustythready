# Thread Radar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cloth icons on enemy nameplates (bright = your path needs it, dim gold = it sells), a target
tooltip line, a `+N cloth` session count and a Settings checkbox, from Wowhead Forever drop data plus
cloth you loot yourself.

**Architecture:** A generated data file (`Data/ClothDrops.lua`) maps NPC ID to cloth drop %. `Radar.lua`
holds the logic (which cloth a mob gives, whether you need it, learning from loot). `UI/Radar.lua` draws
the nameplate icons and the tooltip line. Session, Settings, locales and docs get small additions.

**Tech Stack:** Lua 5.1 WoW addon (Interface 16001, WoW Forever), PowerShell generator.

**Spec:** `docs/superpowers/specs/2026-12-02-thread-radar-design.md`

## Global Constraints

- Lua 5.1, no `goto`, no `//`; there is no Lua interpreter: review syntax by reading.
- UI strings Latin-1 only: no character above U+00FF in any `.lua` file.
- Every new UI string goes through `L[...]` with deDE and frFR entries.
- Setting: `ns.db.radar ~= false` means on (on by default).
- Data kept: entries with at least 20 recorded kills (`outof >= 20`) and `percent >= 5`.
- Cloths: Linen 2589, Wool 2592, Silk 4306, Mageweave 4338, Runecloth 14047.
- API calls that may fail or return secret values go through `pcall` / `ns.clean`.
- No secure frames; nothing parented to the main window.

## Review Focus

- Mob in combat whose GUID reads as secret: no icon, no Lua error (Task 3 check 4).
- Character without Tailoring: no icons, no tooltip line, no error (Task 3 check 5).
- Nameplate reused for another unit: the old icon must not stay on the new mob (Task 3 check 3).
- Looting cloth from a chest / object (GUID not `Creature-`): nothing learned, no error (Task 2 check 3).
- Radar turned off in Settings: every visible icon hides at once, and stays hidden (Task 3 check 6).

---

### Task 1: Cloth drop data

**Files:**
- Create: `tools/extract-cloth-drops.ps1`
- Create: `Data/ClothDrops.lua`
- Modify: `DustyThready.toc` (add `Data\ClothDrops.lua` after `Data\Places.lua`)

**Interfaces:**
- Produces: `ns.CLOTH_DROPS[npcID] = { [clothID] = percent, ... }` (percent a number, one decimal);
  `ns.CLOTHS = { 2589, 2592, 4306, 4338, 14047 }`.

- [ ] **Step 1:** Write the generator. For each cloth, GET `https://www.wowhead.com/forever/item=<id>`,
  find `id: 'dropped-by'`, then the `data: [` that follows, and bracket-match to the closing `]`; parse
  with `ConvertFrom-Json`. Keep `outof >= 20 and percent >= 5`. Header comment: usage, source, date,
  and the browser fallback (open the item page in a browser, run
  `JSON.stringify(g_listviews['dropped-by'].data.map(x=>[x.id,x.percent,x.outof]))`, save to
  `tools\cloth-<id>.json`; the script reads that file when present instead of fetching).
  Output sorted by NPC ID, one line per NPC: `[5996] = { [4338] = 77.0 },  -- Nethergarde Engineer`.
  Strip non-Latin-1 characters from names in comments.
- [ ] **Step 2:** Run `powershell -ExecutionPolicy Bypass -File tools\extract-cloth-drops.ps1`.
  Expected: prints per cloth the kept count (roughly 200-250 each), writes `Data/ClothDrops.lua`.
- [ ] **Step 3:** Check: the file starts `local _, ns = ...`; grep `[5996]` (or another mob from the
  Wowhead top list) is present; no character above U+00FF.
- [ ] **Step 4:** Commit `feat: Wowhead Forever cloth drop data`.

### Task 2: Radar logic and loot learning

**Files:**
- Create: `Radar.lua` (after `Session.lua` in the toc)
- Modify: `Core.lua` DEFAULTS (add `clothLearned = {}`), `DustyThready.toc`

**Interfaces:**
- Consumes: `ns.CLOTH_DROPS`, `ns.CLOTHS` (Task 1); `ns.CapNeeds(prof, snap)`, `ns.CapMissing(totals, produced, id)`,
  `ns.BOLTS` (`{ bolt, cloth, n, spell }`), `ns.Snapshot()`, `ns.clean`.
- Produces (`ns.Radar`):
  - `Radar.Enabled() -> boolean`: `ns.db.radar ~= false` and the character has Tailoring.
  - `Radar.NpcID(guid) -> number|nil`: 6th `-` field of a `Creature-` or `Vignette-` GUID; nil for
    anything else, nil or secret input.
  - `Radar.Need(clothID) -> number`: cloth still missing up to the trainer cap, including missing bolts
    times their `n`; cached, invalidated on `DT_REFRESH`.
  - `Radar.ForNpc(npcID) -> { cloth, pct|nil, need, state }|nil`: `state` is `"need"` or `"gold"`;
    picks the cloth with `need > 0` and the highest %, else the highest %; learned entries have `pct = nil`
    and rank below any Wowhead %. nil when the mob drops no cloth or the radar is disabled.
  - Fires `DT_RADAR` after the need cache is rebuilt, and when the setting changes.

- [ ] **Step 1:** Implement the functions above. Need cache rebuilt lazily on the first call after
  `DT_REFRESH`, then `ns:Fire("DT_RADAR")`.
- [ ] **Step 2:** Learning: on `LOOT_OPENED`, for each slot `1..GetNumLootItems()`, item ID from
  `GetLootSlotLink(slot)`; if it is one of `ns.CLOTHS`, read `GetLootSourceInfo(slot)` (pcall; returns
  guid, quantity pairs), and for each GUID with an NPC ID not in `ns.CLOTH_DROPS` set
  `ns.db.clothLearned[npcID][clothID] = true`.
- [ ] **Step 3: Checks (in game, after `/reload`)**
  1. `/dump DustyThready.Radar.NpcID(UnitGUID("target"))` on a mob gives its NPC ID; on yourself gives nil.
  2. `/dump DustyThready.Radar.ForNpc(<an ID from ClothDrops>)` gives cloth, pct, need, state.
  3. Loot cloth from a mob missing in the data: `/dump DustyThreadyDB.clothLearned` shows it; loot a chest: no error.
- [ ] **Step 4:** Commit `feat: Thread Radar logic and loot learning`.

### Task 3: Nameplate icons and tooltip line

**Files:**
- Create: `UI/Radar.lua` (after `UI\ZoneHint.lua` in the toc)

**Interfaces:**
- Consumes: `ns.Radar.*` (Task 2), `ns.ItemName`, `C_Item.GetItemIconByID`.

- [ ] **Step 1:** Nameplates. `NAME_PLATE_UNIT_ADDED(unit)`: plate = `C_NamePlate.GetNamePlateForUnit(unit)`;
  icon texture created once per plate (stored in a weak-keyed table), 16x16, anchored `RIGHT` of the
  plate's name text (`plate.UnitFrame.name` when present, else `BOTTOM` of the plate). Set it from
  `Radar.ForNpc(Radar.NpcID(UnitGUID(unit)))`: `"need"` = full colour, alpha 1, not desaturated;
  `"gold"` = `SetDesaturated(true)`, vertex colour `1, 0.82, 0.4`, alpha 0.7; nil = hide.
  `NAME_PLATE_UNIT_REMOVED`: hide that plate's icon. `DT_RADAR`: re-apply to all visible plates
  (`C_NamePlate.GetNamePlates()`, unit from `plate.namePlateUnitToken`). Whole body in pcall.
- [ ] **Step 2:** Tooltip. `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, fn)`:
  for the tooltip's unit, add one line. Copy (through `L`):
  - need: `"%s %d%% - your path needs %d more"` (cloth name, pct, need)
  - gold: `"%s %d%% - sells, you have enough"`
  - learned (no pct): `"%s (seen) - your path needs %d more"` / `"%s (seen) - sells, you have enough"`
  The line starts with the cloth icon `|T<icon>:14|t `; colour gold for need, muted for sells.
- [ ] **Step 3: Checks (in game)**
  1. Enemy nameplates on (V) near humanoids at your level: bright icons on mobs dropping needed cloth.
  2. A mob dropping only cloth you have enough of: dim gold icon. Critters and beasts: no icon.
  3. Run past many mobs (plates recycled): icons never sit on the wrong mob.
  4. Pull a mob: no Lua error in combat (BugSack empty); icons may stay as they were.
  5. Character without Tailoring: no icons, no tooltip line.
  6. Untick Thread Radar (Task 4): all icons hide at once; tick: they come back.
- [ ] **Step 4:** Commit `feat: Thread Radar nameplate icons and tooltip line`.

### Task 4: Session count, Settings, locales, docs

**Files:**
- Modify: `Session.lua` (cloth counted like reagents, separate total), `UI/Main.lua` (checkbox, popover height),
  `Locales/deDE.lua`, `Locales/frFR.lua`, `README.md`, `docs/ARCHITECTURE.md`, `docs/DEVELOPMENT.md`, `CHANGELOG.md`

**Interfaces:**
- Consumes: `ns.CLOTHS` (Task 1); `DT_RADAR` (Task 2).
- Produces: `Session.Gains().cloth`.

- [ ] **Step 1:** Session: track `ns.CLOTHS` with the same bag-diff and busy-window rules into a
  `cloth` total; footer adds `L["+%d cloth"]` after the dust part.
- [ ] **Step 2:** Settings: `check(L["Thread Radar (cloth on nameplates)"], -110, ...)`, setter writes
  `ns.db.radar` and fires `DT_RADAR`; move the two hint lines and the popover height down by 26.
- [ ] **Step 3:** deDE / frFR entries for every new string. Search all `.lua` for characters above U+00FF.
- [ ] **Step 4:** Docs: README feature bullet, ARCHITECTURE file map (`Radar.lua`, `UI/Radar.lua`,
  `Data/ClothDrops.lua`, generator), DEVELOPMENT checklist item with Task 3's checks, CHANGELOG entry
  through the `changelog` skill (new version section, unreleased).
- [ ] **Step 5: Checks:** footer shows `+N cloth` after looting cloth; buying cloth at the AH or taking it
  from mail does not count. Settings checkbox remembers its state across `/reload`.
- [ ] **Step 6:** Commit `feat: Thread Radar settings, cloth session count, docs`.
