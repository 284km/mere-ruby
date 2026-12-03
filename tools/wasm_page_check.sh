#!/bin/sh
# The playground's module against the page's own host (docs/smoke.mjs lifts
# it out of docs/index.html): every import has a stub, the CPU clock it does
# not have is answered as ruby answers one it does not have, and the portable
# OpenSSL and network layers work there.
#
#   sh tools/wasm_page_check.sh                     docs/mere-ruby.wasm
#   SMOKE_WASM=/path/to/mere-ruby.wasm sh tools/wasm_page_check.sh
#
# With no SMOKE_WASM it checks the committed docs/mere-ruby.wasm, the module
# the published page loads; that one changes only when docs/build.sh rebuilds
# it (and runs this on the result), so a change the page's module has to
# reflect is followed by a rebuild. CI's wasm-build job runs it twice: on a
# module emitted from the checked-out source, and on the committed one.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
# A module does not instantiate at all if one import is missing a stub --
# which is how the page broke the last times. Ask the module what it wants,
# and ask the page for it. (v0.1.277 added __lang_float_of_str_ok this way:
# validity comes back separately from the value, because the host answers NaN
# for both "nan" and "not a float".)
node "$root/docs/smoke.mjs" --check-imports
# Browsers have no process CPU clock. Its startup import must be callable and
# ABI-correct, and the answers are ruby's own where its gc.c finds no clock:
# the profiler runs and records 0.0, and clock_gettime of that clock is EINVAL.
cpu_probe='GC::Profiler.enable; GC.start; p GC::Profiler.raw_data.last[:GC_TIME]; begin; Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID); rescue Errno::EINVAL; puts :cpu_unavailable; end'
got="$(node --stack-size=8000 "$root/docs/smoke.mjs" "$cpu_probe")"
if [ "$got" != "$(printf '0.0\ncpu_unavailable')" ]; then
  printf '%s\n' "$got"
  echo 'the playground did not answer the unavailable CPU clock as ruby does'; exit 1
fi
echo "the unavailable CPU clock is answered as ruby answers it"
python3 "$root/unittest/openssl_wasm_check.py"
python3 "$root/unittest/network_wasm_check.py"
