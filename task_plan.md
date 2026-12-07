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
- [ ] 7. Builds & CI: Web (itch.io), Windows/Linux, Android; iOS via GitHub Actions macOS
- [ ] 8. Store release: privacy policy, store listings, age rating
- [ ] 9. Python port (desktop/web demo)

## Done extra
- [x] Fugitive mode (ADR-0010): 5 escapes vs AI inspector, escape chase, UI smoke test in CI
- [x] Core twist (ADR-0006): pin-drop globe, forensic evidence, corkboard, arcade chase
- [x] Phone layout (ADR-0013), iPhone scrolling fix, guided tutorial (ADR-0014)
- [x] Depth update (ADR-0015): city maps, choose what to investigate, surprise events, thief reactions, gang tricks, gear, recover/rescue/split objectives, combined clues, story
- [x] PC: every screen fits the window without scrolling (ADR-0016)
- [x] New core "Persecución" (ADR-0017): real-time chase, clue cards, combos, line-up arrest, daily case, endless, collection
- [ ] Fugitive mode on the pursuit engine; then remove the old detective code
- [ ] Later (not in ADR-0015): points 8 and 10 of the "monotony" review

## Open questions
- Final game title

