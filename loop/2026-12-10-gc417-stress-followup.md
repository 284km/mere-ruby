# Completed flow values and allocation-bounded native scans

PR #417's Array handle separation fixed the ordinary-GC collision but did not
resolve the VM/stress review configuration. The unchanged corpus 1074 remains
the acceptance witness: no moved observation, weakened object bound, modified
assertion, omitted root route or changed collection threshold.

The follow-up initializes a block frame's own allocation watermarks before
entering it, makes completed flow messages reclaimable through a private arena,
and keeps inactive evaluator/VM/builtin dispatcher temporaries off interrupted
native stacks. Weak-entry statistics run on the collector stack; unused VM pool
slots are cleared while active slots and programs remain roots. The small
GC.start entry preserves Ruby overrides, aliases, visibility, refinements and
tracing by falling back to ordinary routing whenever those features apply.
Corpus 1166 checks payloads in flight through return/break/throw and ensure GC;
corpus 1200 checks method routing. Existing unsupported native alias and prepend
super combinations are not claimed repaired.

Source changes alone still failed rare Linux stress trials. The compiler's
sixteen-word pointer-following window can cross a native allocation boundary
and read unrelated neighboring values. [Mere PR #97](https://github.com/merelang/mere/pull/97)
adds allocation-boundary metadata owned by each live block, outside scanned
payloads. Growth, shrinkage, adoption, cache reuse, Map/Vec recycling and shared
publication retain correct boundaries. The bitmap and its byte summaries cost
less than 1.8% of large-block payload capacity. Root routes and hop limits remain
enabled; explicit graph edges and interior/tagged pointers remain supported.
The dependency is pinned in ordinary CI and README, with a v0.1.734 minimum and
a build refusal for emitted runtimes lacking allocation bounds.

Rejected source-only candidates are retained as failures, despite successful
ordinary full-corpus sweeps:

| Candidate | Linux x86-64 stress observations | Result |
|---|---|---|
| Block initialization only | 31/32 | rejected |
| Block initialization plus private flow arena | 31/32 at stress 20/50 | rejected |
| Small evaluator/VM frames, source commit 6d85bd1b | 127/128 at stress 20/50 | rejected |
| Small GC entry, weak observer and cleared VM slots | 255/256 at stress 20/50 | rejected |

These are finite observations in their stated invocation contexts, not fleet
failure rates. Earlier successes do not erase later failures. All runs use a
complete runtime prefix; copying only the executable changes bootstrap/C API
discovery and is not accepted validation.

Completed local checks at this point:

- Final compiler unit suite: 3,307 passed, zero failed.
- Compiler executable/library allocation contracts: O2 and ASan/UBSan, with the
  old-window negative control failing as intended. Shared publication, cached
  regions and recycled Map/Vec seeds are covered.
- Existing span-cache/removed-Map-slot contracts and mutations, region-cache
  lifecycle contracts, and candidate-scan scaling/sanitizer controls pass.
- Required compiler gate inventory: 204 checks, including the new allocation
  gate; assignment and failure-propagation controls pass.
- macOS flow-lifetime checker: 60/60; related GC/Fiber/ObjectSpace controls:
  112/112. Native Linux arm64 final-runtime checker: 60/60.
- macOS VM corpus: 1,047/1,047, zero fallback, zero differences.

The macOS binary and emulated-x86 paired series above precede restoration of the
scanner's existing region-used-end clamp. Their emitted C is byte-identical to
the final runtime after removing that one additional clamp line. Final Linux
arm64 runs include both the region-used-end and allocation-end clamps.

Full macOS ordinary-corpus, final-runtime native Linux corpus, and the paired
Ubuntu 24.04 x86-64 VM/stress 20/50 series are still running. Hosted CI and the
compiler dependency review remain pending; this PR stays draft. Ubuntu x86-64
local execution is Docker emulation on Apple silicon, not native hosted Ubuntu.
The reported four-seed 125-to-129 MB benchmark has no supplied program/seeds and
is not claimed reproduced or repaired. No general reachability or performance
acceptance follows from the finite local checks.
