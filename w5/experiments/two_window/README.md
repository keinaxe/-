# W5: offline two-window negative-observation prototype

Scope: response to issue comment `7625063190`. This is **not** a map build, game execution, source of objects, or W5 implementation. Source objects, sufficient isolation and real negative/positive windows remain under independent review. No units or abilities imported and no real damage, W5 or HP windows. The requested `PASS` is strictly an internal model label meaning `NEGATIVE_OBSERVATION`, not proof of no unobserved damage or working gameplay.

## Model and reproduction

`model.py` models single preflight, three declared own refs (opaque identity plus generation), SETUP, WINDOW1, GAP, WINDOW2 and PASS/FAIL/INCOMPLETE/ABORTED. Two windows are consecutive in the same controller/session; there are separate per-role baseline/final HP, changed flags, and per-window event counts. Callback times, samples, events, sources and preflight are externally supplied synthetic inputs, not native observations. Timing thresholds of 3.00–3.25 s are **illustrative model parameters**, not measured WC3 tolerances. The model labels actual damage event or unequal observed real inputs FAIL; missing/invalid/mismatched refs, invalid values/time, overflow or timeout INCOMPLETE. An explicitly delivered event batch represents events accumulated before fail-stop; incomplete overflow takes precedence, while partial data and counters remain. Abort is separate. Cleanup only returns declared owned model identities once after a terminal state; it performs no real action.

For reproducibility, on Python 3.13.18:

```sh
python3 -m unittest discover -s w5/experiments/two_window -p 'test_*.py' -v
```

Result: **92/92** (60 model + 20 evidence-classifier + 9 synthetic bridge + 3 static source checks). Coverage includes two same-session windows and unchanged HP, fractional change, early/in-window/gap event, missing/replaced refs and duplicate identity, timeout/abort, overflow, retry, clocks, idempotent own-only cleanup. Three tests are deliberate limitations: undelivered pre-setup event and unobserved intermediate change can still yield PASS; a falsely declared foreign ref is treated as owned, so actual ownership **must be independently established**. It demonstrates why a software model cannot independently prove those inputs. `float32` test shows that Python values 5000.0 and 5000.000001 collapse to the same synthetic binary32 observation: unchanged sampled values do not rule out a change below observation precision.

Python floats are host double precision; `float32()` is an optional explicit test conversion, not a claim about Warcraft/JASS runtime. Exact input comparisons occur before conversion for output; this avoids the `R2I` truncation identified in control3, but may still miss changes lost before observation. Tolerances, damage event behavior, timers and representable reals in Warcraft 1.26 have **not** been experimentally established. `PASS` does not rule out changes between samples, events before registration, false supplied identities/ownership, or unreported triggers. `preflight=True` is a caller assertion, not verification. A real monitor requires separately audited event hooks, allocation, liveness, deterministic owned-only cleanup and actual clock/watchdog behavior. No such adapter is supplied.

## Isolated JASS sketch

`offline_probe.j` and `offline_driver.j` take synthetic integer identities/generations and synthetic real HP/time values only. They contain no `CreateUnit`, real unit handles, damage, timers, trigger registration, project globals or map entrypoint; `W5O_Driver` is a pure JASS function and **has not been executed**. `W5O_Reset` exists only to let a synthetic test driver run several cases; it is not a permitted in-game restart. Three static Python tests check absence of obvious calls and that real values are compared before integer conversion, not runtime behavior. JASS sketch is intentionally **not feature-equivalent to Python**: no real ref ownership/liveness, event source record/unknown-source classification, independently complete event log, precise status on every invalid condition, nonfinite float validation, actual elapsed-clock verification, native resources or unit cleanup. Its synthetic `W5O_Clean` only flips a flag. Do not integrate or run it as a game test.

The driver is an expected-value sketch (pass two windows; fractional change; early event and idempotent cleanup), not a result. Static compile using a locally built pjass and the 1.26 libraries:

```sh
/tmp/torvin-pjass/pjass /home/user/.cache/w5-private/common.j /home/user/.cache/w5-private/Blizzard.j w5/experiments/two_window/offline_probe.j w5/experiments/two_window/offline_driver.j
```

Result: parse successful **12866 lines total** (2418 common + 10230 Blizzard + 175 probe + 43 driver), exit 0. This validates syntax/type names only, not execution or numerical behavior. pjass executable SHA `d65ab57a6406c5c912744a63e3a3d5f0a814b20893df7d0e27c0852db1462482`; `common.j` SHA `9cb04da1c75dd30025d96fec12b4302c2f6a1f1a8c864b66d6cf52c65ecde924`; `Blizzard.j` SHA `d290865bd673f8394f4e6fb7b4d6720412fed3a447877523cec9e54e65b8e62c`. Repo SHA-256 values:

* `model.py` `1ec7cbe6bf6cd767dd7c958a2eb5b5366dd4289b045774920168bc5db4794326`
* `test_model.py` `eabb32739606b7a2d73a711e8a18a319fd0225d436255a4201c742704649dc58`
* `test_probe_static.py` `d8add28e13206a29e78014560d92757b661f8b80d1effa1ec155419b4b2a30c6`
* `offline_probe.j` `16e2df038b277d6670500e3fc68c5a56e1022fa3f3ba2437bff070f833fb548b`
* `offline_driver.j` `ad3e9133275ae97be6c3d71df3cc1f693ee7778a135f28bfee835388dfe287e3`

Next independently review the object source and protocol; expand only safe offline edge tests, with any JASS/game adapter and in-game validation gated by separate review. Neither a Python PASS nor pjass success authorizes HP windows or the field.

## Additional edge cases

Eight further synthetic checks cover immutable copies of ref mappings/HP snapshots, unknown damage source, late event after terminal failure, nonfinite clock, repeated callback, incomplete second window and cleanup after failed preflight. `damage_event` ignores later events after a terminal failure: observed counts then are intentionally incomplete, not evidence that later events did not occur. The tests verify these explicit limitations; they do not execute JASS or game code.

`test_boundaries.py` SHA `298c0175e44cd5f4864774cf0f8dedb2f7a4f8628d08a34d485278af8d2e9227` adds nine tests of boundary behavior, including synthetic float32 ULP and half-ULP at 5000, model clock edges 3.0/3.25 seconds, missing second window, and 1000 deterministic randomized terminal/cleanup traces (seed 1262026). These are assumptions and host-level model tests, not Warcraft measurements, evidence of real resource destruction, or a statistical estimate of gameplay reliability.

## Malformed input hardening

Nine additional offline tests cover non-boolean preflight/sample-validity, invalid HP/clock, invalid ref generations and malformed event batches. Previously e.g. `math.isfinite(None)` could raise an exception and truthy non-boolean values could be accepted; updated model marks covered malformed values INCOMPLETE and validates a delivered batch before adding event records/counters. Empty list is no event; any non-list is invalid. SHA `test_malformed.py` `4fd81aa65a570e88345076df9d0dacde0a6673c68333085e8c1e5637305d53bb`. This only validates the documented synthetic API, not all adversarial Python inputs or engine callbacks. Batch rejection deliberately does not claim to preserve valid preceding events; incomplete means no usable evidence. JASS sketch has not been changed and does not implement these checks.

## Ref aliasing and bounded state traces

Python equality makes `True == 1` and `1.0 == 1`; consequently a malformed `Ref("hero", True)` or `Ref("hero", 1.0)` could compare equal to the expected generation-1 ref at sample or event input despite being rejected at initial registration. Added the same strict ref validation to registration, samples and event entries; malformed refs now yield INCOMPLETE. This fixes a synthetic identity ambiguity, not real engine handle reuse. `test_invariants.py` SHA `0f18c2e37b8c226247532ff4e24cbf7ecafbf6a4e4313ce3ec8ff88bbd174a90` also tests sub-unit changes for each role in each window and explores a bounded seven-action tree to depth six (137257 prefix nodes, duplicates included) for PASS evidence, terminality and declared-owned cleanup. This is not exhaustive of all time values, inputs or concurrency. The first two runs of the new tree test failed because its synthetic end scheduling never entered the 3.0–3.25 window and therefore visited no PASS; the test schedule was corrected, after which 56/56 passed. JASS is unchanged and does not implement the Python validation.

## Independent synthetic evidence classifier

`evidence_check.py` SHA `d6816c7d9fae55ef6406fa9ea0c18e67720332c291b8fd49184056d5a4fc2cf1`, test SHA `b8ec334727a1e2e7acd6cb14c61b800b84bf31793ab516de13a1112d85aa585c`. This separate offline classifier accepts a synthetic JSON dictionary, not a game log and not the Controller object. Its schema includes explicit `preflight`, `log_complete`, distinct role identity/generation, early/gap/overflow counters, and exactly two windows with bounded time, per-role event counts and before/after valid HP samples with matching identities. It ignores an alleged PASS field and independently returns PASS/FAIL/INCOMPLETE on supplied data. Checked facts contradictory to success stop a PASS; incomplete or overflow remains INCOMPLETE, known damage/HP changes are FAIL when reached in validation. Ordering of checks is deliberate: an earlier missing prerequisite can give INCOMPLETE even if a later part contains a failure, so the single reason is not a complete list of defects.

The classifier requires boolean `preflight` and `log_complete`, but both are **untrusted assertions**: neither a valid schema nor PASS proves ownership, raw event completeness, absence of hidden/pre-registration events, timer quality, or map isolation. An input may omit real events while asserting completeness, and still pass; the test `test_input_cannot_prove_no_hidden_event` shows this limitation. Comparisons occur on parsed host numeric values and the 3.00–3.25 window is illustrative; the classifier is not compatible with or validated against WC3 readout, and cannot substitute for human/engine evidence. The JSON loader rejects duplicate keys and nonfinite JSON constants, and the numeric helper rejects oversized integers rather than crashing. There is no signature or authenticity mechanism. Twenty synthetic tests include contradictory claimed PASS, missing data, ref substitution/alias, short/inconsistent timing, counters, duplicates and explicit unobservability.

## Numeric and mapping failure cases

`test_numeric_contract.py` SHA `397b66e078c351a8943dc88299494d2954bd8345cd4172e6d8d75b8c5285d556` adds seven synthetic tests. Previously `math.isfinite(10**400)` raised `OverflowError`, non-mapping refs or samples could raise `TypeError`, and boolean/fractional config values could be accepted. `finite_number` now detects too-large integers, rejects booleans and non-numeric values; malformed mapping inputs fail INCOMPLETE, and constructor config requires positive finite duration and positive non-bool integer event cap. Invalid timing does not append an event. This is Python input robustness only, not proof of actual engine timing/numeric representation, complete handling of arbitrary custom Python objects, or real resource cleanup. JASS sketch and classifier are unchanged and do not inherit these changes.

The earlier classifier ignored extra top-level `total_events`/`unknown_events` values, so a synthetic document with nonzero total but zero per-role counters could incorrectly produce PASS. The revised schema requires both nonnegative integer fields, gives INCOMPLETE if unknown exceeds total, and FAIL for positive total. A per-window or early/gap positive count also cannot PASS even if the stated total is zero. For already-failing data, the classifier does not reconcile every counter to produce a complete accounting; an incomplete prerequisite may still take precedence. Both counts remain untrusted caller assertions, no source-event log or authenticity mechanism exists, and omitted unreported events cannot be detected.

## Synthetic model → classifier bridge

`simulated_export.py` SHA `968de79f716fbda1f784b3e9b9d4969826a79af49ada02d358ac5104dd57d5e1`, test SHA `5f5aacf3687da4b6875ccdc0f52cc4a05eb65db9e0d485c10add89e585020736`. This **simulation only** helper exports a new dictionary after a completed Python-model PASS, then independently checks it against the classifier; FAIL/INCOMPLETE/ABORTED/GAP are rejected rather than exported as successful evidence. Tests cover altered counters, missing samples, modified HP, invalid time and copy isolation. Output carries `SYNTHETIC_RECONSTRUCTED_REFS_NOT_GAME_EVIDENCE`. It does not read game logs or modify a map.

Crucial limitation: the model stores HP values, not immutable raw sample identity records; exporter reconstructs sample refs using the model current `refs` after the fact. The model is mutable and does not authenticate ownership or source: a test changes `c.refs` after PASS and produces a classifier PASS with a fabricated identity. This is an explicit counterexample, not an expected-safe production workflow. An undelivered event likewise remains invisible. Do not use this bridge as a game evidence exporter or accept its preflight/log-complete assertions as proof; independent recorded identifiers, provenance and engine event instrumentation would require separate design/review.
