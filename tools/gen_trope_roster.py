#!/usr/bin/env python3
"""Generate seven modern video-game character TROPES with the remaining balance.

Reuses the sequential, checkpointed pipeline from gen_famous_roster.py but with
a different roster and state file. Each archetype gets two walking poses (14
generations total, exactly the remaining trial balance).

These are original, generic archetypes - not depictions of any specific
copyrighted game character.
"""
import os

import gen_famous_roster as gen

gen.STATE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "trope_gen_state.json")
gen.ALREADY_SUBMITTED = {}
gen.CHARS = {
    "netrunner": "stylized 16-bit pixel art depiction of a cyberpunk netrunner hacker, dark hooded jacket, glowing green visor, neon cables, techy gloves",
    "royale_soldier": "stylized 16-bit pixel art depiction of a battle royale soldier, tactical helmet, camouflage armour, backpack and parachute pack",
    "space_marine": "stylized 16-bit pixel art depiction of a sci-fi space marine, chunky power armour, glowing blue visor, futuristic rifle",
    "survivor": "stylized 16-bit pixel art depiction of a post-apocalyptic survival crafter, goggles, makeshift backpack, patched jacket, holding a wrench",
    "esports_pro": "stylized 16-bit pixel art depiction of a modern esports competitor, team jersey, big gaming headset, controller in hand, confident stance",
    "cyber_samurai": "stylized 16-bit pixel art depiction of a cyberpunk samurai, neon-lit armour, katana, red visor, dark jacket",
    "moba_mage": "stylized 16-bit pixel art depiction of a mobile fantasy MOBA mage, pointed hat, ornate robes, glowing magic staff",
}

if __name__ == "__main__":
    gen.main()
