# Avoid fallback character Strings during replacement transcoding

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

Merged main **9d1c0f32** (#409 included) and rebuilt with pinned Mere 9dec2ff6, mgz 661a01d8, ordinary O2. Reference:
clean ruby 4.0.10 via `tools/ref_ruby.sh`. Candidate SHA-256:
`b103b76138012473e1d14800048366b52d01adbc572a7f95a9a5f5cbe64113d6`. Runtime input hashes are checked before and after
validation; evaluator runs leave `MERE_RUBY_VM` unset.

- `sh run_corpus.sh --both`: **1040/1040 PASS**, index on/off.
- `MERE_RUBY_VM=1 sh run_corpus.sh --both`: **1040/1040 PASS**, index on/off.
- `MERE_RUBY_VM=1 sh tools/iseq/vm_corpus.sh -j 2`: **1040 on the VM, 0 fallback, 0 FAIL**.
- All source gates pass, including StrBuf region ownership, GC roots, duplicate/dead definitions, method writes, ivar
  door, names/namespaces/lengths, regexp captures and bracket depth. Packed GC mark checks pass under O2 and ASan/UBSan;
  record_hygiene and staged/unstaged whitespace checks pass.
- Unchanged `ruby/test_transcode.rb`, the 14 relevant replacement/fallback/error/argument/newline/XML tests: **14 tests,
  172 assertions, 0 failures/errors/skips** on reference, current main evaluator/VM and integrated candidate
  evaluator/VM.

`bench/encoding_replacement.rb 20 50000 --seed=1` and `200 50000 --seed=1`: every call replaces 50,000 unrepresentable
characters. Each engine uses `MERE_RUBY_GC_TIGHT=1`, fixed seed 1, three alternating main/candidate pairs. Instructions
are medians; RSS is the maximum of three, in MiB.

| Workload | Engine | Instructions, main → candidate | Change | Max RSS, main → candidate |
|---|---|---:|---:|---:|
| calls20 | evaluator | 5,482,236,747 → 3,314,309,581 | -39.545% | 172.562 → 105.844 |
| calls20 | VM | 5,170,917,157 → 3,316,592,158 | -35.861% | 158.484 → 106.672 |
| calls200 | evaluator | 42,872,182,135 → 24,116,325,962 | -43.748% | 162.516 → 117.312 |
| calls200 | VM | 42,395,124,309 → 24,077,319,242 | -43.207% | 169.438 → 118.125 |

The tight-GC baseline plateaus over these call counts; this demonstrates removed transient allocations and lower peaks
rather than claiming an unbounded 2.5 MB/call leak. No collector or arena-policy changes are included. The pre-#409
inherited gate failure is resolved on this integrated head. Local validation is complete; exact-head review and hosted
CI remain, with no queue exception or merge-hold waiver claimed.
