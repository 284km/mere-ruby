# Use binary delimiter constants in the Psych scanner

## Completed full-fixture measurement on b5c4249a

Full-fixture tight-GC measurement, 2026-12-01: main `b5c4249a` versus candidate `dcc5dc2f`. The candidate merges that main commit with a merge commit; the merge was pushed normally, without rebasing or force-pushing. This measurement does not depend on a pending Rails-2 memory fix.

All **12 runs complete**, exit 0, and match Ruby 4.0.10's full-fixture output/checksums. The input contains the original **65,536 citations records**, rendered before measurement from the committed Rails fixture. Both engines use **`MERE_RUBY_GC_TIGHT=1`, seed 1**, and the same ordinary O2 compiler/dependency pins (Mere `9dec2ff6`, mgz `661a01d8`). Evaluator runs leave `MERE_RUBY_VM` unset; VM runs set it to 1.

**Measurement scope:** these resource results apply to main `b5c4249a`, candidate runtime `dcc5dc2f`, and Mere `9dec2ff6`. The CI workflow at reviewed record head `8b2bd7cd` defaults to Mere `72bb0d09`. The recorded results do not establish memory acceptance for that compiler or for a newer main integration. This review follow-up performs no new native/resource measurement; the recorded VM footprint regression remains open.

Per engine, the serial order is **main, candidate, main, candidate, main, candidate**. The timeout is **7,200 seconds per run** on both revisions; no run reaches it. No other heavy workload was launched alongside this comparison. No Rails cold run or whole unit suite was launched.

Every entry below is the **median of three completed per-process measurements** from `/usr/bin/time -l`. Wall time, instructions, peak memory footprint, and maximum RSS cover startup, load, and validation; fixture rendering is excluded. The footprint column uses the tool's **`peak memory footprint`** counter. The RSS column uses its separate **`maximum resident set size`** counter. Neither is an instantaneous RSS sample.

| Engine | Revision | Wall seconds | Retired instructions | Peak footprint MiB | Peak RSS MiB |
|---|---|---:|---:|---:|---:|
| evaluator | main `b5c4249a` | 1,106.30 | 10,362,425,220,987 | 695.845 | 705.328 |
| evaluator | candidate `dcc5dc2f` | 1,087.81 | 9,561,045,674,103 | 694.610 | 704.094 |
| VM | main `b5c4249a` | 1,106.68 | 9,709,083,065,956 | 755.720 | 765.625 |
| VM | candidate `dcc5dc2f` | 1,123.78 | 10,112,917,288,746 | 802.939 | 741.641 |

**Assessment: the VM candidate is worse on median peak footprint by 47.219 MiB (+6.248%).** Evaluator median peak footprint decreases 1.234 MiB (-0.177%). VM median peak RSS decreases 23.984 MiB (-3.133%), so that RSS decrease does not remove the footprint regression. VM wall time increases 1.545% and retired instructions increase 4.159%; evaluator wall time decreases 1.671% and instructions decrease 7.734%.

**I do not currently have a validated scanner-only fix that removes the VM footprint increase while retaining this optimization.** The parser already clears its source/window/token references after parsing, and the private-tree/cache experiments previously reported in PR #413 did not establish a fix on both engines. Those experiments are not part of this patch. The increase remains in this candidate; no GC/arena-policy change was added. **The PR remains draft.** This table supplies the requested full-fixture evidence; it is not a no-increase acceptance claim.

Observed process peaks vary substantially. The three footprint peaks are retained here as well as in the raw record:

| Engine | Revision | Three peak-footprint samples MiB |
|---|---|---|
| evaluator | main | 680.111, 736.204, 695.845 |
| evaluator | candidate | 694.610, 705.673, 684.048 |
| VM | main | 755.720, 668.032, 883.126 |
| VM | candidate | 802.939, 668.907, 803.814 |

Historical **8,192-record** tight-GC results, main `9d1c0f32` versus the original scanner candidate, seed 1, three alternating pairs per engine: instructions are medians; peak RSS is the **maximum of three**. Wall times and the distinct `peak memory footprint` counter were not retained in that saved record, so they are not reconstructed or substituted with load-time diagnostics from another revision.

| Engine | Retired instructions, main → candidate | Maximum peak RSS MiB, main → candidate |
|---|---:|---:|
| evaluator | 242,322,504,117 → 197,931,258,642 | 223.469 → 229.719 |
| VM | 242,385,293,780 → 198,038,674,584 | 227.781 → 224.578 |

The historical 8,192-record evaluator RSS increase is 6.250 MiB; VM RSS decreases 3.203 MiB. These older scaled figures do not replace the full-fixture comparison above.

The integration's scanner corpus case `1160` matches Ruby 4.0.10 on main/candidate and evaluator/VM (four comparisons). The runner also completed its 128-record check with 12 serial samples across both revisions and engines before the full measurement. Binary, parser-source, embedded-source, fixture, benchmark, and compiler hashes were verified after measurement. The raw record includes all 12 stdout/resource reports and recomputable medians: [measurement JSON](../bench/psych_citations_b5c4249a.json).

Reproduce using `bench/psych_citations_measure.py` with `--main MAIN_TREE --candidate CANDIDATE_TREE --input FULL_INPUT.yml --reference-output REFERENCE.stdout --output NEW_RESULTS_DIR --count 65536 --seed 1 --timeout 7200`. Prepare the fixture and reference output using `bench/psych_citations.rb` under the pinned reference Ruby before starting the runner. Both trees must have ordinary O2 builds. Platform: macOS 26.7.3 arm64, Apple clang 21.0.0.

## Historical diagnostics and validation

The following record predates the completed b5c4249a comparison above. Its baseline,
measurement limits, and acceptance status are historical.

Use frozen binary delimiter constants when searching Psych's binary source windows. The old UTF-8 delimiter made
String#index repeatedly check encoding compatibility across windows up to 64 KiB long. This preserves parser locations,
scalar resolution, AST and visitor behavior. The embedded Psych source is regenerated; no GC/arena policy changes are
included.

**Draft: the no-peak-RSS-increase requirement is not met yet.** Current-main instruction counts and load times improve,
but current measured RSS increases are retained below. GC/arena work belongs to Rails-2 and requires coordination
through the owner; this PR does not modify those paths.

Initial macOS sample on base 1cfbafed found enc_all7 under enc_pair_guard / enc_compat2_k during scanner searches. On
8,192 citations, parsing took 17.38 s and tree conversion 2.74 s on evaluator (VM: 17.00 s / 2.73 s). Separate
scalar-resolution and direct Hash/String-building controls rule those out as the dominant parser cost. All final matched
measurements below use main **9d1c0f32**, ordinary O2, pinned Mere 9dec2ff6 and mgz 661a01d8. These are macOS
measurements, not Linux results.

The benchmark commits the exact Rails 8.1.4.1 citations ERB fixture, revision 3f290b759c8e2ffe7c257951b1255740751355e4.
It renders all **65,536 records** under the reference outside the counted process and verifies every loaded row. Scaled
1,024/8,192-record inputs are identified separately. No full unit-test or Rails component suite was run.

Corpus **1160** covers event locations, UTF-8/CRLF, comments/tabs, properties/flow syntax, reused Parser state,
scanner-window boundaries and citations. Eleven relevant fixtures match on both engines and both revisions (44
comparisons); the new cases also match clean ruby 4.0.10 through `tools/ref_ruby.sh`.

Five unchanged CRuby files, reference versus main evaluator/VM and candidate evaluator/VM (25 individual file runs, each file run separately):

| File | Tests | Assertions | Failures/errors/skips |
|---|---:|---:|---|
| psych/test_parser.rb | 38 | 69 | 0/0/0 |
| psych/test_encoding.rb | 23 | 59 | 0/0/0 |
| psych/test_alias_and_anchor.rb | 6 | 36 | 0/0/0 |
| psych/test_tree_builder.rb | 6 | 48 | 0/0/0 |
| psych/test_psych.rb | 62 | 94 | 0/0/0 |

Candidate binary SHA-256 `3f3cdd2d50dc5a24708073a3a531db96cf205eebb81fb3e0b9ae4749d3c9bedd`; source/dependency hashes are verified before and after validation. Evaluator runs leave MERE_RUBY_VM unset.

- `sh run_corpus.sh --both`: **1040/1040 PASS**, index on/off.
- `MERE_RUBY_VM=1 sh run_corpus.sh --both`: **1040/1040 PASS**, index on/off.
- `MERE_RUBY_VM=1 sh tools/iseq/vm_corpus.sh -j 2`: **1040 on the VM, 0 fallback, 0 FAIL**.
- Source gates pass: StrBuf regions, GC roots, duplicate/dead definitions, method writes, ivar door,
names/namespaces/lengths, regexp captures and bracket depth. Packed GC mark checks pass under O2 and ASan/UBSan;
record_hygiene and whitespace checks pass. Integrating current main resolved its former StrBuf preflight failure.

Native costs: **MERE_RUBY_GC_TIGHT=1, --seed=1**, three alternating main/candidate pairs per workload and engine, 36
samples. Instructions/load time are medians; RSS is the maximum of three, MiB. unsafe_load uses 8,192 records;
scalar/build use 1,024.

| Workload | Engine | Instructions, main → candidate | Change | Max RSS MiB, main → candidate |
|---|---|---:|---:|---:|
| unsafe_load | evaluator | 242,322,504,117 → 197,931,258,642 | -18.319% | 223.469 → 229.719 |
| unsafe_load | VM | 242,385,293,780 → 198,038,674,584 | -18.296% | 227.781 → 224.578 |
| scalar | evaluator | 2,696,209,910 → 2,696,342,265 | +0.005% | 103.297 → 103.422 |
| scalar | VM | 2,715,752,851 → 2,714,110,689 | -0.060% | 104.266 → 104.219 |
| build | evaluator | 1,668,387,365 → 1,670,369,036 | +0.119% | 103.375 → 103.375 |
| build | VM | 1,693,092,645 → 1,693,455,905 | +0.021% | 104.266 → 104.266 |

The full original 65,536-record fixture, ordinary GC, seed 1, one diagnostic pair per engine, unchanged 2 GiB / 600 s
bounds. Every run completes with the reference checksum. These ordinary-GC runs are speed diagnostics, not tight-GC
peak-RSS acceptance.

| Engine | Load seconds, main → candidate | Instructions, main → candidate | Max RSS MiB, main → candidate |
|---|---:|---:|---:|
| evaluator | 160.357 → 137.245 | 1,920,989,053,819 → 1,558,960,886,433 | 948.703 → 1030.109 |
| VM | 160.985 → 135.136 | 1,921,399,208,048 → 1,560,360,227,193 | 877.688 → 1116.766 |

The 8,192-record tight-GC evaluator maximum is about 6.25 MiB higher; the VM maximum is lower. Full-fixture ordinary-GC
RSS is higher on both engines in this current-main diagnostic. Ordinary same-binary peaks vary, so one pair cannot
establish the magnitude, but it does not establish the requested memory acceptance either.

The earlier full-fixture tight-GC comparison (base 08a452eb, same parser change, seed 1) reaches the original 600 s
bound on both main and candidate. Candidate/main observed peaks are 289,648 / 322,752 KiB before timeout; neither run
completes its checksum or instruction report, so neither is a full-fixture memory pass. Bounds are not raised and
incomplete runs are not counted as passing.

Functional validation is complete; memory acceptance, exact-head review and hosted CI remain. Reproduce with
`bench/psych_citations.rb unsafe_load INPUT.yml 8192 --seed=1`, or count 65536 for the original fixture; prepare inputs
under ruby 4.0.10 using the benchmark's prepare mode.
