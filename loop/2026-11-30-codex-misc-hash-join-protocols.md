# Honor Hash conversion hooks in Array joins

Array joins now ask Hash elements for `to_str`, then `to_ary`, before falling back to `to_s`. Hash-subclass and
singleton overrides participate in both the top-level string preflight and the actual join. Match Ruby's repeated
conversion calls, private methods, native aliases, missing-method decline, TypeErrors for incorrect conversion results,
and recursive conversion guards. Error messages use ordinary class names, including subclass results and singleton
receivers.

The existing Hash inspection/fallback and encoding behavior from #395 is preserved. Ordinary untagged Hash receivers use
a protocol cache keyed by method generation with two integer slots and an integer tag lookup; they do not build an
hng_key for each element. The cache is invalidated when methods change, including a callback defining a new conversion
during the join, and unrelated classes' aliases do not disable it. It retains no anonymous owner or Ruby object.

Corpus **1164** covers string/array precedence, nil/wrong returns, private/singleton/native-alias methods,
respond_to?/respond_to_missing?/method_missing, recursion, nested arrays, encoding, class-level hook addition/removal
and callback redefinition. It matches ruby on both engines, including GC stress. Existing join controls 976 and 1009
match on both main and the candidate.

Original CRuby `ruby/test_array.rb`, unchanged: test_join, test_join2, test_join_recheck_elements_type,
test_join_recheck_array_length, including inherited Array-subclass cases: **8 tests, 88 assertions, 0
failures/errors/skips** on reference, current main evaluator/VM and candidate evaluator/VM.

Validation uses main **9d1c0f32**, clean ruby 4.0.10 through `tools/ref_ruby.sh`, pinned Mere 9dec2ff6 and mgz 661a01d8,
ordinary O2. Candidate SHA-256: `2f9c210d9c667b1bfed40b797834533a0c526a2d2586d653ace9c6ccf271d1d3`. Runtime input hashes
are verified before and after runs; evaluator runs leave `MERE_RUBY_VM` unset.

- `sh run_corpus.sh --both`: **1040/1040 PASS**, index on/off.
- `MERE_RUBY_VM=1 sh run_corpus.sh --both`: **1040/1040 PASS**, index on/off.
- `MERE_RUBY_VM=1 sh tools/iseq/vm_corpus.sh -j 2`: **1040 on the VM, 0 fallback, 0 FAIL**.
- All source gates pass: StrBuf region ownership, GC roots, duplicate/dead definitions, method writes, ivar door,
  names/namespaces/lengths, regexp captures, bracket depth. Packed GC mark checks pass under O2 and ASan/UBSan;
  record_hygiene and staged/unstaged whitespace checks pass.

`bench/hash_join_conversions.rb MODE 10000 --seed=1` versus the same mode with count 0, on the same pinned binaries.
Each engine uses `MERE_RUBY_GC_TIGHT=1` and three alternating main/candidate pairs. Per-call instructions are `(median
I(10000) - median I(0)) / 10000`, including loop dispatch; RSS is the maximum of the three count-10000 runs, in MiB.
These measurements include the loop and use the workload committed in this PR.

| Workload | Engine | Instructions/call, main → candidate | Change | Max RSS, main → candidate |
|---|---|---:|---:|---:|
| plain | evaluator | 46,342.6 → 46,768.1 | +0.918% | 84.922 → 84.906 |
| plain_alias | evaluator | 46,301.3 → 46,483.6 | +0.394% | 84.875 → 84.906 |
| subclass | evaluator | 59,525.3 → 88,281.3 | +48.309% | 84.422 → 84.391 |
| string | evaluator | 28,230.1 → 28,173.0 | -0.202% | 82.125 → 82.156 |
| plain | VM | 48,233.3 → 48,744.8 | +1.061% | 84.891 → 84.906 |
| plain_alias | VM | 48,337.6 → 48,795.2 | +0.947% | 84.891 → 84.953 |
| subclass | VM | 62,465.4 → 91,523.7 | +46.519% | 85.531 → 85.500 |
| string | VM | 29,891.2 → 30,269.7 | +1.266% | 82.094 → 82.156 |

The subclass workload deliberately defines to_str and to_s with the same output: main skips the required to_str calls,
while the candidate performs Ruby's preflight and actual conversion. Its extra dispatch cost is reported rather than
treated as an equivalent path without conversion overrides. plain_alias defines a native alias only on an unrelated Hash
subclass; ordinary Hash joins stay on their ordinary path. No collector or arena-policy changes are included.

Local validation is complete; exact-head review and hosted CI remain. No runner-queue exception or merge-hold waiver is claimed.
