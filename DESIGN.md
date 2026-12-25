# Magnetic Harbor — visual direction
Approved R21 direction: midnight-indigo enamel, warm polished copper bevels and rivets, cream Alegreya lettering. Use shared high-resolution vector plates and nine-patch resources in art/ui/copper and scenes/ui/copper. Keep original pixel-art item/upgrade icons and world visuals. New UI and NPC work follows this visual language without changing established gameplay or the main menu composition.
Pasha uses the separately approved R20 parchment dialogue card, original pixel portrait, dark mouth, independent rigid pixel shoulder/head layers and voice timing. Do not restyle that dialogue as copper without a new explicit design decision.
Narrative: Pasha runs Brasswater harbor and knows the protagonist's family. The father's debt creates a reason to earn coin salvaging scrap; no arbitrary debt mechanic yet. Tutorial lines, catch quota and stage behavior are defined separately from economy resources.

## R27 — Approved icon language and UI audio

Future icons use the approved R26 category emblems as the reference: hand-detailed dimensional pixel art, dark navy/copper contrast, patinated brass and oxidized metal, deliberate pixel clusters, transparent silhouette, no generic flat vector enlargement. Separate smaller readable variants when needed. Keep original existing icons until specifically replacing them. Back arrow uses the same language. Shop product pages show only Back; categories are selected from the chooser. All accepted buttons share the original R26 category click sample, same pitch, −21 dB default (6 dB quieter than R33), dedicated UI bus and the existing Effects volume/mute. No hover cues. Sliders are entirely silent on track clicks, dragging, releases and keyboard adjustment; do not add a click preview. Keep their volume updates immediate. Gameplay, voices and music remain separate.

## Shared tactile buttons

Use ordinary native Godot Button controls for every interactive UI action. ButtonFeedback automatically adds a non-interactive rendering child, keeping the original hit box, focus, layout and text/icon theme. The approved R26 press and recoil values now live in balance/button_motion.tres. Keep motion on that visual only; do not scale the interactive Button or add competing press tweens. Reduced Motion is respected. The R27 single quiet sound plays only after domain acceptance: existing purchase/sale/save/open cues share the same voice; for a new accepted action call ButtonFeedback.accepted(game.sfx) exactly once instead of playing a sound from raw press/hover. Disabled or rejected commands remain silent. Dialogue retains its existing parchment appearance and speech gate.

### Button focus and short taps

Mouse/touch focus never draws an outline. Keyboard navigation retains a restrained copper focus indicator, not a white ring. Hover changes the enamel or fill only; its border is the regular copper rim. A short tap reaches the same full depressed pose as a held Back press, then recoils within the existing release duration. Keep gameplay and dialogue action timing untouched.

### R30 interaction contract
Every accepted visible native button uses the approved Back depression and
recoil before the operation changes or hides its screen. Reserve the
source through ButtonFeedback; preserve immediate accepted click audio,
reject repeats while pending, and keep programmatic actions separate.
Do not add hover tooltips or floating labels on pointer hover anywhere.
Use clear icons and internal accessible names; gameplay contextual
warnings and tutorial objectives are not hover labels.

### R35 expedition entry

Fresh player preferences default Music and Effects to 50% independently; existing saved values (including zero), mute and accessibility settings must be preserved. Sliders remain silent and shared accepted UI clicks remain at the approved quiet gain.

After the treasure bottle unlocks the chart, the first uninterrupted three-second reading opens Pasha's boat offer. The ledger remembers the offer page, completion and ownership per slot. The shop opens a third icon-only Boats category after the offer, with the same R26 detailed antique-brass dimensional pixel style, no hover labels, and a Back button. The initial open fishing skiff costs 100 coins by editable balance resource, paid only by an accepted explicit purchase. Insufficient funds and repeat clicks do not debit. Previously visited R34 Wreckwater slots retain access without retroactive charges. First voyage is locked before ownership; later destinations and prestige remain future work.

Wreckwater is deep open ocean: the actual floor is approximately ten times deeper than the original region, unreachable with the current max rope. The compact fishing boat uses the selected R36 low curved cabin (not a house), is centred with the real anchor/winch, and supports casts to both sides. Far on the horizon show one large misted island representing the original harbour coast and only its faint lighthouse, no visible harbour buildings or background sailing ships. The near left and right authored rock profiles are physical solid faces; distant strata and decorative details remain background, not false collision planes. Keep original harbour geometry and saves independent.

### R36 selected boat and canyon physics

Pavlo chose concept No. 1: weathered wooden clinker hull, a low rounded cream-roof cabin with two teal panes, warm left lantern, buoy, rope details and right brass winch/davit. Preserve this silhouette and selected pixel clusters in the actual boat and future matching shop illustrations. The original Brasswater magnet is preserved byte-for-byte for all harbour states. The selected compact copper disc magnet applies only on the Wreckwater boat, with the same capture mechanics; choose the atlas by region, not by global replacement. Drive winch animation from signed actual rope travel, stop at idle, reverse when reeling, and keep the magnet/line attached to the shared swaying pulley. At night illuminate the lantern in warm pixel light with restrained water reflection; no daytime glow. The rounded, shaded native-pixel keel sits below the animated waterline. Real wave heave and roll drive the same boat, winch, pulley, wake and magnet attachment, with submerged hull tint and coherent contact foam.

Wreckwater uses visible authored side-cliff profiles as continuous collision, slide and spawn boundaries; validate both faces and keep the deep central abyss and independent regional stock. Place coral and kelp on/against the painted cliff at correct growth angles, never floating; retain rounded translucent detailed animated jellyfish, layered rock textures and coherent marine relics. The wreck rests deeper in the canyon. The original harbour retains its original magnet art and geometry.

### R37 ocean finish

The one distant home island must meet the waterline without a bright gap or submerged pale edge. Its recognizable tiny lighthouse remains mist-muted; land physically occludes sun, moon and stars despite fog and darkens at night. Gameplay stars are fixed in the sky with varied small soft glows and gentle irregular twinkle, not harsh flashing pixels.

Use fewer organic rooted coral colonies, rounded sponges, flowing slope-attached kelp and richer layered stone slabs, fractures and small embedded details. Keep physical cliff outlines identical to their visible near faces. Three deep fish forms and independent jellyfish move continuously in world space with natural turning, variable speeds and forward-facing sprite frames; no wraps, visible teleports or disappearing at camera boundaries. Harbor fish retain the original atlas but their routes use continuous turns.

### R39 Lost Cargo

Pavlo chose pixel concept Set 3 only. Stable material IDs 0–5 retain the original scrap; IDs 6–15 are the dented kettle, cast iron pan, metal lunch box, ceramic jug in basket, rusty padlock, steel mug, manual typewriter, steel pocket watch, cast iron clothes iron and tin storage box. Brighter 32px inventory icons and four depth-tinted world atlas rows preserve the chosen styles. Base values 3,3,4,4,5,3,7,6,5,4 coins are editable balance values; no gold or rare treasure. The earlier other concept sheets are not implemented.

Wreckwater spawns a small renewable shallow group of 3 old items (reachable with basic gear) and a moderate randomized 12-piece cargo group in a fixed deep navigable band y1000–1800, intentionally below all currently available rope upgrades (conservative reach including pickup clearance y934). The actual scenic abyss floor also remains out of reach. Future upgrades may unlock this fixed band; never move the band when upgrading. Never spawn in solid cliff, and keep ordinary shallow salvage available for earning. After a banked item, immediately replace it randomly within its regional group. A zero-wallet player can earn funds from shallow salvage or return free to Brasswater. Preserve old IDs, inventory, coins and region state on save migration.

The existing Dock inventory sale screen has separate Brasswater Scrap and Wreckwater Cargo categories: old scrap remains in Brasswater even if caught at sea. Sell All is scoped to the selected category, correct price and quantity are shown; the ten cargo rows scroll, other category remains intact after sale and reload. Keep the shared tactile motion and click sound, no hover labels.

### R40 region readiness and stable wave poses

Hold the named travel screen until the target region has loaded actual textures, camera, environment time and day/night tint, wave and other visual uniforms, and rendered synchronized frames. Block gameplay inputs throughout readiness and release only afterwards; retain global time, region stock and save continuity. Initial/reloaded slots use the same ready gate.

The selected boat rocks through 15 pre-rendered native binary-alpha source-pixel combinations (coherent hull/cabin roll and local hanging buoy poses) with integer heave/sway, mapped synchronized spool, lantern, actual line/home anchors and water contact; never fractionally rotate the displayed bitmap or allow individual nearest-neighbor pixels to crawl. The separate original and copper magnet atlases retain identical seven original pose footprints and controls.

Deep cargo positions are independent random X/Y draws in the fixed legal band, with cliff clearance and item separation; preserve banks, IDs, ages and counters on migration, and leave old shallow positions alone. Keep richer but fewer small rocks and coherent rooted plants away from crate overlaps; fish must retain shaded rounded silhouettes, forward-facing motion and continuous world identities.

### R41 - Source-pixel motion, debug switches and editor truth

The selected boat uses 11 authored native roll poses × 5 local buoy poses, retaining the source silhouette and exact integer pixel clusters. Both region-specific magnet atlases use 19 smooth native poses, preserving all seven original visible endpoints exactly. Present the boat, buoy, spool, contact foam, pulley, line and magnet coherently at 60 Hz; never change the established magnet movement, rope physics, capture or collision mechanics to create an animation.

Alt opens the debug-only switchboard: gear MAX ↔ level 0, 100000 ↔ 0 coins, skip ↔ return to tutorial (reversible only before treasure), and independent ∞ time and ∞ line. Infinite flags are session-only and reset when changing save slots. Block unsafe gear/rope reductions during a dive; the treasure gate stays unchanged. Never include these controls in the normal release experience or silently modify player saves.

Root plants and props with their full visible feet supported by the painted rock surface. Use actual visual exclusion footprints rather than loose bounding guesses to keep decorative crates, kelp and coral from overlapping. Replace banked Wreckwater Tier-2 stock immediately at a new visible random legal point in its regional depth band.

The Godot editor uses the same authoritative native scene textures, copper theme, current magnet/winch frames and Wreckwater profile. Open scenes/main.tscn for Brasswater and scenes/editor/wreckwater_preview.tscn for the full second location. Seeded illustrative loot exists only in the editor, never drives actual stock and never loads or writes a save. Hidden zero-extent authored berth markers remain only for explicit non-random placement and legacy test fixtures; the default live game uses randomized positions independently of them. Dynamic fauna, collision and simulation are deliberately runtime-only.


### R42 - Wreckwater cavern chambers and coherent copper rig

Wreckwater is a connected cave descent, not a parallel vertical shaft. The authoritative 1408x4450 native art and editable left/right rock contours share the same silhouette, with large asymmetric recessed chambers separated by short narrower throats. Layered fractured slate, hand-authored irregular shelves and subtle Brasswater-derived pixel grains replace flat rock faces. Three dry air alcoves in the recessed cave plane have a local level waterline and a conservative dry footprint: no submerged loot, swimmers or dust spawn inside them. Air pockets are visual atmosphere, not recharge or new progression. Preserve the actual boat, detailed grounded wreck, supported roots and independent scenic exclusions; the real lowest floor and valid central descent/return remain unchanged.

The three shallow old items remain accessible; twelve Tier-2 pieces still occupy the fixed 1000-1800 submerged band beyond ordinary paid upgrades. All visible stock and each new replacement reject rock, scenery, dry-pocket and item overlap. Geography/cargo version 4 migration of old regional stock clamps or relocates only invalid points, preserving material identity, state, quantities, counters and banked progression. Editor preview reads the same cave texture/profile and rejects its dry/decor footprints.

The Brasswater magnet remains unchanged. Wreckwater copper uses all nineteen same-shaped original source-pixel poses recolored in the selected copper palette. The actual visible eye is mapped per pose; draw the rope only to the eye with raster occlusion at the housing. Preserve physical line/payout, movement, capture, boat/shore anchors and the original animation behavior.


### R43 - Flooded horizontal galleries, depth scenery and irregular swell

R43 supersedes the R42 dry-pocket design completely: all caves are flooded, with no trapped-air overlay, dry-region metadata, spawn restriction or recharge mechanic. Wreckwater has five low horizontal galleries opening onto the uninterrupted central descent; the exact visible row-span cliff and real floor remain solid collision boundaries. The Tier-2 band stays fixed y1000-1800 and contains twelve randomized pieces beyond the ordinary paid-gear range; three basic surface scraps remain. The cavern has continuously interpolated teal, slate limestone and deep indigo basalt background fields and distant strata. Keep the original upper wreck; deeper supported landmarks are a collapsed masonry arch, rusted anchor, fossil ribs and bronze bell. Use varied rooted coral, shells, sponges, seven kelp beds, continuous 36 fish and 15 medusae. Full prop and animated envelopes exclude loot; geography/cargo-stock v5 moves only invalid restored points while retaining identity, stage, counters and earned items. The editor preview uses the same authoritative texture/profile.

Wreckwater-only four-component irregular swell is driven by deterministic C2 correlated time knots; the same CPU field is passed to both wave/contact shaders. Eleven coherent native hull states and five lagged buoy states, with five heave levels, synchronize hull, winch, rope sockets, docked magnet inertia, lantern and water/foam contact. No per-frame random draws and no change to Brasswater. The sea cosmetic tether follows the actual cliff y-breakpoints and safe water span; raster fringe is excluded from the inclusive rock/floor silhouette and from the R42 magnet cover. Preserve the physical rope path, paid radius, controls, same magnet eye cap and housing mask.

### R44 - Rounded cavern mini environments, full-water stock, and camera-local performance

R44 retains the connected fully flooded galleries and real floor, but replaces the harsh angular cliff profile with rounded monotonic Hermite transitions matching the authoritative native rock art and collision. Natural rounded structural rock clusters, softer strata and restrained native pixel texture blend replace flat faceted shapes. Four individually illustrated native pixel-art mini environments (ruined masonry nook, broken shipwreck timber/anchor site, embedded fossil remains, coral-shell garden) replace the schematic props, fake hard-cast shadows and flat blocks. Each visible bearing column is seated against the actual rounded cliff support, with no rectangle shadow/platform and separate conservative decor exclusion. Eight rooted kelp envelopes and 40 scenery footprints are shared by gameplay and the editor preview. The original Brasswater art remains intact.

The old fixed Tier-2 depth band is removed. Wreckwater has three randomized accessible ordinary starter slots plus 56 full-water mixed slots (ordinary/cargo weighted by editable fraction, default 35% ordinary). Every nonstarter chooses independent random X/Y across legal upper, middle, deep and lateral gallery water: reject solid cliff/floor, sprite/drift clearance, decor and other items. The Brasswater nonstarter random sampler likewise covers its complete legal water, excludes the treasure and nearby items, and retains the accessible starter quota. Immediate bank replacements choose independent new locations; ocean nonstarter replacement may change material tier. Geography/cargo stock v6 preserves valid existing active positions, material/stage/counters and earned inventory/coins, fills the newly expanded capacity, and relocates only invalid restored positions. Editor preview uses the same authoritative terrain and random full-water exclusion policy.

R44 restores the exact rich copper R41 Wreckwater magnet atlas wreckwater-magnet-rig-smooth-r41.png (197 original colors), superseding only R42's palette mapping; original Brasswater stays unchanged. The R42 eye cap/housing raster mask, R43 cliff-clipped visible tether, R43 irregular swell and physical cable remain.

Camera optimization uses a sparse 192px spatial grid and camera +52px margin for ocean fauna. Actor-local clocks freeze offscreen, preserving identity/phase on reentry without catch-up or teleport; hidden reef/kelp/vent/sky/boat/wave effects skip work. The sprite pool grows to actual water-site count and updates only visible poses; exact nearby pickup uses conservative broad-phase. Static water remains a single GPU-clipped texture; exact camera-clipped Bresenham raster preserves physical cable/path. Same-art native GT720M diagnostic CPU draw: surface 18.19 to 7.05ms, depth 900 16.44 to 3.71ms, floor 17.41 to 1.81ms. Native R44 actual gameplay 77/77, editor import clean; prior magnet native 39/39 and camera behavior headless 127/127.
