# Endgame tab redesign: design

Date: 2026-11-29. Status: draft, awaiting the owner's approval.
Builds on `2026-11-29-best-enchants-design.md` (shipped on branch `best-enchants`).

## Intent

The owner's motto: as little text as possible, the UI tells everything at a glance. After seeing
the first Endgame version in game, the owner found:
- "What's best for me?" can't be answered at a glance.
- The green tick (= you know the formula) means nothing without explanation.
- The wording is far too long ("Every Mooncloth recipe needs it. One per tailor every 4 days:
  craft it on cooldown.").

## Goals

### Part A: Best enchants, per character

1. **Character view** (default): the card shows the character you're playing.
   - A dropdown in the card header: *Frieza - Mage (Frost)*. It lists your characters
     (from `ns.db.chars`, class known), current one first, and a last entry *All classes*.
     Each alt shows how old its data is (*seen 3d ago*) when it's older than a day.
   - One row per slot that the selected character's spec has a pick for (Back, Chest, Wrist,
     Hands, Feet, Main Hand, Off Hand; "—" cells skipped).
   - Each row: slot label, the best enchant (icon + name, hover = the existing enchant tooltip),
     then a status:
     - **Done** (green): the best enchant is on the equipped item.
     - Otherwise a gear word and a formula word:
       - gear: **Upgrade** (another enchant is on), **Empty** (no enchant), **No item** (slot empty,
         or the item can't take that enchant, e.g. no shield);
         **Enchanted** (an enchant is on but we don't know the best one's effect ID, see
         Constraints);
       - formula: **Known**, **Learn now** (hover/click = where), **Too early: 290**.
   - Click a row: pins the vendor on the map when we have coordinates (as today).
2. **Spec** comes from the talent tree with the most points (`GetTalentTabInfo(i)`, 5th return =
   points spent), mapped by tree **index** to Timesaver's spec names (not by localized name).
   No talent points yet: use the class's first spec and mark the dropdown entry *(no talents)*.
3. **Gear and spec are saved per character** in `ns.db.chars[key]` on login and when equipment
   changes (`PLAYER_EQUIPMENT_CHANGED`, throttled), never at logout:
   `rec.spec = "Frost"`, `rec.gear = { [invSlot] = { item = id, enchant = effectID or 0 } }`,
   `rec.gearSeen = time()`. Alts show their last saved state.
4. **All classes view** (dropdown's last entry, for enchanting customers): a grid, rows = 7 slots,
   columns = 9 class icons. Each cell is the icon of that class's most common pick for the slot
   (a small *+1* in the corner when its specs disagree). Cell look carries the state, no symbols:
   bright = you know it, normal = learn now, dark/desaturated = too early. The current
   character's class column is highlighted. Hover = enchant tooltip with the specs. Under the grid,
   one line: *Most wanted you don't know:* with up to 4 enchant icons (by spec count), click pins
   the vendor.

### Part B: Mooncloth, crafts and patterns

5. **Mooncloth status tile**: icon + *Mooncloth*, a big state on the right (*READY* green, or
   *2d 4h*), a small *4-day cooldown* label; *Used by:* with the icons of the patterns that need
   Mooncloth (hover = item tooltip); alts as class-coloured name chips with their state; one short
   price line: *Sells 63g · 2 Felcloth 2g*. Not known yet: *Learn: [pattern] from [map] Qia* only.
6. **Crafts that pay** becomes a 3-column table: icon + name | profit, right-aligned |
   skill (dim when not reached). The `why` lines move into the row tooltip.
7. **Patterns worth chasing**: same table: icon + name | *Known* or skill | source word
   (*Vendor*, *Drop*...). The where text moves into the tooltip (map pin on click stays).
8. **Wording**: card leads are removed or 6 words at most. Labels, not sentences. Every
   explanation lives in a tooltip.

## Non-goals

- No enchanting from this card (the trade panel and Craft buttons do that).
- No spec picker beyond what talents say (a dropdown per character, not per spec).
- No gear for alts beyond what was saved on their last login.
- No change to the trade panel.

## Anti-goals

- A symbol whose meaning needs explaining (the tick).
- Showing *Upgrade* on an item that already has the best enchant (wrong verdicts kill trust): when
  unsure, say *Enchanted*.
- More text than today on any card.

## Constraints

- Lua 5.1, no interpreter, Latin-1 only in UI strings, data in `Data/`, logic in `Logic.lua` /
  `Service.lua` / `Endgame.lua`, UI in `UI/`. deDE/frFR for every new string.
- No SecureActionButton in the main window.
- The enchant on an equipped item is the 2nd field of its item link (`item:<id>:<enchantID>:...`),
  an **effect ID**, not the formula's spell ID. Each `ns.BEST_FORMULAS` row gets
  `effect = <SpellItemEnchantment ID>` from Wowhead Forever (spell page, "Enchant Item" effect).
  Missing `effect` -> that row can only say *Enchanted* / *Empty*.
- Wowhead may show a human-verification page: never bypass it; stop and mark the rest unknown.
- The card is no longer a single FontString body: Best enchants, the Mooncloth tile and the tables
  need their own frames (textures, rows) inside the Endgame scroll. Keep pooling (`UI.Pool`).
- There's no dropdown widget in `UI/Widgets.lua`. Use the client's menu API if the installed
  addons show it works on Forever (e.g. `MenuUtil`), else a small custom popup list.

## Approaches (for detecting "Done")

1. **Effect IDs in the data** (picked by the owner), with "Enchanted" as the per-row fallback.
2. Tooltip text matching: no research, but fragile across wording, locales and Forever-only
   enchants; could show wrong verdicts.
3. Only enchanted / empty: always right, but no *Upgrade*.

## Decided by the owner

- Best enchants is about the character you play, with a dropdown for alts (+ *All classes*).
- Show what's on the gear (Done / Upgrade / Empty).
- Effect IDs in data (approach 1).
- Redesign direction for Mooncloth tile, tables, wording (proposed, not objected to).
- **Formula words come only from the character you're logged in on** (`ns.KnowsSpell`,
  `snap.enchanting.skill`). Nothing new is saved for formulas. On a character without Enchanting,
  rows show the gear word only (Done / Upgrade / Empty / No item / Enchanted), and the All classes
  grid shows every cell at normal brightness with no *Most wanted you don't know* line.

## Claude's calls (owner to check)

- Part A first, then Part B; each lands as its own commits.
- *Most wanted you don't know* replaces the folded *Later* line in the All classes view; the
  character view has no Later line (each row says *Too early: N*).
- Status words in colour (green Done, yellow Upgrade, orange Empty, white Known, gold Learn now,
  grey Too early / No item).
- Alt data older than a day shows *seen Nd ago* in the dropdown.
- **No saved gear yet** for a character (alts until their next login on this version): rows show
  the formula word only, and the dropdown entry says *no gear data yet*. Never *Empty* by guess.
- **Done / Upgrade rule:** `effect` may be a number or a list. *Done* when the worn effect is one
  of the best formula's effects. *Upgrade* only when the worn effect is a known effect of another
  formula in `ns.BEST_FORMULAS`. Any other non-zero effect -> *Enchanted* (no verdict).
- **Off Hand:** a row is evaluated against the equipped off-hand item's equip type. Shield picks
  need `INVTYPE_SHIELD`; Off-Hand - Wisdom needs `INVTYPE_HOLDABLE` (a `locs` field on its
  `ns.BEST_FORMULAS` row, since it has no slot in `Data/EnchantSlots.lua`). Wrong type or empty ->
  *No item*. Dual-wield specs have no Off Hand pick in Timesaver, so no row. Main Hand picks use
  the existing Weapon / 2H Weapon slot rules.
- The dropdown lists every character with a known class, all levels; the selection resets to the
  current character at each login.
- A missing `effect` for some formulas is fine for the first release (those rows fall back to
  *Enchanted* / *Empty*).

## Builder's calls

- Exact layout sizes, fonts, colours from `ns.C`.
- How the dropdown is built (menu API vs custom list).
- Which item types can take each enchant (reuse `ns.EnchantSlotInfo(...).locs`).
- Data for *Used by* (a `mooncloth = true` flag on `ns.ENDGAME_PATTERNS.tailoring` rows, from
  Wowhead, or the recipe's reagents when the client knows them).

## To check in game

- `GetTalentTabInfo` returns points spent as the 5th value on Forever (DBM-Core uses it so).
- Item link enchant field for 3 known enchants matches the `effect` data.
- The dropdown opens, lists alts, and switching updates the card.
