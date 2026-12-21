# ADR-0022: The witness, the picture and the money trail change from city to city

- **Status:** Accepted — 2026-12-21
- **Builds on:** ADR-0019 (witness), ADR-0020 (magnifier), ADR-0021 (room scenes).

## Context
After ADR-0021 the room changed from city to city, but the other three places did not. Every city still had the same café waiter, the same camera photo swept with the magnifier and the same exchange office with a timed "sort the receipts" game. The owner chose "Variar el resto" when this was offered as the next step.

## Decision
Each of the three sources gets three settings. The setting decides who you meet or where the evidence comes from, how it is drawn, and how you play it. What the source *says* is not touched: the evidence planner, the clues and their fairness rules are the same as before.

| Source | Setting (map name) | How it is played |
|---|---|---|
| Witness | **Café** — the waiter | Face to face, two of three questions (as before). |
| | **Taxi rank** — a taxi driver | A chat on your phone: your question on the right, the answer on the left; the cash they left on the seat arrives as a photo. Two questions. |
| | **Newsstand** — a wary seller | Before the questions, read her mood ("rubs her fingers, eyeing your wallet") and pick one of three ways to talk to her. The right one earns a **third question**; a wrong one only loses that chance. One try, before the first question. |
| Picture of the next city | **Main avenue** — CCTV | The magnifier over the blurred photo (ADR-0020). |
| | **Metro station** — a damaged camera | The photo arrives cut in nine scrambled pieces. Tap two pieces to swap them. At least five swaps are needed; solving it in the fewest swaps plus one saves 1 h. |
| | **Post office** — the suspect's postcard | Six postcards face down, stamps showing. The suspect mailed theirs from this country: find the stamp with its flag and turn the card over; its front is the photo. Decoy stamps are flags that look alike (same layout, shared colours), never the next country's. Right first time saves 1 h. |
| Money trail | **Exchange office** | Sort four movements from earliest to latest. **The clock is gone** (player feedback: no speed); no mistakes saves 1 h. |
| | **Pawnshop** | The ticket has a number; find the tag with it on a shelf of eight drawn objects. Decoy tags are look-alike numbers (digits swapped, one off). Right first time saves 1 h. |
| | **Parcel office** | The parcel was forwarded two or three times: drag each label off. The original at the bottom says what was really in it (the clue). The forwarding labels show P.O. boxes and depots, never cities, so they cannot be mistaken for a destination clue. |

Rules (deterministic, no random generator, so the daily case is the same for everyone and the evidence plan is unchanged):
- The first city of case 1 keeps the classic settings (café, avenue, exchange office): the tutorial is written for them.
- A trail city never repeats the previous city's setting for the same source.
- Off the trail and in the final city, the settings are fixed per city.
- The kiosk seller's mood is fixed per city and stop.

What the player sees:
- The city map, the row of each place and the card title follow the setting ("Post office · The suspect's postcard · WHERE DID THEY GO?").
- Each witness has a drawn scene behind them (`game/assets/sources/witness_*.svg`), and a look that fits the role: the waiter, the driver in a cap, the seller with long hair.
- The pawnshop shelf is a drawing too (`game/assets/sources/pawn.svg`); the tags are drawn on top by code.

None of the new games has a clock.

## Code
- `core/evidence.gd`: `SOURCE_STYLES`, `styles_for`, `styles_off`, `MOODS`, `mood_for`.
- `core/case_state.gd`: the styles are stored with each leg's evidence plan; `source_style(spot)`, `witness_mood()`, `approach(mood)`; a right approach adds one to `questions_left()`.
- `ui/source_games.gd` (new): `Tiles`, `Postcards`, `PawnShelf`, `Courier`. Each emits `solved(bonus)` and `changed`, and has `debug_solve()` for the tests.
- `ui/clue_reveal.gd`: hosts the new games as variants; the exchange office sort has no clock.
- `ui/witness.gd`: the scene banner, the taxi chat and the kiosk approach.
- `ui/main.gd`: place names, labels and descriptions follow the setting; it picks the game from the setting and passes the postcards' flags and the parcel's labels.

## Tests
- `evidence_tests.gd`:
  - `test_source_styles_vary`: valid styles, never the same style twice in a row, case 1 starts classic, every style shows up, off-trail styles are stable.
  - `test_kiosk_approach`: only at a kiosk, only after sitting down, the right mood earns a question, and there is one try.
- `tests/source_gestures.gd` (new, in CI, desktop and phone) plays every setting through the real UI with input events:
  - tiles: tap to pick, tap again to drop, two taps swap; the fewest swaps earns the bonus;
  - postcards: a wrong stamp is crossed out and named; the right stamp is this country's flag and never the next country's;
  - pawnshop: a wrong tag, then the right item;
  - parcel: a short drag does not peel, and peeling every label shows the original;
  - money trail: no clock, and sorting without mistakes earns the bonus;
  - witnesses: taxi chat bubbles, and kiosk approach first, then a third question.
- `ui_flows.gd` approaches every kiosk witness (right and wrong in turn) and checks that every game was played in all three layouts.
- `city_map_check.gd` now checks the longest name each place can have.
- `tests/source_tour.gd` (new): screenshots of every setting — fresh, half done and done.
