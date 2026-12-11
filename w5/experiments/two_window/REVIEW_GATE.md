# Independent review gate — two-window W5 control

Status: offline design/fixtures only; not a release or permission to run in game.

| Gate | Evidence currently available | Missing before a real control |
|---|---|---|
| Object provenance | Static audit of QA-base fields and dependencies | Independent decision on source, authorized transfer and inherited behavior; no HT07/target imports yet |
| Isolation | Read-only scout and partial visuals on separately copied blank map | Independently reviewed spatial/runtime preflight, scan coverage and behavior during both windows; partial views and earlier zero scans are not proof |
| Event completeness | Synthetic counters and caller-supplied labels | Real event registration/lifetime, independently verifiable completeness and attribution, including unknown/null sources and targets |
| Clock | Synthetic 3–3.25 s and gap 0.25 s | Measured Warcraft 1.26 clock, resolution, boundaries and timeout policy; host float test is not engine behavior |
| Health | Sampled Python/JASS values and simple equality | Actual engine precision, intermediate deltas and death/removal/replacement semantics; identical endpoints do not prove no changes |
| Identity and ownership | Synthetic ids/generations; mutable model | Review actual handle lifetime/reuse, resource ownership and cleanup without affecting unrelated units |
| Implementation | 117 host tests; pjass parses offline JASS | Driver not executed; JASS is not equivalent to Python; no validated adapter, event hookup or verified cleanup |
| Result interpretation | PASS means synthetic NEGATIVE_OBSERVATION on supplied inputs | Cannot infer no hidden events or W5 correctness; user-requested gameplay requires separate authorization and evidence |

The earlier explicit block on importing targets and starting real HP windows remains until the main agent independently reviews and authorizes those steps. Other already authorized work continues. Do not publish private object data or alter original maps. This document records review questions, not a design decision or authorization.
