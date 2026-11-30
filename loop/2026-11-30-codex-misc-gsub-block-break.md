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

Merged main **9d1c0f32** (#409 included) and rebuilt with pinned Mere 9dec2ff6, mgz 661a01d8, ordinary O2. Reference:
clean ruby 4.0.10 via `tools/ref_ruby.sh`. Native candidate SHA-256:
`6d7191fb2f3cf013816f5f885ae40b77eef550663b5106138866adee3f9c86d2`. All runtime input hashes are checked before and
after validation; evaluator runs leave `MERE_RUBY_VM` unset.

- `sh run_corpus.sh --both`: **1040/1040 PASS**, index on/off.
- `MERE_RUBY_VM=1 sh run_corpus.sh --both`: **1040/1040 PASS**, index on/off.
- `MERE_RUBY_VM=1 sh tools/iseq/vm_corpus.sh -j 2`: **1040 on the VM, 0 fallback, 0 FAIL**.
- All source gates pass, including `strbuf_region_check.py`, GC roots, duplicate/dead definitions, method writes, ivar
  door, names/namespaces/lengths, regexp captures and bracket depth. Packed GC mark checks pass under O2 and ASan/UBSan.
  `record_hygiene` and staged/unstaged whitespace checks pass.
- The same original `ruby/test_m17n.rb` selection was rerun against current main and the integrated candidate: **6 tests, 15 assertions, 0 failures/errors/skips**, on all five reference/main/candidate sides.

`bench/string_substitution_blocks.rb normal 10000 --seed=1` and `large 20 --seed=1` were remeasured on current main and
the integrated candidate. The latter repeatedly substitutes a 40,000-character string. Each engine uses
`MERE_RUBY_GC_TIGHT=1`, fixed seed 1, three alternating main/candidate pairs. Instructions are medians; RSS is the
maximum of three runs in MiB.

| Workload | Engine | Instructions, main → candidate | Change | Max RSS, main → candidate |
|---|---|---:|---:|---:|
| normal | evaluator | 1,623,498,312 → 1,623,759,299 | +0.016% | 89.797 → 89.750 |
| normal | VM | 1,498,291,870 → 1,498,324,473 | +0.002% | 90.672 → 90.734 |
| large | evaluator | 16,159,970,130 → 16,175,191,517 | +0.094% | 107.922 → 107.266 |
| large | VM | 15,459,646,944 → 15,469,089,158 | +0.061% | 107.797 → 108.547 |

No collector or arena-policy changes are included. The earlier standard-corpus preflight failure was inherited from the
pre-#409 base; the current integrated head passes that gate and all three sweeps above. Local validation is complete;
exact-head re-review and hosted CI remain, with no queue exception or merge-hold waiver claimed.
