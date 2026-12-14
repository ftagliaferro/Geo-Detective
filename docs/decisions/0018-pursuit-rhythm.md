# ADR-0018: Pursuit — length, rhythm and variety

- **Status:** Superseded by ADR-0019 — 2026-12-13 (accepted 2026-12-07, revised ADR-0017)

## Context
Re-checking ADR-0017 as a player, measured with bots and the real timings (countdown, flights, set pieces):
- **Cases were far too short:** 16–78 s, against the 2–4 minutes agreed with the owner.
- **Playing well made the game shorter.** Catching up with the thief jumped straight to the arrest, so a fast player finished case 2 in 16 s. Skill should buy points and drama, not less game.
- **Every round was the same** (photo, info, flag, landmark), the complaint ("todo se repite") that started the rebuild. Simply adding rounds would have brought it back.
- The old game's action chases (rooftops, car, boat; ADR-0012) were no longer used.
- Small things: no keyboard on PC, no sound switch once the header hides during a chase, half-empty results cards on PC.

## Decision
1. **Longer cases built from beats, not just rounds.** Rounds per case: `7 + int((case − 1) × 0.6)` (7 → 15). The case's own cities stay in order (first and last included); pool cities are slotted in between. About 1.6–2.5 minutes answering at 5 s, longer for slower players. Daily case: 11 rounds.
2. **Rhythm:** a sighting at ¼ of the route, an **action chase** at ½, another sighting at ¾, then the arrest. The action chase reuses the rooftop / car / boat chases (boat in water cities): win → 25 closer, +400, one more trait; lose → 10 further (never an instant loss), the case goes on. Endless: a sighting or an action chase every 4 cities, alternating.
3. **Catching up no longer ends the case.** The thief sees you and bolts: +250, one more trait if any is left, distance back to 25. A lightning player now catches up about 8 times per case and always outscores a slower one.
4. **Two kinds of rounds.** Every third round is an **intercepted message**: the city's three text clues, hardest first, one every 2.5 s, then the flag. The thief is 20 % slower meanwhile (reading takes time).
5. **Gang twists** (campaign, from case 4, every other round): Blue Harbour sails (a camera round shows "by sea" instead of the flag), Zero Signal jams messages (every third word blacked out for 2 s), the Glass Serpent does both.
6. **The thief talks:** every third city, if far away or very close, one of their taunts from the story appears under the road for three seconds.
7. **Difficulty re-tuned for the longer cases:** speed 1.3 / 1.5 / 1.7 in cases 1–3, then `2.2 + 0.14 × (case − 1)`.
8. **PC and comfort:** keys 1–4 pick a destination (1–6 a suspect), Esc or P pauses; number badges on PC; sound switch in the pause menu; results cards sized to their content, plus perfect answers and catch-ups.

## Verification
- `tests/pursuit_tests.gd`: route shape (case cities in order, no repeats, rounds per case), beats (2 sightings + 1 action chase, nothing after the last city), round mix and twists, catching up keeps the case going and always pays, action chase effects, case length, and the difficulty curve: a fast player wins all 15 with three stars; an average one wins 13 and loses the last two; a slow one wins the start and loses cases 7–15.
- `tests/pursuit_flows.gd`: every case through the UI, including message rounds, the action chase, keys and the pause sound switch, on PC, phone and landscape.
