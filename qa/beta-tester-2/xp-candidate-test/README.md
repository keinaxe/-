# XP candidate — beta tester 2

This checkpoint records beta tester 2's real in-game test of the separate XP candidate `Torvin-P5-QA-XP-v0.2-QA1-16b4e0bf.w3x`. The candidate was launched from `Maps/QA` by its exact `-loadfile` path; its SHA-256 was verified before and after the run. The baseline remained in `Maps/B2/current.w3x` and was not overwritten.

- `report.md` — findings, comparison, and limitations.
- `runtime-identity.txt` — paths, hashes, game process argument, and isolation notes.
- `beta2-xp-control-report.md` — prior baseline control with Brum.
- `evidence/` — candidate screenshots plus selected baseline frames; `SHA256SUMS.txt` records the published file hashes.

**Result is limited:** the candidate showed Brum still at level 1 after the first wave (82/200 XP, 620 gold) and later level 1 at 191/200 XP by the wave 3 pause. The first-wave capture was not continuously time-synchronized with the baseline, and the hero fought; XP sources, kill credit, and exact formula were not isolated. Do not treat this as a full formula verification. Items v24, sound, VFX, abilities, and LAN were not tested here.
