# Ripper accepted call headers before missing end

Runtime f55995a0140a5aa9c15611235a93f6dc1c6cf34b; main baseline 9d1c0f32; compiler 9dec2ff6; mgz 661a01d8.
Reference tools/ref_ruby.sh, Ruby 4.0.10 revision a704b7cd95, Prism 1.8.2, zero extras.
Effective unset GEM paths:46 default + 38 exact bundled specs; isolated installer audit: 46 default only.

An incomplete do/end parse now emits accepted call/header events before reporting errors.
Only the supported missing-block error family is walked; invalid parents are not finished.
Traversal uses ordinary recursive methods; callback error? stays false during the accepted
prefix, and the active parser rejects recursive entry without clearing the outer guard.
Corpus 1026 covers command/fcall/receiver headers, opaque callback returns,
nested missing blocks, valid/invalid prefix/body controls and repeated rescued reentry.
Major #4736736761: reject recovery for unsupported closed command/do-block arguments
before visiting the prefix. Its negative suffix and parenthesized-inner control pass
in all 8 native engine/index/GC configurations.
The 56-source matrix reports 55 matches and one pre-existing difference on each hosted
Prism version (1.8 / 2.1) and on all 8 native configurations, with no new regression,
false render or exception. Full invalid-source parity is not claimed.
A bare argument-less fcall waits for its block, matching the Ruby grammar; its callback is not emitted early. Prism2 recovery nodes are not visited directly, and no MissingNode constant is required.

1040/1040 corpus programs match ruby, with the hash index ON and OFF
vm_corpus: 1040 programs -- 1040 on the VM, 0 on the evaluator (fell back), 0 FAIL, 0 against the list of fallbacks
All source/default gates and StrBuf source/emitted-C checks pass.
Explicit changed-file hygiene runs at publication.

ActionView dependency_tracker_test.rb is COMPLETE on every side. Counts:
evaluator before: {'MATCH': 79, 'RED': 1, 'MISSING': 0, 'UNCONFIRMED': 0, 'BOTH': 0, 'EXTRA': 0}
evaluator after: {'MATCH': 80, 'RED': 0, 'MISSING': 0, 'UNCONFIRMED': 0, 'BOTH': 0, 'EXTRA': 0}
vm before: {'MATCH': 79, 'RED': 1, 'MISSING': 0, 'UNCONFIRMED': 0, 'BOTH': 0, 'EXTRA': 0}
vm after: {'MATCH': 80, 'RED': 0, 'MISSING': 0, 'UNCONFIRMED': 0, 'BOTH': 0, 'EXTRA': 0}

Official Ripper comparisons retain all states and identities in the structured record.
test_ripper reference: {'state': 'COMPLETE', 'summary': {'tests': 41, 'assertions': 118, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}
test_ripper before-evaluator: {'state': 'REPORT_MISMATCH', 'summary': {'tests': 41, 'assertions': 88, 'failures': 0, 'errors': 4, 'skips': 0}, 'limit': None}
test_ripper after-evaluator: {'state': 'REPORT_MISMATCH', 'summary': {'tests': 41, 'assertions': 88, 'failures': 0, 'errors': 4, 'skips': 0}, 'limit': None}
test_ripper before-vm: {'state': 'REPORT_MISMATCH', 'summary': {'tests': 41, 'assertions': 88, 'failures': 0, 'errors': 4, 'skips': 0}, 'limit': None}
test_ripper after-vm: {'state': 'REPORT_MISMATCH', 'summary': {'tests': 41, 'assertions': 88, 'failures': 0, 'errors': 4, 'skips': 0}, 'limit': None}
test_parser_events reference: {'state': 'COMPLETE', 'summary': {'tests': 202, 'assertions': 520, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}
test_parser_events before-evaluator: {'state': 'REPORT_MISMATCH', 'summary': {'tests': 202, 'assertions': 511, 'failures': 0, 'errors': 2, 'skips': 0}, 'limit': None}
test_parser_events after-evaluator: {'state': 'REPORT_MISMATCH', 'summary': {'tests': 202, 'assertions': 511, 'failures': 0, 'errors': 2, 'skips': 0}, 'limit': None}
test_parser_events before-vm: {'state': 'REPORT_MISMATCH', 'summary': {'tests': 202, 'assertions': 511, 'failures': 0, 'errors': 2, 'skips': 0}, 'limit': None}
test_parser_events after-vm: {'state': 'REPORT_MISMATCH', 'summary': {'tests': 202, 'assertions': 511, 'failures': 0, 'errors': 2, 'skips': 0}, 'limit': None}
test_sexp reference: {'state': 'COMPLETE', 'summary': {'tests': 58, 'assertions': 98, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}
test_sexp before-evaluator: {'state': 'COMPLETE', 'summary': {'tests': 58, 'assertions': 98, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}
test_sexp after-evaluator: {'state': 'COMPLETE', 'summary': {'tests': 58, 'assertions': 98, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}
test_sexp before-vm: {'state': 'COMPLETE', 'summary': {'tests': 58, 'assertions': 98, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}
test_sexp after-vm: {'state': 'COMPLETE', 'summary': {'tests': 58, 'assertions': 98, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}
test_scanner_events reference: {'state': 'COMPLETE', 'summary': {'tests': 64, 'assertions': 631, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}
test_scanner_events before-evaluator: {'state': 'COMPLETE', 'summary': {'tests': 64, 'assertions': 631, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}
test_scanner_events after-evaluator: {'state': 'COMPLETE', 'summary': {'tests': 64, 'assertions': 631, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}
test_scanner_events before-vm: {'state': 'COMPLETE', 'summary': {'tests': 64, 'assertions': 631, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}
test_scanner_events after-vm: {'state': 'COMPLETE', 'summary': {'tests': 64, 'assertions': 631, 'failures': 0, 'errors': 0, 'skips': 0}, 'limit': None}

Parse cost and large AS JSON RSS are measured in three alternating pairs per engine.
Valid and missing-end parse costs are reported separately; error recovery performs new work.
Normal GC, seed 12345, jobs 2, 600 seconds / 2 GiB per family; fresh native gems by each exact binary.
AS JSON encoding: 158 MATCH, zero other categories, all sides COMPLETE in all 12 observations.
evaluator RSS KiB before [1503872, 1586272, 1613408]; after [1626368, 1447872, 1608944].
Medians 1586272 to 1608944; +1.43 percent. Ranges and variation remain explicit.
vm RSS KiB before [1268352, 1286928, 1274624]; after [1249344, 1264624, 1287072].
Medians 1274624 to 1264624; -0.78 percent. Ranges and variation remain explicit.
valid evaluator net instructions/parse incl.loop+GC: 579551264.56 to 580440964.06 (+0.15 percent).
valid vm net instructions/parse incl.loop+GC: 578163650.06 to 580479593.62 (+0.40 percent).
missing_end evaluator net instructions/parse incl.loop+GC: 467715001.44 to 1229015014.38 (+162.77 percent).
missing_end vm net instructions/parse incl.loop+GC: 469290211.25 to 1225119710.94 (+161.06 percent).

No default/reference gem installation was modified. No framework assertion or exclusion changed.
Exact-head automated review and owner merge are required.
