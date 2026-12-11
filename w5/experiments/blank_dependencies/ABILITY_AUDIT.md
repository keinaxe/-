# HT07 ability links — offline inspection only

The previous question on whether a deliberately stripped test derivative is acceptable remains unanswered. This read-only audit does not choose an option and imports nothing.

Input: user-project Torvin QA base `/home/user/w5-private-qa/torvin-qa-base.w3x` SHA `f6fb1b594f1642b8318b199f92b9f367470ea279d3f94ca38542ffd7610dc0ad`. Extracted ability modifications `war3map.w3a` SHA `5b4ed4ae950ff40a96e9cdc86f9e8ea871a4aac3eb7f3bbb748d3a65a76d3cd2`, import manifest `war3map.imp` SHA `fed3001965197d3f6be64c771969b711063ec141e977915bc095c0ba0dc7afc5`; source JASS SHA `57330f4cd310e5363391c38bf3193f6c18d42525b6853187b41896ca4aa20efe`. Files stored privately in `/home/user/qa-maps/w5/blank-dependency-source/`, not shipped to GitHub. `inspect_abilities.py` has exact SHA guard and parses v2 extended ability fields (level and data column), bounded counts, checks file exhaustion and target uniqueness. It reads 99 modified standard entries and 596 custom entries, consumes 1,258,280/1,258,280 bytes. Unit and ability parser suites 10/10 synthetic tests; no independent validation against another parser, no game test. Local full output `abilities-private.json` SHA `a5c74f78ca923151d64059bea1f673f776e7e9e90a3cfacb9e500fadbe4b5d6b`.

| HT07 `uhab` | decoded base | modified fields | explicit level count | explicit icon |
|---|---|---:|---:|---|
| TRQ1 | ANcl | 259 | 20 | BTNTrQ0 |
| TRW1 | ANcl | 259 | 20 | BTNTrW0 |
| TLE1 | ANcl | 259 | 20 | BTNTalisE |
| BYAT | Aamk | 158 | 30 | not explicitly modified in this record |
| TRR1 | ANcl | 150 | 10 | BTNTrR |

JASS plain-text search of the QA base found `TRQ1` 9, `TRW1` 11, `TLE1` 3, `BYAT` 0, `TRR1` 6 lines. Example references associate TRQ1 with turret rank, TRW1 with grenade rank and TRR1 with airstrike; `TLE1` appears in a Talissra-labeled block. These are textual references, not full dependency/call graphs, activation evidence or tests of any hero. A zero text count does not mean no runtime/object dependency.

The input import manifest v1 has 314 entries and parses to its exact length; it explicitly lists both enabled and disabled variants of those four icon basenames. Presence in a manifest does not independently establish file contents, licensing, required uses, nested references or closure. Some names are shared with pre-existing hero content: do not load/test older heroes or blindly transfer all five abilities, icons, triggers, or the entire object data as a way to satisfy a minimal isolated control. Extracted object modifications do not reveal all stock inherited properties or code reached through engine order dispatch.

No gameplay, object mutation, map rebuild or imported files occurred in this audit. Do not classify W5 as working; no positive damage or W5 permitted. Decision on test-only source/derivative still belongs with the main agent; a documented derivative is not the project hero.
