# Round-4 review fixes

Source: `REVIEW.md` (34 findings). Both user-reported issues verified fixed,
then the following were applied:

## P0
- Final boss now accepts damage (`hurt_player` allows `final_boss` state)
- Arcade stage timer no longer runs during the final boss fight
- Hostile boss laser/flame blasts now actually damage players
- Boss HP bar reads `boss_system.hp_ratio()` (was frozen at 100%)
- Per-boss HP scaling from `FaithfulData.BOSSES` (`hp_scale`)
- Boss sections have no crystal — bosses are mandatory gates
- Boss defeat defers the stage rebuild to the next frame (no stale-bomb corruption)

## P1
- Bomb placement works while moving
- Blasts damage for their full 0.42s lifetime (not just on creation)
- Mount speed uses the correct `speed_multiplier` key
- Jump teleport cancels the in-flight move (no snap-back)
- Battle timeout resolves a winner / draw
- Touch controls feed P1 in battle; ACT works
- Other battle players no longer steal P1's mount (they get a stat boost)
- Implemented Kick, Detonator (E key), Tribomb; excluded EGG from random drops;
  timed Skate/Sandal speed; Disease minimum-fire and location-swap effects

## Tests
`test_faithful.gd` now covers progression to final boss, battle restart, mode
isolation, enemy contact, hostile blast damage, and bomb-while-moving — all PASS.
