# Magnetic Harbor - source credits for resource icons

Icons made by Lorc, Delapouite, and Guard13007, from [Game-icons.net](https://game-icons.net), used under [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Include these credits and license links in distributed builds.

| Output | Original | Artist |
|---|---|---|
| rusty_nails.png | [nails](https://game-icons.net/1x1/lorc/nails.html) (pinned [SVG](https://github.com/game-icons/icons/blob/82d948812bfe3f269ef8f731dcdb07b08160edc4/lorc/nails.svg)) | Lorc |
| torn_boot.png | [rubber-boot](https://game-icons.net/1x1/delapouite/rubber-boot.html) (pinned [SVG](https://github.com/game-icons/icons/blob/82d948812bfe3f269ef8f731dcdb07b08160edc4/delapouite/rubber-boot.svg)) | Delapouite |
| crushed_can.png | [soda-can](https://game-icons.net/1x1/guard13007/soda-can.html) (pinned [SVG](https://github.com/game-icons/icons/blob/82d948812bfe3f269ef8f731dcdb07b08160edc4/guard13007/soda-can.svg)) | Guard13007 |
| bent_fork.png | [fork-knife-spoon](https://game-icons.net/1x1/delapouite/fork-knife-spoon.html) (pinned [SVG](https://github.com/game-icons/icons/blob/82d948812bfe3f269ef8f731dcdb07b08160edc4/delapouite/fork-knife-spoon.svg)) | Delapouite |
| tangled_wire.png | [wire-coil](https://game-icons.net/1x1/delapouite/wire-coil.html) (pinned [SVG](https://github.com/game-icons/icons/blob/82d948812bfe3f269ef8f731dcdb07b08160edc4/delapouite/wire-coil.svg)) | Delapouite |
| bottle_shard.png | [broken-bottle](https://game-icons.net/1x1/lorc/broken-bottle.html) (pinned [SVG](https://github.com/game-icons/icons/blob/82d948812bfe3f269ef8f731dcdb07b08160edc4/lorc/broken-bottle.svg)) | Lorc |

Adaptations: the black square backgrounds were removed; originals were rasterized, given a harbor-specific pixel palette, directional shading and worn edges. The fork was isolated from the cutlery set; the can was dented, and the bottle broken down to a fragment. These derivatives are made available under the same CC BY 3.0 license. See GAME-ICONS-NOTICE.txt for repository credits.

The density-upgrade icon spawn.svg is the separate [Phosphor sparkle](https://github.com/phosphor-icons/core/blob/2b75f3ad12b420c9504ef05df8d2564a28f8500e/assets/duotone/sparkle-duotone.svg), 48px recolor of the original duotone form. Phosphor Icons, MIT; include LICENSE-Phosphor.txt with releases.

Gameplay atlas adaptation: the six same licensed silhouettes are fitted to the original in-water size and mapped to four local material palettes by depth. All magnet, fish and other unrelated atlas cells are unchanged.


## Tidebook art revision
The six current salvage PNGs and their underwater atlas cells are original, hand-authored game-specific pixel artwork generated from tools/tidebook_scrap.py and tools/scrap_art.py. They replace the earlier adapted icons above; those attribution records are preserved as project history. No new third-party source was added.

## Tidepool material-art revision
The same six original game-specific assets were redrawn directly at the 32px material grid. They now depict worn physical salvage (bent iron nails, torn leather work boot, ribbed dented tin, bent fork, insulated wire coil and broken bottle), sharing one source across dock, native loose underwater sprites and attached finds. The prior asset attributions remain historical credit; no new third-party artwork was introduced.

## Selected material revision #04
Rusty nails use the exact selected #04 artwork from the project's generated 15-style comparison, alpha-isolated and embedded as a reproducible original tile in tools/tidebook_scrap.py. Other five tiles use hand-authored matching material shading. Rebuild all six dock portraits and four depth bands of both underwater atlases with python tools/scrap_art.py; no external source is fetched. Previous notices remain intact.

## Directional depth revision
Existing selected #04 and material sprites retain their exact silhouette and alpha footprint. A restrained directional shade/rim pass adds perceived volume; native underwater depth palettes are regenerated from the same masters. No new sources.


## Volumetric salvage revision
All 16 current ordinary salvage and cargo sprites were replaced with original generated 3D-style object artwork, cut and resized to the existing 32px game tiles. The same master shapes feed inventory, orders, underwater depth atlases and carried finds; old item IDs and gameplay parameters remain unchanged. The ground contact tables are regenerated from the actual new alpha footprints. Earlier credits above remain historical. No new third-party source was used.
