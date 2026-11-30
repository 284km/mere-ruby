# Avoid per-character fallback Strings during replacement transcoding

When `undef: :replace` is selected, emit the replacement bytes directly. The old path built a Ruby String for every
unrepresentable character before discovering that no fallback was needed. Ruby 4.0.10 also ignores `fallback` in
replacement mode; this fixes the default-replacement path that incorrectly called Hash/Proc/object fallbacks. Fallback
behavior without `undef: :replace` is preserved.

Corpus **1162** covers default/explicit replacement, nil/missing/callable fallbacks, ignored raising fallbacks,
fallback-mode controls, ASCII/Latin/binary conversions, newline handling, `encode!`, and repeated conversions across GC.
It matches ruby on both engines, including GC stress; existing fixtures 336, 349, 391 and 416 match on main and the
candidate.

Original CRuby file comparison: unchanged `ruby/test_transcode.rb`, 14 relevant
replacement/fallback/error/argument/newline/XML tests: **14 tests, 172 assertions, 0 failures/errors/skips** on ruby,
main evaluator/VM, and candidate evaluator/VM.

Validation uses clean ruby 4.0.10 via `tools/ref_ruby.sh`, base `08a452eb`, and candidate binary SHA-256 `37360d20c7dc12d28047978b45c7fc333ec716396bf9f4e68a53a685a496f27f`. Evaluator runs leave `MERE_RUBY_VM` unset.

- `sh run_corpus.sh --both`: attempted; exits 1 before corpus comparisons at the inherited StrBuf gate failure in `read_path_whole` / `read_path_at`. The same gate fails on the base. This is **not** recorded as a passing sweep.
- `MERE_RUBY_VM=1 sh tools/iseq/vm_corpus.sh -j 2`: **1040/1040 on the VM, 0 fallback, 0 FAIL**, including the new fixture.
- Source checks: gc_roots, dup_defs, dead_defs, meth_writes, iv_door, name_spec, rx_caps, ns_names, name_len,
  bracket_depth, packed GC mark checks (O2 and ASan/UBSan), record_hygiene, and staged/unstaged whitespace checks pass.
  `strbuf_region_check.py` fails identically on main and the candidate; no allowlist or suppression was added. See the
  existing [main gate report](https://github.com/284km/mere-ruby/pull/373#issuecomment-7239786026).

Native measurements below use `MERE_RUBY_GC_TIGHT=1 --seed=1`, three alternating main/candidate pairs per engine.
Instructions are the median; peak RSS is the maximum of the three runs, in MiB. These are measurements of the same
pinned binaries, not independent ordinary runs.

| Workload | Engine | Instructions, main → candidate | Change | Max RSS, main → candidate |
|---|---|---:|---:|---:|
| calls20 | evaluator | 5,468,260,903 → 3,311,583,443 | -39.440% | 172.609 → 105.938 |
| calls20 | VM | 5,161,156,193 → 3,314,487,930 | -35.780% | 158.656 → 106.812 |
| calls200 | evaluator | 42,899,745,923 → 24,075,768,809 | -43.879% | 162.562 → 117.375 |
| calls200 | VM | 42,387,985,925 → 24,079,711,672 | -43.192% | 169.938 → 118.234 |

Reproduce with `bench/encoding_replacement.rb 20 50000 --seed=1` and `200 50000 --seed=1`: each call replaces 50,000
unrepresentable characters. Under tight GC the current baseline plateaus over this range; these results demonstrate
eliminated transient allocations and lower peak RSS, not an unbounded 2.5 MB/call leak. No GC/arena policy change is
included.

Implementation and focused/VM checks are complete. The PR remains draft while the standard corpus preflight is blocked by main's inherited gate failure.
