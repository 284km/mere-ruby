#!/bin/sh
# Compile mere-ruby for RV64 and run tools/rv64_smoke.rb on memu's emulator.
#
#   MERE=<mere.exe> MEMU=<memu checkout> sh tools/rv64_smoke.sh
#
# The tree is tools/nothreads_tree.sh --coro's (real Fibers; no mere.toml,
# whose stack request the RISC-V backend refuses). Compiling is most of the
# cost (about a minute, 2-3.5 GB); the program runs twice, about 20 seconds
# each: as started, and with the emulator's stdout non-blocking.
# It fails on a compile error, on output other than the `# =>` lines of
# tools/rv64_smoke.rb, on anything written to stderr, and on a non-zero exit.
# RAM is the emulated machine's memory in MB.
set -u
: "${MERE:?set MERE to a mere compiler}"
: "${MEMU:?set MEMU to a memu checkout}"
RAM="${RAM:-1024}"
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
nt=""
trap 'rm -rf "$tmp" ${nt:+"$nt"}' EXIT
nt="$(sh "$root/tools/nothreads_tree.sh" --coro)" || { echo "rv64_smoke: no source tree"; exit 1; }
start=$(date +%s)
if ! "$MERE" -rv64 --ram "$RAM" "$nt/main.mere" > "$tmp/prog.bin" 2> "$tmp/compile.err"; then
  echo "rv64_smoke: the RISC-V backend refused mere-ruby"
  grep -v '^warning' "$tmp/compile.err" | grep -m20 -E 'error|-->'
  exit 1
fi
echo "rv64_smoke: prog.bin is $(wc -c < "$tmp/prog.bin" | tr -d ' ') bytes ($(( $(date +%s) - start )) s)"
"$MERE" -c "$MEMU/riscv-runc/rv64i_run.mere" > "$tmp/rvrun64.c" 2> "$tmp/emu.err" \
  && ${CC:-cc} -O2 -w -o "$tmp/rvrun64" "$tmp/rvrun64.c" 2>> "$tmp/emu.err" \
  || { echo "rv64_smoke: the emulator did not build"; head -5 "$tmp/emu.err"; exit 1; }
cp "$root/tools/rv64_smoke.rb" "$tmp/smoke.rb"
sed -n 's/^# => //p' "$root/tools/rv64_smoke.rb" > "$tmp/want.txt"
# (the emulator loads prog.bin from its working directory)
rc=0
( cd "$tmp" && perl -e 'alarm shift; exec @ARGV' 300 ./rvrun64 "$RAM" -- smoke.rb ) \
  > "$tmp/raw.txt" 2> "$tmp/stderr.txt" || rc=$?
grep -a -v '^rvrun: ' "$tmp/raw.txt" > "$tmp/got.txt" || true
ok=1
diff -u "$tmp/want.txt" "$tmp/got.txt" || ok=0
[ "$rc" -eq 0 ] || { echo "rv64_smoke: exit status $rc"; ok=0; }
[ -s "$tmp/stderr.txt" ] && { echo "rv64_smoke: stderr:"; cat "$tmp/stderr.txt"; ok=0; }
# ...and again with the emulator's own stdout non-blocking, as a parent can
# hand it: a child inheriting it must still be refused, not started with it
rc=0
( cd "$tmp" && perl -MFcntl -e 'my $f = fcntl(STDOUT, F_GETFL, 0) or die "F_GETFL: $!";
    fcntl(STDOUT, F_SETFL, $f | O_NONBLOCK) or die "F_SETFL: $!"; alarm shift; exec @ARGV' \
    300 ./rvrun64 "$RAM" -- smoke.rb ) > "$tmp/raw2.txt" 2> "$tmp/stderr2.txt" || rc=$?
grep -a -v '^rvrun: ' "$tmp/raw2.txt" > "$tmp/got2.txt" || true
diff -u "$tmp/want.txt" "$tmp/got2.txt" || ok=0
[ "$rc" -eq 0 ] || { echo "rv64_smoke: exit status $rc with a non-blocking stdout"; ok=0; }
[ -s "$tmp/stderr2.txt" ] && { echo "rv64_smoke: stderr with a non-blocking stdout:"; cat "$tmp/stderr2.txt"; ok=0; }
[ "$ok" -eq 1 ] || exit 1
echo "rv64_smoke: ok"
