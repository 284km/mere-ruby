# Path-read scratch buffer regions

Runtime829cef2256695c3f3f300b0f7268e283517e3a6b; main baseline5b815b660e9e.
Compiler9dec2ff687a0; mgz661a01d8bb68. Reference tools/ref_ruby.sh, Ruby4.0.10,
revisiona704b7cd95, Prism1.8.2, 46 default specs and zero extras.

read_path_whole's descriptor fallback and read_path_at build bytes inside dedicated regions.
Only the finished String escapes. File/error/seek behavior and the regular-sized read_file
fast branch are unchanged. Corpus1027 keeps limited-file, pipe and device-read results alive
across arena reuse and collection. Four programs agree across evaluator/VM, hash index on/off
and normal/GC-stress32:32 after controls plus8 main controls and4 reference observations.

Corpus --both1040/1040; VM1040, fallback0, differences0. All12 source/default-record gates pass.
The source and emitted-C StrBuf gate goes from4 findings on main to0 with no new allowance.
Official TestIO selection:7 tests/32 assertions, no failures/errors/skips on reference,
main evaluator/VM and candidate evaluator/VM; all COMPLETE. This is a focused selection.

The128 by1MiB read control uses three alternating pairs and explicit GC every8 reads.
Peak RSS medians KiB: evaluator161952 to103456; VM164944 to102000. Net instructions/read
including loop and explicit GC: evaluator median+0.44percent; VM+0.90percent.
The region lifetime correction is necessary even though measured CPU cost is slightly higher.

Large activesupport/test/json/encoding_test.rb, fixed seed12345, normal GC, jobs2,
600seconds/2GiB per-file-family bounds:158 MATCH, every other category zero, all COMPLETE
on all12 before/after observations. Each side uses a fresh native install made by its exact
binary, same SDK libxml2 environment and unchanged framework runner.
Evaluator RSS KiB before1464800/1454752/1509328, after1572800/1569104/1448256;
median1464800 to1569104 (+7.12percent).
VM before1285184/1262752/1206528, after1312640/1255120/1337968;
median1262752 to1312640 (+3.95percent).
Ranges overlap, but the higher medians are explicit; no stable Rails-wide memory gain is claimed.

The portable JSON retains exact runtime/binary/native-source provenance, timings, complete
case identities and every RSS sample. Record-only publication does not change the measured
runtime. Explicit changed-file record_hygiene is run before the single code+record push.
Automated review must cover the exact head before owner merge.
