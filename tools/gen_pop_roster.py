#!/usr/bin/env python3
"""Ten pop-culture / modern references, two walking poses each (20 gens).

Reuses the sequential, checkpointed PixelLab pipeline. 20 generations are left
in reserve for corrections after review. Output is 192x192 GeminiArt sheets in
assets/generated/directional/ with rows down/right/left/up and stride columns
A,B,A,B.
"""
import os

import gen_famous_roster as gen

gen.STATE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "pop_gen_state.json")
gen.ALREADY_SUBMITTED = {}
gen.CHARS = {
    "elon_musk": "stylized 16-bit pixel art depiction of Elon Musk, dark hair, black shirt, tech CEO, calm expression",
    "taylor_swift": "stylized 16-bit pixel art depiction of Taylor Swift, blonde hair, red lipstick, glamorous pop star stage outfit",
    "dwayne_johnson": "stylized 16-bit pixel art depiction of Dwayne Johnson, bald head, raised eyebrow, muscular build, black t-shirt",
    "cristiano_ronaldo": "stylized 16-bit pixel art depiction of Cristiano Ronaldo, athletic football kit, short dark hair, confident stance",
    "billie_eilish": "stylized 16-bit pixel art depiction of Billie Eilish, short green-tipped blonde hair, oversized baggy streetwear outfit",
    "keanu_reeves": "stylized 16-bit pixel art depiction of Keanu Reeves, dark hair, long black coat, sunglasses, calm demeanour",
    "streamer": "stylized 16-bit pixel art depiction of a modern gaming streamer, hoodie, big headset, RGB glow, holding a controller",
    "superhero": "stylized 16-bit pixel art depiction of a generic modern masked superhero, cape, spandex suit, bold emblem, heroic pose",
    "cyberpunk_cop": "stylized 16-bit pixel art depiction of a futuristic cyberpunk police officer, neon-trimmed armour, badge, visor",
    "idol_singer": "stylized 16-bit pixel art depiction of a modern pop idol singer, colourful stage outfit, headset microphone, energetic pose",
}

if __name__ == "__main__":
    gen.main()
