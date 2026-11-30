# Preserve insertion-time Hash digests through derived operations

Derived Hash operations now carry each entry's insertion-time native digest instead of reconstructing it from a key that
may already have changed. Preserve metadata through select/filter/reject, their mutating variants, compact/compact!,
transform_values/transform_values!, and merge/update. Native `values_at` uses the correct mutable bucket or ordinary
immutable-key index while preserving default-method dispatch.

Snapshots are matched by original entry position, so the same key object and value can occupy multiple historical
digests. Digests and mutable-bucket flags are native data in temporary regions; no Ruby roots or collector/arena
policies are added. A derived singleton retains the lazy one-digest representation from #383. Incoming merge keys are
inserted with their current digest, while the receiver's existing entries keep their saved digests.

Corpus **1163** covers mutated Array/String-subclass keys, identical key/value pairs under multiple historical digests,
mutation and GC inside callbacks, compare_by_identity, freeze/promotion, incoming-key mutation after merge!, self-merge
iteration guards, and overridden []/default. It matches ruby on both engines with index on/off and GC stress. Existing
digest/default/fstring fixtures 288, 493, 515, 819 and 1139 match on both revisions. Integration controls 477 and 1120
also match on both engines, index on/off; the final VM sweep preserves both rbconfig probes.

Unchanged CRuby `ruby/test_hash.rb`: 20 targeted selectors, **38 tests, 266 assertions, 0 failures/errors/skips** on
ruby, main evaluator/VM, and candidate evaluator/VM (100 individual selector runs). Coverage includes delete_if,
keep_if, compact, values_at, rehash, reject/select and identity variants, mutating forms, merge and identity variants,
transform_values and identity variants, and the no-rehash copy/selection checks.

Validation uses clean ruby 4.0.10 via `tools/ref_ruby.sh`, base `08a452eb`, candidate binary SHA-256 `1719b9a3bfa20fd96a1573a089bd81944753ddd533806e8d014a65ab0e7f64ed`. Evaluator runs leave `MERE_RUBY_VM` unset.

- `sh run_corpus.sh --both` and `MERE_RUBY_VM=1 sh run_corpus.sh --both`: both attempted, both exit 1 at main's inherited StrBuf preflight (`read_path_whole` / `read_path_at`), before program comparisons. Neither is recorded as PASS.
- `MERE_RUBY_VM=1 sh tools/iseq/vm_corpus.sh -j 2`: **1040/1040 on the VM, 0 fallback, 0 FAIL**.
- GC-root, duplicate/dead-definition, method-write, ivar-door, name/namespace/length, regexp-capture, bracket-depth,
  packed GC mark checks (O2 and ASan/UBSan), record_hygiene, and staged/unstaged whitespace checks pass.
  `strbuf_region_check.py` fails identically on main and the candidate. No allowlist or suppression was added; see the
  existing [main gate report](https://github.com/284km/mere-ruby/pull/373#issuecomment-7239786026).

Native costs use `MERE_RUBY_GC_TIGHT=1 --seed=1`, three alternating main/candidate pairs per engine. Instructions are
medians; RSS is the maximum of three, in MiB. `bench/hash_entry_transforms.rb` uses 2,000 operations per small workload;
`large_filter` selects 1,000 of 2,000 Array keys three times. The #383 controls use `bench/hash_entry_digests.rb` with
10,000 small creates/dups.

| Workload | Engine | Instructions, main → candidate | Change | Max RSS, main → candidate |
|---|---|---:|---:|---:|
| symbol_filter | evaluator | 1,228,773,892 → 1,227,450,209 | -0.108% | 81.875 → 81.703 |
| symbol_filter | VM | 1,257,583,363 → 1,258,736,316 | +0.092% | 83.188 → 82.984 |
| mutable_filter | evaluator | 1,347,084,290 → 1,342,627,071 | -0.331% | 91.672 → 91.641 |
| mutable_filter | VM | 1,379,303,683 → 1,379,226,269 | -0.006% | 93.422 → 93.312 |
| mutable_keep | evaluator | 1,348,565,042 → 1,369,610,218 | +1.561% | 91.500 → 92.609 |
| mutable_keep | VM | 1,399,279,357 → 1,419,349,218 | +1.434% | 93.109 → 93.953 |
| mutable_tv | evaluator | 1,302,243,122 → 1,362,665,853 | +4.640% | 89.844 → 90.375 |
| mutable_tv | VM | 1,372,442,225 → 1,431,116,031 | +4.275% | 91.500 → 91.844 |
| symbol_merge | evaluator | 1,173,389,600 → 1,174,449,974 | +0.090% | 83.016 → 82.844 |
| symbol_merge | VM | 1,254,407,213 → 1,254,324,040 | -0.007% | 84.219 → 83.875 |
| mutable_merge | evaluator | 1,346,233,425 → 1,318,251,338 | -2.079% | 91.703 → 90.453 |
| mutable_merge | VM | 1,444,251,675 → 1,413,949,102 | -2.098% | 92.781 → 91.312 |
| mutable_update | evaluator | 1,324,270,223 → 1,372,545,630 | +3.645% | 93.578 → 94.484 |
| mutable_update | VM | 1,433,023,007 → 1,481,051,700 | +3.352% | 94.656 → 95.344 |
| large_filter | evaluator | 1,187,724,953 → 1,179,700,270 | -0.676% | 85.562 → 85.234 |
| large_filter | VM | 1,200,734,936 → 1,191,179,285 | -0.796% | 85.797 → 85.359 |
| small_create | evaluator | 1,357,219,916 → 1,354,350,636 | -0.211% | 98.016 → 98.109 |
| small_create | VM | 1,388,125,760 → 1,388,496,869 | +0.027% | 99.375 → 99.406 |
| small_dup | evaluator | 1,559,959,596 → 1,558,016,480 | -0.125% | 98.172 → 98.031 |
| small_dup | VM | 1,586,615,728 → 1,585,687,104 | -0.059% | 99.109 → 99.078 |
| small_symbol_dup | evaluator | 1,256,955,741 → 1,260,664,596 | +0.295% | 84.094 → 83.891 |
| small_symbol_dup | VM | 1,295,867,915 → 1,294,449,150 | -0.109% | 83.609 → 83.250 |

Small mutable-key create/dup and Symbol-key controls retain #383's cheap path. Mutating value transforms and updates pay
for retaining historical entry metadata across callbacks: about 4.3–4.6% for transform_values! and 3.4–3.7% for merge!,
with peaks under 1 MiB above the matched baseline for those two workloads. Copying mutable-key merges and large
selection are slightly cheaper.

Implementation and focused/VM checks are complete. Draft is retained while main's standard corpus preflight remains blocked.
