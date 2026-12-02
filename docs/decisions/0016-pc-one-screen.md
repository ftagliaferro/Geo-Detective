# ADR-0016: PC layout — every screen fits the window, no scrolling

- **Status:** Accepted — 2026-12-02

## Context
Feedback after the depth update: "on PC it doesn't all show together, you have to scroll, and the scroll doesn't work. Make everything fit one screen without scrolling."

The PC layout is a 1280×720 logical canvas (`canvas_items`, `expand`): a wider window only adds width and a taller one only adds height, so **720 px of height is the hard limit**. Measured at that size, almost every screen was taller: the case list needed 1,414 px, *How to play* 1,067, the briefing 892–1,241, travel up to 1,295, the board 884, the city 739–1,976 depending on the stop, the notebook up to 1,596. Long pages either sat in scroll containers or simply ran off the bottom of the window (the city screen had no scroll container at all on PC, hence "the scroll doesn't work").

Why the tests had not caught it:
- On PC, `ui_flows.gd` only scanned for missing text; the "fits the screen" check existed for phones only.
- Headless Godot opens a **square** window (1280×1280), so the desktop runs had far more height than any real PC window.
- Headless Godot also measures text **about twice as tall** as a real renderer (dummy font metrics): 32 vs 21 px per line for 16 px text. A fit check in headless mode is meaningless for heights.

## Decision
1. **Redesign the PC screens for 1280×720.** Phones are untouched (every change is behind `not compact`).
   - *City:* two full-height columns. Left: compact banner, lead strip, intercepted message, next step, the map (takes the rest) and the main buttons. Right (≈47% of the width): the four places as compact rows (the long description became a hover tooltip; the CCTV photo sits beside its caption). In a recover finale the right column holds the six hideouts and the places that can still tell more.
   - *Briefing:* one card, two columns: the case (title, crime, mission, gang file) and the gear with Back / Accept.
   - *Cases:* one column per gang, all 15 cases on one screen.
   - *How to play:* intro + guided-case button in one row, the six cards in a 3×2 grid.
   - *Travel:* destination line and Back / Fly under the globe; the side panel only holds what the player knows.
   - *Notebook:* "Where?" shows the clues found here and in the previous city in full; older ones (they already led somewhere) are summed up as the route. "Who?" keeps every clue.
   - Tighter window chrome (margins, header, ad bar).
2. **A safety net: `ui/fit_box.gd`.** Each PC page and the overlay layer live in a `FitBox` container. If its content still needs more room than the window has (a long translation, an extreme case), it scales the content down uniformly instead of letting it overflow. It is stable by construction: it measures after the layout has settled (never inside the layout pass, where wrapped text would make it oscillate), only shrinks for a given page and window size, and starts over on resize. Scroll containers are gone from the PC layout.
3. **First-time tips point at what they explain** (gear picker, lead strip, trail meter, split note, sea-leg note), so the bubble sits beside it instead of over the main button.

## Verification
- `tests/pc_fit.gd` drives the game into 127 kinds of screens and overlays (menu, cases, help, every briefing in both languages, city screens at the start / fully investigated / deep in long cases with every strip, overlays, events, travel, notebook, board, chases, results, split, recover, rescue, every escape) in a **1280×720** viewport and asserts: nothing outside the window, nothing that needs scrolling, and the safety shrink never below 85%. It must run with real text rendering: CI runs it under `xvfb` with OpenGL. Result: 254 checks, 0 failed; the most extreme screen (the board late in case 1) shows at 92%, almost everything at 100%.
- `tests/ui_flows.gd` (PC) now runs in a 1280×720 viewport and checks every screen of every case and escape the same way (the scale part only when run with real rendering).
- `tests/tutorial_flow.gd` (PC) runs in a 1280×720 viewport.
- Visual review of both screenshot tours at 1280×720, 1536×700 (a wide browser window) and 1280×1000.

## Consequences
- New PC screens must fit 1280×720 (`pc_fit.gd` fails otherwise); FitBox keeps the game usable if something slips, but the 85% floor makes that visible in CI.
- Phones keep their scrolling single-column layout (ADR-0013).
