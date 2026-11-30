# Return block escape values from String substitution

A `break 9` from a String substitution block now returns `9`, rather than inserting it into a partial result such as
`"a9c"`. Preserve the escape flow before conversion, frozen/modified-string checks, writeback, and match publication.
Lambda-local `break` and `return` still supply replacement values.

Corpus **1161** covers `sub`, `sub!`, `gsub`, `gsub!`, direct/send calls, nil and object escape values, lambdas,
return/throw/raise, string mutation/freezing, and retained values across GC. It matches ruby on both engines, including
GC stress. Existing fixtures 291, 745, 954 and 1068 also match on main and the candidate.

Original CRuby file comparison: unchanged `ruby/test_m17n.rb`, selectors `test_gsub`, `test_sub`, `test_sub2`,
`test_sub3`, `test_scan`, `test_dup_scan`: **6 tests, 15 assertions, 0 failures/errors/skips** on ruby, main
evaluator/VM, and candidate evaluator/VM. Loading `ruby/test_string.rb` was also attempted, but the reference lacks its
real `-test-/string` extension; that attempt is not counted as a pass, and no stub or test edit was used.

Validation uses clean ruby 4.0.10 via `tools/ref_ruby.sh`, base `08a452eb`, and candidate binary SHA-256 `a2dac4f3a98fbc4a3bda7bbb700fee2a8303b9d45e4fee31662724b898c5a8de`. Evaluator runs leave `MERE_RUBY_VM` unset.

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
| normal | evaluator | 1,624,693,621 → 1,630,924,439 | +0.384% | 89.906 → 89.891 |
| normal | VM | 1,499,892,528 → 1,500,328,930 | +0.029% | 90.984 → 90.922 |
| large | evaluator | 16,189,678,595 → 16,197,780,617 | +0.050% | 107.312 → 107.422 |
| large | VM | 15,435,912,425 → 15,441,681,450 | +0.037% | 107.781 → 107.828 |

Reproduce with `bench/string_substitution_blocks.rb normal 10000 --seed=1` and `large 20 --seed=1`; the latter
repeatedly substitutes a 40,000-character string. The large-run peak increase is 112 KiB on the evaluator and 48 KiB on
the VM (about 0.1%); normal-run peaks are slightly lower. No GC/arena policy change is included.

Implementation and focused/VM checks are complete. The PR remains draft while the standard corpus preflight is blocked by main's inherited gate failure.
