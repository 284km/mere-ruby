# Preserve insertion-time Hash digests through derived operations

Derived Hash operations carry each entry's insertion-time native digest instead of reconstructing it from a key that may
already have changed. Preserve metadata through select/filter/reject, their mutating variants, compact/compact!,
transform_values/transform_values!, and merge/update. Native values_at uses the correct mutable bucket or ordinary
immutable-key index while preserving default-method dispatch.

Snapshots are matched by original entry position, including repeated insertion of the same key object and value under
different historical digests. Digests and flags are native data in temporary regions; no Ruby roots or collector/arena
policies are added. A derived singleton keeps #383's lazy representation. Incoming merge keys use their current digest;
the receiver's existing entries keep their saved digests.

The review Major is fixed: when the last mutable key is filtered out, a non-small immutable result now seeds its
ordinary index instead of returning with the index dropped. Small immutable results still allocate no per-entry digest
rows. Corpus 1163 adds select/compact lookup checks after removing the sole mutable entry.

Corpus **1163** covers mutated Array/String-subclass keys, historical duplicate entries, callbacks that mutate keys and
collect garbage, compare_by_identity, freeze/promotion, incoming-key mutation after merge!, self-merge iteration guards
and overridden []/default. Main fails the new semantics; both candidate engines match ruby, index on/off, including GC
stress. Existing fixtures 288, 493, 515, 819 and 1139 and integration controls 477/1120 remain matching.

The old fixture assumed srand controlled CRuby's small-Hash digest hints. A reference-only reproduction found different
outputs across 76 independent ruby 4.0.10 processes with seed 1. The revised mutation cases force ST-table storage
before mutation, as existing corpus 1139 does; singleton metadata remains covered by restoring the key's original digest
before lookup. This removes the known oracle nondeterminism. The review's initial failing pair was not retained, so this
does not conclusively explain that particular observation. The revised fixture additionally passes **64/64** independent
candidate executions (two engines × index on/off × 16 repetitions), with GC_TIGHT=1, GC_STRESS=1 and seed 1, against one
retained clean reference oracle.

Unchanged CRuby `ruby/test_hash.rb`, 20 targeted selectors combined in one file invocation per side: **38 tests, 266
assertions, 0 failures/errors/skips** on reference, main evaluator/VM and candidate evaluator/VM. This includes identity
and no-rehash variants of filtering, compact, transform_values, merge, values_at and rehash.

Validation uses current main **9d1c0f32**, clean ruby 4.0.10 through `tools/ref_ruby.sh`, Mere 9dec2ff6, mgz 661a01d8,
ordinary O2. Candidate binary SHA-256: `2adb31b6a3187616dbd09498579a7561e9ee1652df5db8325bd8ad53cfe3d5fb`. Runtime
inputs are checked before/after validation; evaluator runs leave MERE_RUBY_VM unset.

- `sh run_corpus.sh --both`: **1040/1040 PASS**, index on/off.
- `MERE_RUBY_VM=1 sh run_corpus.sh --both`: **1040/1040 PASS**, index on/off.
- `MERE_RUBY_VM=1 sh tools/iseq/vm_corpus.sh -j 2`: **1040 on the VM, 0 fallback, 0 FAIL**.
- All source gates pass: StrBuf regions, GC roots, duplicate/dead definitions, method writes, ivar door,
names/namespaces/lengths, regexp captures and bracket depth. Packed GC mark checks pass under O2 and ASan/UBSan;
record_hygiene and whitespace checks pass. Main's former inherited StrBuf preflight failure is resolved by integrating
current main.

Native costs use `MERE_RUBY_GC_TIGHT=1 --seed=1`, three alternating main/candidate pairs per engine. Instructions are
medians; RSS is the maximum of three, MiB. Small workloads use 2,000 operations; large_filter selects 1,000 of 2,000
Array keys three times. #383 controls use 10,000 small creates/dups. Immutable lookup workloads create 4,000/16,000
Integer entries plus one mutable entry, remove the latter with select/compact, then perform 5,000 lookups. The following
table includes all 180 samples.

| Workload | Engine | Instructions, main → candidate | Change | Max RSS, main → candidate |
|---|---|---:|---:|---:|
| symbol_filter | evaluator | 1,228,535,629 → 1,231,741,152 | +0.261% | 81.875 → 81.859 |
| symbol_filter | VM | 1,261,026,652 → 1,262,323,369 | +0.103% | 82.141 → 82.094 |
| mutable_filter | evaluator | 1,348,886,538 → 1,347,805,906 | -0.080% | 91.812 → 91.797 |
| mutable_filter | VM | 1,390,729,675 → 1,391,162,739 | +0.031% | 92.078 → 92.062 |
| mutable_keep | evaluator | 1,350,214,296 → 1,376,367,440 | +1.937% | 91.562 → 93.078 |
| mutable_keep | VM | 1,401,406,718 → 1,426,021,587 | +1.756% | 91.688 → 92.672 |
| mutable_tv | evaluator | 1,306,788,241 → 1,369,236,848 | +4.779% | 89.750 → 90.641 |
| mutable_tv | VM | 1,374,341,860 → 1,436,650,704 | +4.534% | 90.016 → 90.656 |
| symbol_merge | evaluator | 1,178,141,603 → 1,177,762,087 | -0.032% | 83.062 → 83.125 |
| symbol_merge | VM | 1,262,368,608 → 1,261,717,323 | -0.052% | 83.094 → 83.203 |
| mutable_merge | evaluator | 1,347,097,741 → 1,322,429,724 | -1.831% | 91.750 → 90.656 |
| mutable_merge | VM | 1,448,863,919 → 1,420,875,933 | -1.932% | 92.031 → 90.750 |
| mutable_update | evaluator | 1,327,693,058 → 1,377,466,320 | +3.749% | 93.766 → 94.625 |
| mutable_update | VM | 1,440,504,969 → 1,486,189,971 | +3.171% | 93.766 → 94.484 |
| large_filter | evaluator | 1,193,087,641 → 1,183,508,682 | -0.803% | 85.375 → 85.359 |
| large_filter | VM | 1,206,101,232 → 1,197,364,650 | -0.724% | 85.828 → 85.719 |
| immutable_select_4k | evaluator | 1,257,842,663 → 1,259,166,179 | +0.105% | 84.641 → 85.656 |
| immutable_select_4k | VM | 1,283,008,478 → 1,284,243,366 | +0.096% | 85.500 → 86.906 |
| immutable_compact_4k | evaluator | 1,174,371,571 → 1,179,409,732 | +0.429% | 84.547 → 84.656 |
| immutable_compact_4k | VM | 1,195,329,384 → 1,196,978,743 | +0.138% | 85.047 → 84.953 |
| immutable_select_16k | evaluator | 1,714,670,339 → 1,719,250,274 | +0.267% | 91.719 → 91.688 |
| immutable_select_16k | VM | 1,778,010,255 → 1,786,237,073 | +0.463% | 94.844 → 95.312 |
| immutable_compact_16k | evaluator | 1,383,778,170 → 1,391,991,152 | +0.594% | 91.688 → 91.766 |
| immutable_compact_16k | VM | 1,438,534,460 → 1,445,294,106 | +0.470% | 93.672 → 94.766 |
| small_create | evaluator | 1,357,726,679 → 1,360,267,446 | +0.187% | 98.156 → 98.156 |
| small_create | VM | 1,390,022,377 → 1,395,323,988 | +0.381% | 99.578 → 99.547 |
| small_dup | evaluator | 1,559,761,407 → 1,560,167,248 | +0.026% | 97.906 → 98.172 |
| small_dup | VM | 1,585,885,736 → 1,586,236,711 | +0.022% | 99.016 → 99.016 |
| small_symbol_dup | evaluator | 1,262,718,025 → 1,261,992,446 | -0.057% | 84.000 → 84.000 |
| small_symbol_dup | VM | 1,293,530,066 → 1,294,565,042 | +0.080% | 83.469 → 83.453 |

The small create/dup controls retain #383's cheap path. Mutating transforms and merge! retain historical metadata across callbacks and their cost is shown above; no unchanged-cost or peak-RSS reduction claim is made for those paths.

A separate 90-sample review check compares three sealed binaries: current main, the pre-fix integrated candidate, and
this fix, using the same new benchmark driver, GC_TIGHT=1, seed 1, three alternating rounds. Times below measure only
the 5,000 lookup loop, in seconds; whole-process instruction and peak-RSS samples are retained with the other costs.
Index-off is the linear-lookup control.

| Workload | Engine | Index | Lookup median, main / pre-fix / fixed |
|---|---|---|---:|
| immutable_select_4k | evaluator | on | 0.008648 / 0.221491 / 0.008188 |
| immutable_select_4k | VM | on | 0.008923 / 0.218249 / 0.008618 |
| immutable_compact_4k | evaluator | on | 0.008304 / 0.227672 / 0.008787 |
| immutable_compact_4k | VM | on | 0.009196 / 0.217165 / 0.008700 |
| immutable_select_16k | evaluator | on | 0.009495 / 0.790266 / 0.008642 |
| immutable_select_16k | VM | on | 0.009506 / 0.801522 / 0.008490 |
| immutable_compact_16k | evaluator | on | 0.008522 / 0.790434 / 0.008941 |
| immutable_compact_16k | VM | on | 0.009105 / 0.812297 / 0.008693 |
| immutable_select_4k | evaluator | off | 0.227550 / 0.215149 / 0.219019 |
| immutable_select_4k | VM | off | 0.223763 / 0.214740 / 0.217092 |

Local validation is complete. Exact-head review and hosted CI remain; no merge-hold waiver is claimed.
