# Task Plan — Geo Detective (working title)

## Goal
Ship v1.1: 15 cases, ES/EN, PC + Android + Web (itch.io), then iOS; ads + remove-ads IAP.

## Phases
- [x] 0. Kickoff: scope, engine, originality policy, repo docs
- [x] 1. Game Design Document (core loop, clue system, difficulty curve, story)
- [x] 2. Vertical slice: case 1 playable (logic + tests + placeholder UI + CI deploy)
- [~] 3. Content pipeline: Python validator ✓, 42-city world pool ✓, street photo tool ✓ (photos pending)
- [~] 4. Art & audio: 3D neon globe ✓, arcade chase ✓, corkboard ✓; music & final art pending
- [x] 5. Full v1 content: 15 cases, rank progression, save system, ES/EN (ADR-0007)
- [ ] 6. Monetization: AdMob banner + "Remove ads" IAP (Android first)
- [~] 7. Builds & CI: Web ✓ (GitHub Pages), Windows ✓ (zip from CI, ADR-0020); Linux, Android, iOS via GitHub Actions macOS pending
- [ ] 8. Store release: privacy policy, store listings, age rating
- [ ] 9. Python port (desktop/web demo)

## Done extra
- [x] Fugitive mode (ADR-0010): 5 escapes vs AI inspector, escape chase, UI smoke test in CI
- [x] Core twist (ADR-0006): pin-drop globe, forensic evidence, corkboard, arcade chase
- [x] Phone layout (ADR-0013), iPhone scrolling fix, guided tutorial (ADR-0014)
- [x] Depth update (ADR-0015): city maps, choose what to investigate, surprise events, thief reactions, gang tricks, gear, recover/rescue/split objectives, combined clues, story
- [x] PC: every screen fits the window without scrolling (ADR-0016)
- [x] New core "Persecución" (ADR-0017/0018) — rejected by the owner and removed (ADR-0019)
- [x] Investigation core (ADR-0019): the suspect's room, witness + objection, departures board + almanac
- [x] Finishing update (ADR-0020): CCTV magnifier, daily case, endless run, collection, fugitive on the evidence engine, WebGL notice, Windows build
- [x] Room scenes (ADR-0021): five places where the thief slept, new illustrations with names, four ways to read the hidden message
- [x] Varied sources (ADR-0022): three witnesses, three ways to get the next city's picture, three money trails, rotating city by city
- [ ] Points 8 and 10 of the "monotony" review: their content was never written down in the repo; ask the owner what they were
- [ ] Clean up dead code from the old globe-pin travel (`_wire_pin`, pin strings) once nothing references it

## Open questions
- Final game title

