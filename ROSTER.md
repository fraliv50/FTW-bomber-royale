# Battle roster (32 characters)

Generated with the new PixelLab token, 30 generations:

knight, wizard, pirate, ninja, cyborg, alien, ghost, robot, cowboy, samurai,
vampire, zombie, dragon, frog, cat, dino, astronaut, witch, skeleton, mushroom,
penguin, bee, shark, slime, golem, fairy, musketeer, detective, boxer, scientist,
plus the two original Gemini heroes (hero_human, hero_knight).

## Battle mode changes
- Default is **1 human player** (P1). Set opponents with UP/DOWN in Battle Setup.
- Arrow LEFT/RIGHT selects among 10 arenas; C cycles characters; SPACE starts.
- Opponents are AI-controlled (random movement, occasional bombs).
- P1 uses the selected character; opponents use following roster entries.

## Directional roster (correct)
Generated with `/create-character-v3` (true 8-direction rotation, 2 generations
each): **robot_hero, space_pirate, frog_knight**. These have verified front,
left, right and back views and are placed first in character select. The two
original Gemini heroes (hero_human, hero_knight) are also fully directional.

## Cosmetic-only roster
The other 30 sheets came from a generic image generator that ignored the
4-direction layout — they are front-facing pose variations. They remain
selectable as cosmetic variants but lack true side/back views.

The fourth directional character (cyber_witch) could not be generated because
PixelLab's free queue was temporarily unavailable (HTTP 402). Re-run
`tools/gen_directional.py` when generations are available.

## Tests
`test_faithful.gd` — progression, battle restart, mode isolation, combat: PASS.
APK rebuilt; game relaunched.
