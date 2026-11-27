# Pop-culture roster (new key, 26 Nov 2026)

Script: `gen_pop_roster.py`, state in `pop_gen_state.json`, salvage in
`finish_pop.py`. Uses the sequential, checkpointed pipeline from
`gen_famous_roster.py`.

## Generated successfully (two-frame walk cycles)

| Sheet | Reference |
|---|---|
| `elon_musk` | Tech CEO, black shirt |
| `taylor_swift` | Pop star, blonde, red lipstick |
| `dwayne_johnson` | Bald actor/wrestler, black tee |
| `cristiano_ronaldo` | Footballer in kit |

## Partial

| Sheet | State |
|---|---|
| `billie_eilish` | Only stride A completed before the 402; single-frame sheet (stride A repeated across all columns). |

## Not generated

`keanu_reeves`, `streamer`, `superhero`, `cyberpunk_cop`, `idol_singer`, plus
Billie's stride B. The service began returning
`HTTP 402: free generations temporarily unavailable` after 18 generations and
still returned it on a retry probe.

## Balance

Started at 40, used 18, **22 remaining**. Those are held in reserve for the
corrections you'll request after reviewing the roster.

## Verification

- `GeminiArt: loaded 80 hero sheets` (was 75)
- `test_roster.gd` passes for all 15 added fighters
- `FAITHFUL TEST PASSED`
- APK rebuilt
- The 10x8 gallery grid now holds exactly 80 characters with no scrolling.

## Note

These are original stylised pixel-art interpretations, not copied artwork.
Depicting real public figures can still implicate publicity rights in some
jurisdictions — check before commercial release.
