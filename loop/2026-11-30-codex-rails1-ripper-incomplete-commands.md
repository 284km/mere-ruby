# Ripper accepted call headers before missing end

Runtime4917890da5ac67c1ad733912855204808bcebc17; main baseline9d1c0f32; compiler9dec2ff6; mgz661a01d8.
Reference tools/ref_ruby.sh, Ruby4.0.10 revisiona704b7cd95, Prism1.8.2,zero extras.
Effective unset GEM paths:46default+38exact bundled specs; isolated installer audit:46default only.

An incomplete do/end parse now emits accepted call/header events before reporting errors.
Only the supported missing-block error family is walked; invalid parents are not finished.
Traversal uses ordinary recursive methods; callback error? stays false during the accepted
prefix, and the active parser rejects recursive entry without clearing the outer guard.
Corpus1026 covers command/fcall/receiver headers, opaque callback returns, body/prefix and
nested missing blocks, valid/invalid controls and repeated rescued reentry attempts.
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
Normal GC,seed12345,jobs2,600seconds/2GiB per family; fresh native gems by each exact binary.
AS JSON encoding:158 MATCH,zero other categories,all sides COMPLETE in all12 observations.
evaluator RSS KiB before [1562624, 1521232, 1605952]; after [1478944, 1564080, 1566352].
Medians 1562624 to 1564080; +0.09percent. Ranges and variation remain explicit.
vm RSS KiB before [1277632, 1239648, 1306736]; after [1357952, 1258720, 1311088].
Medians 1277632 to 1311088; +2.62percent. Ranges and variation remain explicit.
valid evaluator net instructions/parse incl.loop+GC: 578115486.56 to 577762497.62 (-0.06percent).
valid vm net instructions/parse incl.loop+GC: 578451429.19 to 578366563.56 (-0.01percent).
missing_end evaluator net instructions/parse incl.loop+GC: 465190294.56 to 1210179167.62 (+160.15percent).
missing_end vm net instructions/parse incl.loop+GC: 466167602.81 to 1211793309.94 (+159.95percent).

No default/reference gem installation was modified. No framework assertion or exclusion changed.
Exact-head automated review and owner merge are required.
