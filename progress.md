# Progress

## 2026-11-14
- Phase 0 complete (docs, ADRs, skills installed).
- GDD v0.1 drafted (docs/design/GDD.md); ADR-0005 accepted.
- Vertical slice done: case 1 playable on the web, 29 GDScript + 5 Python tests, CI deploy to Pages.
- Core twist implemented (ADR-0006): globe pin-drop, evidence, corkboard, chase. 38 GDScript + 5 Python tests.
- Full campaign: 15 cases, 32 suspects, 39 cities with tiered clues, progression/save, flight animation, portraits. 83 GDScript + 6 Python tests.
- Onboarding & globe aids (ADR-0008): labels, analyst shortlist, next-step box, how-to, split notebook. 153 tests.
- UI redesign, local contact source, routes 4-11 cities (ADR-0009). 188 tests.
- Fugitive mode (ADR-0010) with 5 escapes, AI inspector, escape chase; UI smoke test in CI. 236 tests.

## 2026-11-17
- Phone layout (ADR-0013), iPhone scrolling fix, guided tutorial and plain-language help (ADR-0014).

## 2026-11-25
- Depth update (ADR-0015): city maps, choose what to investigate, events, reacting thief, gang tricks, 8 gadgets, recover/rescue/split objectives, combined clues, story. 15,923 logic checks; UI flows 7,151 / 8,864 / 8,864; tutorial 223 ×3; city maps 58,550.

## 2026-12-02
- PC layout fits 1280x720 with no scrolling (ADR-0016): redesigned city, briefing, cases, help, travel, notebook; FitBox safety net; new tests/pc_fit.gd (real rendering, in CI).

## 2026-12-07
- New core "Persecución" (ADR-0017): real-time pursuit with clue cards (pixelated photo, language/currency, flag, landmark), combos, sightings and a line-up arrest; daily case, endless, collection; new home. Logic 744 checks; UI flows 277 / 215 / 215 (PC, phone, landscape).
