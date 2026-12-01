# Known gaps

## Stage 9: alternate collector policy and remaining GC observations

Integrated main 12ca1df2 (#86, #89, #101 and #102). The last complete
successful main measurement, CI 44196635193 at 3eb24fef, has 157 target RED
across allocation, objspace, gc, gc_compact and string_memory. It measures
33,313 MATCH, 1,101 RED, 132 BOTH and 21 EXTRA across 758 files, with 49
incomplete/zero-test files. The #102 main CI has not completed.
The original 159-case inventory
retains two finalizer cases now passing on main after #87; they are not new
stage 9 gains. `unittest/excludes-gc/` records
individual default-GC slot/page/generation/compaction/internal-layout tests,
with reasons. The upstream EXCLUDES mechanism removes the same methods
from both interpreters, audits actual removals and reports exclusions apart
from MATCH/RED. It does not exclude allocation comparisons.

`GC::INTERNAL_CONSTANTS` describes the slots the String structs C sees are
allocated in (capi/mirror.c: 40 to 640 bytes, five sizes, MMTk's keys; empty
in a build with no C side); the interpreter's own values have no slot heap,
so `GC.stat_heap` is empty and there is no HEAP_COUNT. `GC::OPTS` advertises no generational GC. Unavailable
compaction operations raise NotImplementedError and respond_to? is false.
`GC.config[:implementation]` is `mere-ruby`; the CRuby GC-library-name test
is excluded instead of changing the reference's collector identity.
Profiler records real process CPU durations around gc_collect_any, using a
startup epoch that survives enable/disable/clear (review witness 673); latest_gc_info
reports actual causes and weak-reference counts, without invented heap keys.
Process.clock_gettime(CLOCK_PROCESS_CPUTIME_ID) shares that native CPU reader.
Where there is no process CPU clock (the browser host answers an ABI-correct
boxed negative Float; on RISC-V the reader is absent), the answers are ruby's
own when its gc.c finds no clock: the profiler still enables and records each
collection with a GC_TIME and GC_INVOKE_TIME of 0.0, and
`Process.clock_gettime(:CLOCK_PROCESS_CPUTIME_ID)` raises Errno::EINVAL,
"Invalid argument - clock_gettime(...)", as process.c's clock_failed does for
a clock it cannot read.

The latest 157-RED intake has 12 accepted implementation matches, 57 exclusions
and 88 handoffs. `unittest/gc_cases.tsv` retains all original 159 cases,
including the two now passing on main. memsize_of_all still uses inherited
slot guesses; a raw pass is not an accepted implementation match.
Two generational tests return before assertions without USE_RGENGC. They are
excluded symmetrically rather than claimed as unchecked implementation matches.
The remaining objspace work needs actual literal pools, Float/Symbol identity
and lifetime, native TypedData ownership and per-owner allocator byte counts.
Heap dumps now expose real handles, class/reference edges, observed object_id,
allocation-generation filters, File type and String encoding information;
they omit the guessed memsize field. The memsize_of APIs still need actual
allocator attribution; their pre-existing guesses are not endorsed here.
The WeakMap lifetime test retained 50 objects after #87 and 56 after the
392bf810 integration, against its bound of 10; conservative roots need
precise VM lifetime tracking.
String-memory's first call sees VM parameter-name Strings attributed to its
caller. The allocation suite's 76 real comparisons remain VM work. These
failures remain visible; none is excluded as default-GC behavior. The initial
RSS regression came from reusing the collector's oncall safety flag to label
explicit collections; a separate cause flag restores native arena collection.
The discarded-class-ivar gate again measures 1.06x, the baseline ratio.

count_objects includes real live String, Proc and Binding stores in its type
counts and TOTAL. each_object visits actual Proc and Binding handles, with
the same class filtering and identities. With those stores now enumerated,
the inherited Ruby memsize_of_all loop allocates enough temporary Strings
that its subsequent String-only sum can exceed its earlier all-object sum.
That assertion remains a native allocator handoff, without invented byte
counts or an exclusion. Witnesses 674 and 686 cover the actual store APIs.

The full-file comparison also exposed an Enumerable timeout from repeatedly
enumerating Arrays. Native snapshot iteration now filters candidates before
yielding, avoids temporary Ruby snapshot Arrays, and scopes its buffers and
callback turns. Only the current value is rooted in the existing frame;
unvisited snapshot candidates remain collectible, with real store presence
checked before yielding, as MMTk's iterator does. Class presence uses the
captured collectible owner in the identity registry, preserving named classes
with implicit superclass rows. Bulk pinning formerly kept
all 1,001 objects alive in a GC-during-callback control; the new build retains
about 120 and Ruby retains three. No collection is forced. Scoped vectors
preserve snapshot identities, and exact builtin filters use their store's
known base type. Subclass/module filters use the complete singleton tag,
which includes modules extended onto Array/Hash values. Witness 710 covers
these filters, collection, nested enumeration, control flow and suspension.

Dump class facts come from native superclass/singleton metadata. This avoids
calling unsupported reflective methods on Module-subclass wrappers or the
superclass reader of an uninitialized Class. Corpus 670 covers both; the
upstream Ractor dump and singleton dump pass on the #102 integration.

TestEnumerable#test_reverse_each_memory_corruption in ruby/test_enum.rb
still exceeds ten seconds after #101.
In the runner's child environment about 6,800 real Arrays are visited per
iteration: 100 iterations take 0.73 CPU seconds with an empty callback and
1.89 with its actual body. The same 1,000-iteration program without the
runner's loaded libraries takes 1.36 seconds. This is a VM callback-throughput
handoff; no Array is hidden and the test remains enabled. A separate bounded
run of TestObjectSpace#test_finalizer in ruby/test_objectspace.rb reaches
2,123,504 KiB during its million-finalizer child (2,102,256 after #101).
Isolated paired runs of main's actual e40 CI binary and this candidate
pass at 1,900,768 and 2,009,040 KiB, respectively. Neither the subprocess
timeout nor the whole-file memory regression is cleared by those isolated
passes. They block merge until the per-file counts are restored. Full corpus
validation after #101 is 710/710 programs matching in both hash-index modes.

Divergences from CRuby that are understood, reproduced, and deliberately
not fixed yet — as opposed to the things nobody has looked at. Each entry
says what it costs and what fixing it would take, so the decision can be
revisited rather than rediscovered.

## `Proc` subclass clone/dup runs the copy hooks; ruby 3.2.2 runs none

```ruby
class MyProc < Proc
  attr_reader :initializer
  def initialize_clone(other) = (@initializer = :clone)
end
MyProc.new { }.clone.initializer   # mere-ruby: :clone
                                   # ruby 3.2.2: nil
```

Every other object runs `#initialize_clone` / `#initialize_dup` (and through
them `#initialize_copy`) when it is cloned or duplicated; `Kernel#clone`'s own
spec is built on that. A `Proc` subclass is the one kind where the reference
ruby calls nothing at all, so `core/proc/clone_spec.rb` is a file mere-ruby
PASSES and ruby 3.2.2 FAILS -- which the gate records as a DIFF, because the
gate compares the two rather than grading either.

**Why it is still here.** The divergence is in the oracle. Reproducing it
would mean a `Proc`-shaped exception inside the copy path -- "run no hook when
the receiver is a Proc" -- with no rule behind it, written to be deleted again
the moment the reference ruby moves. ruby/spec flags the neighbouring example
in the same file with `ruby_bug "cloning a frozen proc is broken on Ruby 3.3"`,
so this corner is known-broken upstream through 3.3.

**What fixing it would take.** A newer reference ruby. Nothing in mere-ruby.
The row is expected to go back to MATCH when the gate's ruby is upgraded; if
it does not, this entry is wrong and the hook suppression is real.

## A collection in the middle of a body needs a build with coroutines

```ruby
def f = 300_000.times { [1, 2, 3].map(&:to_s) }
f    # collected in the middle of the block now (gc_in_body in MERE_RUBY_STORE_STATS)
```

Until note 270 a collection could run only at a statement boundary with no
method or block body below it on the stack: a caller's half-evaluated
expression -- `arr.pop.foo(bar)` while `bar` runs -- holds a value only a C
variable names. All of a test/unit file runs under at_exit, so test_class,
test_yield and test_range reached 6 GB uncollected. Every collection now runs
on a coroutine of its own (`gc_collect_any`): the interrupted stack is
suspended for the length of it and is rooted as a suspended fiber's is (its
frames by depth, the watermarks, a scan of what it reaches), and Mere's pin
keeps every arena it points into. What is left:

- **Wasm and the RV targets** have no coroutines (m_fiber_nothreads.mere), so
  there a body's boundaries are still not safepoints, as before.
- **A store a suspended stack points into is not compacted** (Mere v0.1.589:
  a compaction under a pin does nothing). Its dead entries are deleted in
  place, but its bytes come back only at a collection where no stack points
  there -- with two thousand fibers suspended, that is never. The fiber
  benchmark in note 270 holds 1.66 GB where the unsound pin let go to 1.15 GB.
- **A value only a C variable holds, past three hops through someone else's
  arena,** is not seen by the scan (as for a suspended fiber, Q-182). Nothing
  in the corpus, in a collection at every third safepoint, has met it.

`MERE_RUBY_GC_STRESS=N` collects at every Nth safepoint whatever the pressure,
and `MERE_RUBY_GC_KEEP_PROCS=1` keeps every proc (the rule before note 270,
when every proc and everything it captured was a root): the two switches a
lost value is chased with.

## On RISC-V, what needs the C library is NotImplementedError

A build for RV64 (`mere -rv64` of `tools/nothreads_tree.sh --coro`'s tree)
runs on a machine with no C library. Mere's RISC-V backend answers many of the
externs mere-ruby declares itself -- libm, files and descriptors, pipes,
sockets, poll, rlimits, signals, spawn -- through the emulator's host device,
by name and type. What it does not answer is mere-ruby's own C (the shims in
tools/*_glue.c, libprism, OpenSSL, NKF): Mere refuses such an extern by a named
failure when it is called, and mere-ruby reports it as ruby reports a function
the machine does not have -- `fork` raises NotImplementedError, "fork()
function is unimplemented on this machine", which a `rescue
NotImplementedError` catches and an unrescued one reports with its line.
(Before, the name was dropped on the way out and every such call read
"mere-ruby: (ruby exception raised) (StandardError)". A refusal whose first
catch is a class or module body still reads so.)

Where a shim only refines an answer the machine can give, its absence falls
back to that answer instead: Math.cbrt is libm's cbrt without the glibc
correction, File::Stat has whole-second times, Process.clock_gettime reads the
wall clock for every clock id but the CPU ones, and IO#pathconf's names are
empty (Etc defines no PC_* constants). There is no CPU clock: the process one
(see the GC section) and the thread one (CLOCK_THREAD_CPUTIME_ID) raise
Errno::EINVAL, as ruby does for a clock it cannot read.

A child's standard three are made blocking before it starts, as ruby makes
them before exec. The emulator's host can set O_NONBLOCK (IO.pipe sets it on
both ends) but can neither clear it nor read it. The flag belongs to the open
file description, which dup and dup2 share, so the interpreter tracks it by
description: a descriptor is known to be clear only if this process opened
it, the flag was never set through it or any alias of it, and nothing outside
this process's bookkeeping may hold the description -- not a child it was
already handed to, not a child that inherits it across exec, not a descriptor
opened through a path such as /dev/fd/N. A spawn, system or IO.popen that
would hand the child any other one raises NotImplementedError
("mr_fd_clear_nonblock() function is unimplemented on this machine") instead
of starting a child whose output could stop at the first full pipe: an
IO.pipe end (`spawn(cmd, out: w)`), a dup whose original was made
non-blocking, a file already given to one child, and also this process's own
inherited stdio, which the parent may have made non-blocking -- so a plain
`system("cmd")` is refused there. One whose standard three are all redirected
to fresh files this process opened runs, once (`system(cmd, in:
File.open(File::NULL), out: f, err: f)`, with `f` a File opened for
writing). A backtick runs while it takes its one-call path, which clears
nothing; once the program holds a descriptor above 2 that is not kept across
exec (any open File or IO.pipe), or runs it off the main thread, the backtick
spawns instead (Process.__bt_async) and is refused like a plain system.

What the startup, every collection, the exit and every write ask -- getpid,
the signal setup, the rlimit table, the CPU clock, NKF's cleanup, the errno of
a refused write -- is asked so that a refusal is answered, never raised. CI
compiles this tree for RV64 and runs tools/rv64_smoke.rb on the emulator (the
rv64-build job).

## IO#timeout bounds descriptor reads and writes

`IO#timeout` validates the pinned Ruby 4.0.9 time-interval protocol and keeps
the original value, including custom `divmod` objects. Duplication copies that
value. Descriptor-backed buffered reads, writes, `syswrite`, `flush`, and
readiness waits apply it; explicit readiness waits still return nil on timeout.
A direct write timeout discards its unsent call-local bytes. A buffered flush
or close timeout retains pending bytes and leaves the stream open for a retry.
`sync=` changes the mode without implicitly flushing, and `syswrite` writes raw
bytes without first flushing the pending stream buffer.

The independent write gate stalls TCP, verified TLS, HTTP and HTTPS receivers,
checks partial progress, interrupted/closed waiters, inherited blocking pipes
without changing their real descriptor flags, and 20/200 cleanup cycles.
Scheduler `io_write` receives minimum 0; its readiness hook receives the default
nil timeout as Ruby does, and the scheduler owns that I/O policy. A false
readiness result raises TimeoutError; nil/zero retain their errno behavior.

Readiness deadlines do not preempt an arbitrary blocking kernel syscall.
The reference Ruby itself exceeds an outer 2-second bound for a partially writable,
inherited blocking pipe with a 65536-byte `syswrite`; regular file operations
also have this kernel boundary. No stronger preemption is claimed here.
`readpartial` and `sysread` retain their unlimited raw-read behavior, matching
Ruby 4.0.9's `io_getpartial` and `rb_io_sysread` paths.

See `io-deadlines-plan.json` and `unittest/io_write_timeout_check.py`.

## A child a signal killed is told from an exit code by its number

```ruby
pid = spawn("kill -PIPE $$"); Process.wait(pid)
$?.signaled?   # true, termsig 13 -- as ruby
system("exit 141"); $?.signaled?   # true here; ruby: false, exitstatus 141
```

A child is started and waited for by a shell (Process.spawn), and what the
shell reports is an exit status: a child killed by signal N is `128 + N`,
which is also what `exit 128 + N` gives. Process::Status reads 129 to 192 as
the signal -- `exitstatus` nil, `signaled?`, `termsig`, ruby's `to_s` -- so
CRuby's test_io sees the SIGPIPE its closed-pipe test asks for. A program
that exits with one of those numbers on purpose reads as signaled; no test in
CRuby's test/ does. Telling them apart needs the wait(2) status, which the
shell does not pass on.

## A power past a million digits is refused

`Integer#**` raises ruby's ArgumentError "exponent is too large" when the
result would pass 2^34 bits, as ruby does, and also past a million decimal
digits, which ruby computes: integers here are decimal strings multiplied by
schoolbook on base-10000 limbs, and the squarings of a 24-million-digit
power (`4r**40000000`, test_rational) would take hours. Refusing is the
error a program can see.

## A deep repeat of a starred group overflows the regexp matcher's stack

```ruby
Regexp.new('^([0-9a-zA-Z\-/]*){1,256}$').match?("test1-test2-test3-test4-test_5")
# ruby: false; here: "stack overflow (recursion too deep)", and the process ends
```

The matcher backtracks by recursion, and a bounded repeat of a group that can
match empty nests a frame per iteration per position. ruby answers through
its match cache. test_regexp's test_cache_opcodes_initialize asks, and the
file stops there.

## Ractor runs sequentially: one thread of control, no isolation

```ruby
r = Ractor.new { Ractor.receive * 2 }
r.send(21)
r.value                            # mere-ruby: 42, ruby: 42
                                   # -- but the body ran inside #value here,
                                   # and in ruby it ran in parallel from #new.
```

A `Ractor` in this interpreter keeps its block and runs it in the thread that
first asks for what it produced: `#value`, `#join`, a read of a port it writes
to, or `Ractor.select`. (That was also `Thread`'s model until threads got a
scheduler; see the section on it.) It reproduces 28 of the 34 pairs in CRuby's
`bootstraptest/test_ractor.rb`.

**What it cannot model.** Two bodies running at once, and the isolation that
parallelism forces:

- `Ractor.shareable_proc` / `Ractor.make_shareable(proc)` freeze the proc and
  hand it back. In ruby they ISOLATE it: `self` becomes nil, the outer locals
  it read stop being readable (`eval("a")` raises SyntaxError, `#binding`
  raises), and making one whose captured local is assigned afterward raises
  `Ractor::IsolationError`. Four pairs (p16-p19) turn on that.
- `Thread#raise` / `Thread#kill` aimed at the thread running a ractor body
  (p24, p25): there is one thread here, so the kill lands on the program.

**What fixing it would take.** Isolation is not scheduling: `shareable_proc`
could be given real teeth without any parallelism, by rebinding the proc's
self to nil and refusing its captured environment -- the same machinery
`instance_exec` already has, pointed the other way. Parallelism is a different
project, and nothing in the corpus needs it.

## A Fiber runs on a coroutine, and a suspended one is read conservatively

`Fiber.schedule` forwards its arguments and block to the current thread's
scheduler. Blocking fibers expose no `Fiber.current_scheduler`. Descriptor
waits for buffered reads, socket accepts and readiness waits can yield via
`io_wait`; `IO.select` delegates to the optional `io_select` hook. Replacing or
clearing a scheduler, ending a worker thread, and ending the main thread drain
it through `scheduler_close` (or legacy `close`). Main-thread draining precedes
`at_exit` handlers. This is not complete Fiber scheduler support: optimized
`io_read`/`io_write` hooks, every blocking write path, process/DNS hooks and
cross-thread close behavior still need work. The upstream `fiber/test_io.rb`
measurement now completes, but its descriptor-leak diagnostics remain, and
its passing test count alone does not establish full scheduler compatibility.

```ruby
fib = Fiber.new { a, b = 0, 1; loop { Fiber.yield a; a, b = b, a + b } }
p 10.times.map { fib.resume }     # works: [0, 1, 1, 2, 3, 5, 8, 13, 21, 34]
e = Enumerator.new { |y| loop { y << rand } }
e.next                            # works: the source is stepped, not drained
```

The evaluator recurses on the C stack, so suspending a fiber means leaving its
C stack where it is. Each fiber's body runs on a coroutine -- a second stack on
the same thread (mere's `coro_new` / `coro_switch`, v0.1.543) -- and a switch
hands the thread to it (`m_fiber.mere`, `m_fiber_coro.mere`). Everything the
interpreter keeps per stack in global maps -- the depth, the flow or exception
in flight, the catch tags, `$~` -- is saved at a switch and put back, and each
fiber has a band of call depths of its own.

(Until 2026-09-28 a fiber was an OS thread and a switch a round trip between
two threads over channels. Measured against that build, same machine:
100,000 resume/yield pairs 2.47 -> 1.61 s, 5,000 fibers made and finished 0.19
-> 0.11 s, 6,000 `Enumerator#next` on 3,000 enumerators 0.72 -> 0.60 s.)

**What it costs.**

- **A resume and its yield are about 16 µs** (15.7 measured with the loop
  around them; CRuby's pair is 0.16 µs), and the two coroutine switches in
  that are 45 ns each. The rest is the interpreter's own: saving and
  restoring the per-stack maps (a profile shows the string keys they are filed
  under), and the resume path.
- `bench/csv.sh` with 2000 rows: `parse_line x2000` did NOT get faster with the
  coroutines (4.88 -> 4.97 s, noise), so its +16% over the build before fibers
  was never the hand-off between threads.
- **Its stack is the interpreter's 512 MB**, reserved rather than committed,
  below a 64 KiB guard (`mere.toml` asks for it and every coroutine gets it),
  so a fiber recurses as deep as the main thread -- deeper than ruby's fibers,
  whose smaller VM stack stops at about 1250 levels. What a live fiber holds
  is the pages it has touched: 20,000 suspended ones, each one method deep,
  came to 1.7 GB. There is no fixed ceiling on the number (the thread build's
  was 8192); on Linux each takes two mappings of the 65530 a process may have.

**Collections run and compact while fibers are suspended.** A suspended stack
holds pointers into the stores' arenas in C variables, and the runtime keeps
any arena such a stack points into (mere v0.1.547-548) and frees it at a later
compaction. Measured on a loop of short-lived values under a held Enumerator
(300,000 iterations): 546 MB -> 357 MB with compaction (the control without a
fiber, 383 MB).

What a suspended stack holds is rooted in three parts. Its frames' locals (each
frame's env is kept by call depth), and what each frame's statement has built
so far but not stored -- the array a `map` is filling, an argument already
evaluated, the left side of an operator. Every allocation takes its id from a
counter that only grows, so that is an interval of ids per frame: from where
the statement began to where the frame last called into what is running above
it. Recording the counters costs about 4% on a statement-heavy loop.

A pass also finds the suspended fibers nobody can reach any more -- marking
without the fibers' own stacks, which count only once their Fiber object is
reached -- and abandons them: they unwind with no `rescue` or `ensure` running
(ruby never runs an unreachable fiber's ensure either). It runs where the
driver collects, and also when 1024 fibers are live, in the middle of a
statement: `CSV.parse_line` leaves one per call and a loop of them is one
statement the driver never interrupts. There the running stack's frames and
their intervals are roots too, which is what keeps

```ruby
fs = 1100.times.map { f = Fiber.new { Fiber.yield 1; 2 }; f.resume; f }
fs.map(&:resume)
```

working: until the intervals, the array `map` was building was held by a C
variable only, and that pass abandoned all 1100 fibers in it.

The third part is what a statement TOOK: a value that was reachable when the
statement began and is held only by a C variable since -- `[q.pop,
Fiber.yield(1)]`, where the queue no longer has the popped object. The
intervals cannot see it (it is older than the statement), and a collection
while the fiber was suspended freed it: the fiber crashed when it resumed (2 of
4 shapes; corpus/235 has 13). Each collection now reads every suspended stack
for the handles it holds (mere's `coro_scan_ints`, v0.1.549; `fb_scan_stack`):
the words of the stack, and the nodes they point at, followed through the
fiber's own regions and three hops into anything else. It is conservative --
a number that only looks like a handle keeps that entry one collection longer
-- and every handle is numbered from 2^48 so that a loop index or an
Integer's value is never one (`handle_base`; `object_id` and the inspect
address subtract it, so what a program sees is unchanged). A stack is read
once per stop and its answer kept until it runs again. What it costs:
`bench/csv.sh` parse_line 5.03 -> 5.19 s, generate_line 1.26 -> 1.40 s; a
statement that makes and drops 9000 stepped Enumerators, 0.97 -> 1.67 s (each
is still a suspended fiber the collection must treat as able to run).

⚠ **Which fibers can run again is decided WITHOUT the scan.** A pointer into
the middle of a table's arrays reads the neighbouring handles too, and letting
those numbers make fibers reachable made every dropped Enumerator of a loop
"reachable" -- the reclaim pass gave back none of 9000. So the reclaim pass
decides precisely, as before, and reads only the RUNNING stack (which it
interrupts mid-statement) to spare a Fiber held in a C variable there. **A
Fiber held only in a C variable of ANOTHER suspended fiber can still be given
back by that pass** -- `[fibers.pop, Fiber.yield]` inside a fiber, with more
than 1024 fibers live while it waits.

A fiber that IS reachable keeps its stack's values alive until it ends:
`while row = csv.shift` keeps the CSV's parser fiber for the whole loop.

**`Enumerator#next` uses a fiber only when it has to.** A builtin iteration of
a finite Array, Hash, String or Range cannot run a program's code, so it gives
the same answers driven ahead, and its `#next` reads a buffer filled once --
no fiber, no hold on the collector. A generator, a Lazy, an object's own
`#each` or an endless range is stepped on a fiber. `#rewind` of one in progress
KILLS its fiber, so the source's `ensure` runs then; ruby leaves the abandoned
fiber to the collector, which does not run it.

**Threads are scheduled on the same coroutines.** A Thread's body runs on a
coroutine of its own (its root fiber), and one thread runs at a time; see
"Threads take turns on one OS thread" below.

**The builds without coroutines** -- the Wasm playground (core Wasm cannot
switch stacks) and the RV targets (one stack) -- compile
`m_fiber_nothreads.mere` in `m_fiber_coro.mere`'s place
(`tools/nothreads_tree.sh`): a fiber runs to completion on its first `#resume`
and `Fiber.yield` is `NotImplementedError`.

## Threads take turns on one OS thread

```ruby
q = Queue.new
c = Thread.new { 3.times.map { q.pop } }
3.times { |i| q << i }
p c.value          # [0, 1, 2], as in ruby
```

A Thread's body runs on a coroutine of its own and exactly one thread runs at
a time (`m_sched.mere` is the scheduler, the evaluator's half is next to
`thread_start`). The rules are ruby's, measured on 4.0.6: a new thread goes to
the end of the run queue and its creator keeps running; waking a thread (a
push, an unlock, a signal, `#wakeup`, `#raise`, `#kill`) makes it runnable and
the waker keeps running; every queue is FIFO and nothing is handed over (an
unlock leaves the mutex unlocked for whoever runs first). `join`, `value`,
`sleep`, `Thread.stop`, `Queue#pop`, `SizedQueue#push`, `Mutex#lock` and
`#sleep`, `ConditionVariable#wait` (which calls `#sleep` on its object, as
ruby's does) and `Monitor` really wait. `Thread#raise` and `#kill` are
delivered where the target waits, on its own stack; `Thread.handle_interrupt`
masks them (`:never`, `:on_blocking`). When nothing can run and every live
thread waits on another, the main thread gets `fatal` -- with ruby's first line
only, not the list of threads and addresses after it.

**Where it differs.**

- **Preemption is by count, not by time**: a thread that never waits lets the
  others run every 20,000 statements (ruby switches every 100 ms). A program
  whose output depends on how far a spinning thread gets in a time slice
  prints something else; one that waits (or calls `Thread.pass`) matches.
- **One core**: nothing runs in parallel, so a CPU-bound program with four
  threads takes four times as long.
- **A blocking system call blocks every thread**: a `read` from a pipe that
  has no data stops the process, not just the thread that asked.
- When the main thread ends, the others are not killed and their `ensure`
  clauses do not run; the process just exits.
- A dying thread's report on `$stderr` has ruby's first line and
  `full_message`, but not error_highlight's excerpt of the source line, and a
  frame inside a block is labelled as mere-ruby labels it (see the Thread
  backtrace notes).

The builds without coroutines keep the model this replaced: the body runs at
`Thread.new`, a wait parks the thread for good, and a wait on the main thread
with nobody to wake it is the deadlock `fatal`.

## ENV is read through a subprocess, so it carries the shell's own variables

```sh
env -i PATH=... HOME=... ruby       -e 'p ENV.keys.sort'
#   [..., "PATH", "TMPDIR", "__CF_USER_TEXT_ENCODING"]
env -i PATH=... HOME=... mere-ruby  -e 'p ENV.keys.sort'
#   [..., "PATH", "PWD", "SHLVL", "TMPDIR"]
```

The environment is read once, by running `env` and parsing it. That subprocess
is a SHELL, which sets `PWD` and increments `SHLVL` in its own environment
before `env` prints it -- so both appear in `ENV` here whether or not this
process has them, and `SHLVL`'s value is one too high when it does. The reverse
also happens: macOS adds `__CF_USER_TEXT_ENCODING` to a process's real environ,
which a subprocess dump does not show.

`_` is dropped (its value is always the dump command itself); the other two
cannot be told from a variable the parent really passed.

The dump itself is now NUL-framed (`env -0`), so a VALUE containing a newline
survives it. It did not before: `env` alone separates records with a newline,
which is a legal byte inside a value, and `MULTI=$'a\nB=evil'` came back both
truncated to `"a"` AND as a second variable `B` that nothing had set. Where
`env` has no `-0` the old line split still runs, ambiguity and all.

**What it costs.** Five `core/env` spec files (`keys`, `values`, `to_a`,
`each_key`, `each_value`) count one expectation per ENV key, so the two sides
disagree on the COUNT while every example passes -- the DIFF shape
`pass=N fail=0 err=0`. Worse, WHICH five depended on the machine's own
environment. `mspec/run_spec.sh` now names all three of these (`PWD`, `SHLVL`,
`__CF_USER_TEXT_ENCODING`) in the environment it builds for both sides, so the
key SETS agree and the gate stops measuring the platform. Their values still
differ -- mere-ruby's shell overwrites PWD and SHLVL with its own -- and no
spec reads them. This equalises the noise; it does not close the gap below.

**What fixing it would take.** Reading the process's own `environ` instead of a
subprocess's -- which needs a runtime binding this interpreter does not have:
an `extern fn` that answers a `str` hands back a raw C pointer, and there is no
byte reader to walk it with. One new primitive in the Mere runtime (`environ`
as a length-prefixed dump) closes it.

## `Exception#full_message` shows no frame when the exception was never raised

```ruby
e = RuntimeError.new("boom")
e.backtrace                     # nil, on both
e.full_message(highlight: false)
#   ruby:      "prog.rb:3:in '<main>': boom (RuntimeError)\n"
#   mere-ruby: "boom (RuntimeError)\n"
```

Ruby falls back to the CALLER when an exception carries no backtrace of its
own, so the report still names a frame. mere-ruby captures a call stack only at
a raise (`raise_bt`), and an exception that was merely constructed has none to
fall back to -- the message and class are right, the frame line is absent.
Everything else about the report matches: `detailed_message`, both `highlight:`
forms, `order: :top` and `order: :bottom`, and the numbering the bottom order
uses. One example in `core/exception/full_message_spec`.

## `Enumerable#chunk` ignores the reserved `:_separator` / `:_alone` keys

```ruby
[1,2,3].chunk { |x| x == 2 ? :_separator : x }
#   ruby:      [[1, [1]], [3, [3]]]                    -- the element is DROPPED
#   mere-ruby: [[1, [1]], [:_separator, [2]], [3, [3]]]
[1,2].chunk { |x| x == 1 ? nil : x }
#   ruby: [[2, [2]]]   mere-ruby: [[nil, [1]], [2, [2]]]
[1].chunk { |x| :_zzz }
#   ruby: RuntimeError "symbols beginning with an underscore are reserved"
```

`chunk` groups adjacent elements by the block's key, and ruby gives three keys
a special meaning: `nil` and `:_separator` drop the element, `:_alone` puts it
in a chunk of its own, and any other symbol starting with `_` is refused.
mere-ruby treats all of them as ordinary keys, so the dropped elements come
back. `chunk_go` accumulates in one pass and would need restructuring to flush
a chunk without emitting the element; one spec file turns on it.

## `Symbol.all_symbols` is not implemented

```ruby
Symbol.all_symbols   # ruby: [:a, :b, ...]   mere-ruby: NoMethodError
```

It needs a registry of every symbol that exists. One spec example asks for more
than a RUNTIME registry can give -- *"includes symbols that are referenced in
source code but not yet executed"* -- so the LEXER would have to record every
symbol literal it reads, not just the ones `to_sym` builds.

⚠ The reason first written here was that a partial answer would still fail
that example. That is wrong, and the correction matters more than the original
claim: a registry of the lexer's literals PLUS `to_sym` passes all three
examples, while still under-reporting every other way a symbol comes into
existence -- and `VSym` is built in more than two dozen places, so covering
them is the real work. The spec is not a witness for this one: it can be
satisfied by an implementation that is not true. That is the reason to leave it
alone, not the one given before.

## `Regexp#to_s` does not fold an inline-option group into the outer one

```ruby
/(?i:a)/.to_s   # ruby: "(?i-mx:a)"   mere-ruby: "(?-mix:(?i:a))"
/(?i)a/.to_s    # ruby: "(?i-mx:a)"   mere-ruby: "(?-mix:(?i)a)"
```

`Regexp#to_s` writes the pattern wrapped in a group that states its options.
When the whole pattern is ITSELF an option group with the same options, ruby
prints one group rather than two nested ones -- it reads the inline `(?i)` /
`(?i:...)` and lifts it into the wrapper. mere-ruby keeps the source as written
and wraps it, so the result matches on the same strings but is not the same
text. One example in `core/regexp/to_s_spec`.

## `defined? (;x)` answers "local-variable"; ruby 4.0.6 says "expression"

```ruby
x = 1
defined? (;x)     # ruby 4.0.6: "expression"   mere-ruby: "local-variable"
defined? (x;)     # likewise
defined? (\n  x\n)   # both: "local-variable"
```

Parentheses holding a `;` are a sequence of statements to ruby 4.0.6 (ruby
3.4 answered "local-variable" too). mere-ruby's lexer gives `;` and a newline
the same token, so the parser cannot tell `(;x)` from `(\nx)`, and reads both
as the expression inside. Telling them apart needs a token for `;` of its own,
which every statement loop would then have to accept; one example of
test_defined is the cost.

## `callcc` re-enters only a statement, and only to raise "reentered"

`require "continuation"` gives `callcc` as an escape: calling the continuation
inside the block, or from code the block calls, returns from `callcc` with the
value.

Calling it after `callcc` has returned works in one shape (note 541 round 14):
the `callcc` was taken inside an Array method whose C refuses to be re-entered
(`permutation`, `product`, `combination`, `repeated_permutation`,
`repeated_combination`, `sort!` / `sort` with a block, or `#to_ary` asked by
`flatten`), and the method frame that called it is still running. The
continuation goes back to that frame and runs again the frame's statement that
holds the call. The call then raises the method's RuntimeError ("permute
reentered", "sort reentered" ...) where ruby's C would raise it, the frame's
own `rescue` receives it, and the frame carries on with its locals as they are
now. Every such test in test_array passes, 14 of 16. Two things differ from
ruby:

- What the block had left to run after the `callcc` is not run again. In ruby
  it runs once more before the method notices the re-entry.
- If the statement holding the call did something before the call, that is
  done again.

Every other re-entry raises NotImplementedError by name. That includes
`reject`'s two tests, which must go back inside `reject`'s own loop, and any
continuation whose frame has returned. Those need the stack that was left:
Mere's stack copy (`cont_capture` / `cont_resume`, note 541 §2) is to replace
this implementation, keeping the same Ruby API.

## Reflection cannot ENUMERATE a builtin class's methods

```ruby
String.instance_method(:size)              # works
String.public_instance_methods(false).size # mere-ruby: small   ruby: ~180
```

Asking whether a builtin class has a NAME is answered (`builtin_has_meth`, and
now from the same predicates the dispatcher uses). Asking it to LIST them is
not: the per-class surfaces are written as predicates (`is_str_method` and
friends), and a predicate cannot be enumerated. The ARITY_TABLE is not a
substitute -- by construction it has no row for a method that accepts nine
arguments, so it is a lower bound on the names, not the set.

## A Struct keeps its members as instance variables, and reflection sees them

```ruby
S = Struct.new(:a, :b)
S.new(1, 2).instance_variables            # mere-ruby: [:@a, :@b]   ruby: []
S.new(1, 2).instance_variable_get(:@a)    # mere-ruby: 1            ruby: nil
```

Ruby stores a Struct's members outside the instance-variable table, so a struct
has no ivars unless the program adds some. Here each member IS an ivar, which
is what makes `S.new(1, 2).a` work at all -- and it means the two reflection
methods above answer about storage rather than about the object.

**Why it is still here.** Hiding the member names from those two methods was
tried and reverted: the struct's own readers (`#to_h`, `#[]`,
`deconstruct_keys`, and with them pattern matching) go through the same ivar
path, so the hiding made `S.new(1, 2).to_h` answer `{a: nil, b: nil}`. Half a
representation cannot be hidden from one caller and not the other.

**What fixing it would take.** A side table for members, keyed by object id,
the way `md_whole` holds a MatchData's captures -- then the ivar table is empty
for a struct and every reader goes through the side table. Two spec files
(`instance_variables`, `instance_variable_get`) turn on it.

## A bare `mere-ruby` reads stdin -- except at a terminal (closed)

```sh
echo 'puts 1' | ruby           # ruby: 1
echo 'puts 1' | mere-ruby      # mere-ruby: 1
mere-ruby                      # at a terminal: usage (ruby waits for input)
```

This entry used to record the bare invocation as a deliberate divergence,
because read_stdin blocks until EOF and there was no way to ask whether stdin
is a terminal. `fd_isatty` answers that now: redirected or piped, the program
is read from stdin as ruby reads it (all of language/magic_comment_spec's
`ruby_exe(nil, args: "< file")`), and only a person at a terminal gets the
usage line instead of a silent prompt. clitest checks both redirected shapes
with a bounded wait.

## The command line: what is still not ruby's (16 red examples in command_line/)

RUBYOPT and ruby's switches are read (`-E -K -U -0 -C -X -x -c -d -s -S`,
`--encoding`, `--enable`/`--disable` lists, `--debug`). What is left of
command_line/ after that is not about the switches:

- ~~`$VERBOSE` reads nil when nothing set it~~ -- closed: the default is false,
  as ruby's is, and run_spec.sh passes `-W0` to both sides (dash_r 9/9,
  feature 20/26 with the rest below).
- **`$LOAD_PATH` has no stdlib directories.** ruby's ends with site_ruby,
  vendor_ruby and rubylibdir, so "-I / RUBYLIB adds at the front" is asked as
  "not the last entry"; here the -I directory IS the whole path (dash_upper_i,
  rubylib: 1 each). Adding directories that are not there would cost a stat
  per require per entry, and GEM_HOME would make rubygems load every run.
- **`Gem` and `DidYouMean` exist only when rubygems is on the load path**, so
  `--enable=gems` / `--enable=did_you_mean` cannot make them defined
  (feature: 6).
- **`__dir__` is not a realpath** (Dir.pwd and File.realpath are textual
  here), so backtrace_limit_spec's `out.gsub(__dir__, '')` leaves a
  "/private" in front of every frame; the three outputs are ruby's byte for
  byte otherwise (3).
- **Switches on the shebang line are not read** (`#!ruby -w` sets $VERBOSE in
  ruby). No spec asks; -x finds the line and ignores what follows "ruby".
- **`$DEBUG` does not trace raises**: ruby prints "Exception 'X' at file:line
  - message" for each one under -d. Only the literal-site half of `--debug`
  is there.
- **A syntax error is this parser's message**: "<file>: <message>
  (SyntaxError)", without prism's annotated source.

## An alias of IO#close in a File's singleton class names nothing

```ruby
f = File.open(path)
class << f; alias_method :original_close, :close; def close = original_close; end
f.close   # mere-ruby: undefined method 'original_close' for an instance of File
```

File.open's block form closes through #close now (File.__open_blk), but the
four close examples of core/file/open_spec redefine it this way, and the alias
of a builtin inherited from IO is not found from the object's singleton
(`class File; alias_method :c2, :close; end` fails the same way). String and
Array builtins alias fine; the IO arms are reached by a different dispatcher.

## `p -1` parses as `p - 1`

```ruby
p -1        # mere-ruby: NameError (undefined local variable or method 'p')
p -1.5      # ruby: -1
x = 5
p -x        # same
```

A paren-less argument that begins with unary minus is read as binary
subtraction against the command word.

**Why it is still here.** Ruby decides this by knowing whether the name
on the left is a *local variable*: `a -b` is subtraction when `a` is a
local and `a(-b)` when `a` is a method. The LEXER now keeps that table
(`lvt_*` in m_parse.mere: scopes pushed by def/class/module and blocks,
filled by assignments, parameters, `for` targets and `rescue => e`), and
uses it for `/`, `%`, `?`, ` &`, ` ::`, ` [` and heredocs -- but only in one
direction: a name it KNOWS is a local reads as one, and any other name
keeps the old guess. `-` and `*` are still read as binary for every name.

**What fixing it takes.** Emit a space-marked ` -` / ` *` (space before,
none after) when the name before is not in the table, and read it in the
parser as the start of a paren-less argument. The risk is the table's blind
spots, which today cost nothing and would then turn a subtraction into a
call: pattern-matching variables (`in [a, b]`, `=> x`), named captures
(`/(?<x>..)/ =~ s`), `binding.local_variable_set`, and an eval string, which
is lexed with no knowledge of the enclosing scope's locals. Those would
have to be recorded first.

**What it costs today.** Nothing measured. No gem in the sample hits it;
it surfaced only in a hand-written test. `p(-1)` and `puts -1` (where the
argument is not the first token) both work.

## `require "enumerator"` is answered without checking Enumerator

`enumerator` is satisfied like `thread` and `rbconfig` — no file, no
error — because Enumerator has been built into Ruby since 1.9. That is
right in principle, but mere-ruby's Enumerator is a subset, so the
require now promises more than the object delivers. A program that
requires it and then uses a lazy enumerator will fail later, and further
from the cause than a LoadError would have been.

## YAML / Psych: event backend and measured compatibility

`psych` ships the pinned Psych 5.3.1 Ruby nodes, handlers, visitors, class loader,
scanner and public API under their MIT license (`vendor/psych`). Its parser and
emitter are implemented in Ruby here; no libyaml or native Psych extension is
linked. `libyaml_version` reports the pinned reference compatibility version.

Parser instances emit stream/document, collection, scalar, alias and location
events, with marks, tag directives, scalar styles and String/IO encoding handling.
Nodes and TreeBuilder retain the AST. The emitter accepts events or node visitors,
and supports indentation, canonical output, line width and block/flow collections.
Loader visitors enforce permitted classes/symbols and the aliases option; unsafe
loading and node transformation retain collection/object cycles and shared values.
The Struct/Data, coder, stream, merge-key and tagged-object protocols are those
of the supplied Psych visitors.

All 635 discovered upstream Psych tests pass against Ruby 4.0.9. The optional
`test_yamldbm.rb` discovers zero tests on both installed interpreters and is not
included in that count. The independent event/location gate, scalar wire tests
(29 values and five explicit styles in both directions), large native wire/store
round trips, graph scaling and 20/200 lifetime checks are separate CI gates.
Each monitored large operation has a 120-second / 2,097,152-KiB family budget.

This measures these APIs and fixtures, rather than proving all YAML productions
and libyaml diagnostics identical. In particular, identity for unboxed core values
still follows the runtime representation: equal Range literals can be treated as
the same value. This is separate from the indexed graph storage for heap objects.


## `UnboundMethod#bind_call` re-dispatches by name

`Module.instance_method(:name).bind_call(mod)` returns whatever `mod.name`
returns, including an override. In Ruby the unbound method is the
*builtin* one and sees past any `def self.name` — which is the entire
reason zeitwerk holds onto it.

`bind_call` calls back through ordinary dispatch, so for a
builtin-backed origin there is no way to ask for the builtin
specifically. Fixing it means a dispatch entry point that skips the user
method table for a known origin. Every other part of the trick works:
the unbound method is produced, binds, and returns the right answer for
a module that does not override `name`.

## `**` with a negative base agrees with ruby except in the last ulp

A negative base raised to a non-integer power answers the principal Complex
root, and a half-integer exponent (a quarter turn) is exact — `(-8) ** 0.5` is
`(0.0+2.8284271247461903i)`, not `(1.7e-16+2.82…i)`. Any other angle goes
through `cos(pi*y)`, where multiplying by pi rounds first: ruby computes the
same product to more than double precision, so `(-8) ** (1.0/3)` differs in
the last place (`1.0000000000000002` where ruby prints `1.0`). Closing it
means a two-part pi and an argument reduction, for an input shape nothing in
the sample uses.

## Tracing sees calls, returns and class bodies — not lines

`TracePoint.new(:class)` fires when a class or module body is entered, which
is the event zeitwerk watches to notice an explicit namespace — dry-logic
loads on it. `#enable`, `#disable`, `#enabled?`, `#self` and `#event` are
there; the block form of enable/disable and every other event are not.

`#enable` takes `target:` and narrows a tracepoint to one method, matching it by
name — `tp.enable(target: method(:foo))` fires for `foo` and nothing else. Ruby
matches the method *object*, so a same-named method on another class would be
told apart there and not here; `target_line:` and `target_thread:` are accepted
and ignored. A tracepoint created for an event this interpreter never fires
(`:line` most of all) enables quietly and simply never runs its block, which is
a wrong answer rather than a refusal — a program that asks "did my line tracer
fire?" is told no.

`set_trace_func(proc)` installs a tracer and fires it for **call**, **return**
and **class**, and a `TracePoint` watching `:call` / `:return` / `:class` fires
from the same place (with `#method_id`, `#callee_id`, `#defined_class`, `#path`
and `#event`). Ruby also has `line`, `end`, `c-call`, `c-return`, `raise` and
`b-call`, and passes a real line number and a Binding; here the line is 0 and
the binding is nil, because this interpreter keeps neither at run time. A
tracer that counts calls or watches classes works; one that follows lines does
not, and one that prints its events prints fewer of them.

`c_call` / `c_return` are a distinction this interpreter does not have: an attr
accessor is a C method in CRuby and an ordinary one here, so those events would
be reported for a different set of methods than ruby reports them for. They are
not fired at all rather than fired wrongly.

Both cost one map lookup while nothing is installed — per class body for
TracePoint, per method call for set_trace_func.

## An alias of a builtin Kernel method cannot be called with no receiver

`alias original_puts puts` inside `module Kernel` records that the new name
delegates to the builtin `puts`, because `puts` has no entry in the method table
to copy (it is a statement in this parser). That delegation is read when there is
a receiver -- `STDOUT.original_puts` style dispatch -- and not on the
implicit-self path, so a bare `original_puts "x"` raises NoMethodError.

Reaching the builtin *past* an override is the other half of it: the wrapper
that aliases `puts` and then defines `puts` wants the alias to reach the ORIGINAL,
which means suppressing the very override check that makes the wrapper work.
Overriding these methods works (corpus/142); keeping hold of the original does
not. `require` is not affected -- it is a real entry in the table, which is why
rubygems can wrap it (corpus/141).

## A raised exception is sometimes a pair, and a pair has no identity

`Exception#exception`, `#cause`, `#set_backtrace` and `#backtrace_locations` are
implemented (the section that stood here said the first two were absent; that
has not been true for a long time). `raise` refuses what is not an exception
(`raise true`, `raise "m", extra`: TypeError), a cause chain that would loop is
ArgumentError "circular causes", an exception the interpreter raises inside a
rescue has the handled one as its cause, a backtrace set to nil is replaced by
the next raise's frames, one given as Locations is kept as the Locations, and a
class's own `#exception` / `#set_backtrace` are called where ruby calls them
(corpus/237).

What is left is one representation. `raise "x"` does not build an object: the
exception is a class and a message, compared by value, and whatever it carries
(its frames, a backtrace set on it) is kept BESIDE it, in one slot for the raise
in flight. It is promoted to an object when it needs to carry something itself
-- a cause, frames that must survive a thread's death -- but the rescued value
and the promoted one are then two values. So ruby/spec's "re-raises a
previously rescued exception with cleaned backtrace" (a rescued pair,
`set_backtrace(nil)`, raised again in ANOTHER thread or fiber, then compared
with `==`) fails in core/thread/raise and core/fiber/raise: the copy that comes
back has frames, the one the program kept has none. Kernel#raise, which stays
in one stack, passes it.

## `encode` has no character tables, and `$?` is not set

Transcoding here works by codepoints: a string is decoded to codepoints and
re-encoded. That covers UTF-8, UTF-16BE/LE (surrogate pairs included),
ISO-8859-1 and the ASCII range of anything ASCII-compatible -- ASCII being the
one range every ASCII-compatible encoding agrees on. It does not cover the
encodings that need a TABLE: `"あ".encode("Shift_JIS")` is 2 bytes in ruby and
`Encoding::UndefinedConversionError` here. Refusing is the point; the branch
this replaced emitted the codepoint as a single byte for every target it did not
know, so `"ab".encode("UTF-16BE").bytesize` answered 2 where ruby says 4, and a
Latin-1 character "converted" to Shift_JIS by accident.

JIS X 0208 has since arrived (EUC-JP, Shift_JIS, ISO-2022-JP), and so have
tables for IBM437, ISO-8859-9/-15 and Windows-1252 as sources. Three holes
are still tables or models that do not exist here, and each is refused rather
than guessed:

- **JIS X 0212**, EUC-JP's three-byte `0x8F` plane. `"\u00fc".encode("EUC-JP")`
  is `"\x8F\xAB\xE4"` in ruby and UndefinedConversionError here, and such a
  character read from EUC-JP is one unknown character. Four examples of
  core/string/encode (`encode("euc-jp", "ibm437")`) and one of sprintf/% (`%c`
  of 0x8FABB1 compared with `"é".encode("EUC-JP")`) are this.
- **The other single-byte code pages** as targets (Windows-1251 and friends):
  the sprintf/% example that builds `"Ђ".encode("windows-1251")` stops there.
- **Emacs-Mule** has no validity model, so `encode(invalid: :replace)` and
  #scrub leave its broken bytes in place (ruby writes "?").

A command literal and `system` do run the command (Mere's `run`, through a file
for the output, since `run` answers with the exit status). Two limits: `$?` is
not set, because there is no Process::Status here, so code that reads
`$?.success?` gets a NoMethodError on nil rather than an answer; and `system`
answers false both for a command that ran and failed and for one that could not
be executed, where ruby answers false and nil. On the Wasm host `run` is 127 by
construction, so a browser sees every command as not found -- which it is.

## `File#fileno` refuses: there is no descriptor to report

A File here is a path, a mode, a read position and a write buffer; the host
interface reads and writes whole files. `fileno` therefore has nothing to
answer, and it raises NotImplementedError rather than inventing a number --
the same choice the UNIX sockets make. `flush`, `sync`, `sync=`,
`tty?` and `isatty` are real: the buffer exists, so flushing it is a real
operation, `sync = true` makes each write flush, and a file is not a terminal.

sidekiq-pro and devise ask for `fileno` when they are loaded without a CRuby
stdlib on `-I`, and stop there.

### What a descriptor would buy, counted twice

The obvious reading of this entry is that `core/io` is weak BECAUSE of it, and
that adding real descriptors is the way out. That is a claim about how many
rows a descriptor moves, and it is countable.

**First count, before any of the work.** Of the 43 IO names this did not
answer, 19 needed a descriptor and 24 needed only a path and a position. The
35 diverging files split the same way: 15 a missing method, 8 the explicit
refusal above. So a descriptor was worth about eight rows -- and it changes the
model, since descriptors and whole-file buffering do not coexist and every read
and write path would be rewritten to get them.

So the 24 went first, and MATCH moved 45/81 to 48/81 with the missing-name rows
falling 15 to 9 and the absent-name count 47 to 18.

**Second count, after.** Of the 33 rows left, ten are reachable by a
descriptor and seven have nothing to do with one:

| rows | what they need |
|---|---|
| 6 | `IO.popen`, `IO.pipe`, `IO.select`, `#pid`, `#close` clearing `#pid`, and the duplex `#close_read`/`#close_write` -- these need PROCESS SPAWNING and READINESS WAITING, not a descriptor. A descriptor is necessary and nowhere near sufficient |
| 4 | `IO.sysopen`, `#read_nonblock`, `#write_nonblock`, `#dup` setting a new descriptor -- a descriptor alone does answer these |
| 7 | `#path`, `#pos` resetting `#eof?`, `#stat` / `#readpartial` raising IOError on a closed stream, and File.open taking a `#to_path` object -- reachable today |

⚠ **So the descriptor is worth FOUR rows on its own.** The six that look like
its neighbours are a `fork`/`exec`/`poll` project wearing a descriptor's
clothes, and that is a larger piece of work than rewriting the File model, not
a part of it.

**The conclusion, which is the point of counting twice:** a descriptor is not
the next task, and it is not a task at all until `popen`/`pipe`/`select` is
something this interpreter means to have. Then it is decided together with
them. On its own it is four rows for a rewrite.

## A block's own `&b` parameter used to bind nil, and the comment said why

`proc { |x, &b| b.call(x) }.call(7) { |v| v + 1 }` is 8 in ruby and was
NoMethodError on nil here, because the binder set a block parameter to nil with a
comment stating that blocks are not re-passed through block params. They are, and
the mechanism the comment implied was missing -- capturing a block as a real Proc
-- was already there, three hundred lines away, in the binder for *method*
parameters. **A comment that explains why something is not done outlives the
reason**, and it is read as a decision rather than a gap.

That was also the whole of the `Method#to_proc` gap: the Proc it builds forwards
`(*args, &blk)` to the method, so with the block parameter bound
`method(:m).to_proc.call(5) { }` reaches m's yield. The Proc also answers the
METHOD's arity and is a lambda, where the forwarder's own `*args` would say -1
and false -- kept in a side table rather than by rewriting the forwarder.
`corpus/153` covers all of it.

## Corpus programs must be self-contained

Two were not, and both hid a real problem rather than causing one:

- `76_zlib.rb` read a zlib stream from `/tmp` that an earlier ad-hoc run had
  left there. When `/tmp` was cleared the gate stopped at that program — with
  `set -e`, silently, so `run_corpus.sh` reported the seventy-five programs
  before it and exited non-zero. The stream is inline now.
- `88_utf8_names_and_toplevel_const.rb` printed a non-ASCII symbol, and
  `Symbol#inspect` escapes those when the default external encoding is not
  UTF-8 — so the expected output depended on the shell's locale rather than
  on the interpreter. It compares bytes now.

A corpus program may write into `/tmp`, but it must create everything it
reads and delete it afterwards.

## `caller_locations` answers with one frame, even at the top level

mere-ruby keeps no call stack. `caller` is `[]`, and `caller_locations`
returns a single `Thread::Backtrace::Location` for the file being executed,
with `lineno` 0 — which is what activesupport's `mattr_accessor` passes to
`module_eval`. `caller_locations` now answers one Location per frame, built from
the same per-depth arrays `caller` reads, and a Location prints as the frame it
names. It used to answer a single location with an empty label and lineno 0, and
its comment said there was no call stack and no line tracking to build them from
-- true when written, and untrue since the frames and the line markers landed:
`caller` was updated and this was not. A Location's printed form has to be
answered TWICE, in the dispatcher and in the value printer, because an element
inside an array goes through the second one (`Encoding` and `MatchData` are in
the same position).

There IS a call stack now: `caller` answers real frames, formatted as the
reference ruby writes them, an uncaught error names `file:line:in 'meth'`, and
`Exception#backtrace` answers the frames of the raise.

**Every frame has its label now (2026-09-29).** A block is a frame, labelled
where it was WRITTEN (`block in Object#m`, `block (2 levels) in <main>`,
`block in <class:K>` for a define_method body); a class body is `<class:K>` /
`<module:M>` / `singleton class`, a required file `<top (required)>`; and a
builtin is a frame too, named after the class or module that DEFINES it, which
is not always the receiver's: `1.then { }` runs in `Kernel#then`,
`[1].inject { }` in `Enumerable#inject` with `Array#each` under it, and a
builtin's refusal has the builtin on top (`Integer("z")` raises in
`Kernel#Integer`). The owners come from ruby's own reflection
(tools/gen_owner_table.rb writes m_owners.mere); `Method#owner` for a builtin
reads the same table. A block's label is computed when a backtrace asks, from
the frame's env -- building it at every block call was a string per iteration.

What is still not a frame: a builtin that calls back into Ruby WITHOUT a block
(`sort`'s `<=>`, `Integer()`'s `to_int`) -- only the block-taking ones push
one, and a refusal names its builtin after the fact; the internal frames of an
Enumerator chain (`[1].each_with_index.map { }` is `Enumerable#map` alone
here, where ruby has `Array#each`, `Enumerable#each_with_index` and
`Enumerator#each` under it -- an Enumerator here collects its values rather
than re-running its source); and a builtin that mere-ruby implements in its
Ruby prelude shows the prelude's own frames. And a backtrace belongs to the raise that is
IN FLIGHT: the built-in exception representation is a class and a message with no
identity, so there is nowhere on it to keep a copy. The frames live in one slot,
answered for the exception in `$!`; an exception that was rescued and put aside
answers nil rather than another raise's frames. Capturing them costs 4-6% on an
ordinary program and 9% on one that raises in a loop -- measured, not guessed,
and the reason a lazy capture is impossible is that the frames are overwritten
by whatever the handler calls next.

`Bundler.setup` answers what ruby answers now, and `bundlertest/run.sh` has no
recorded divergence left: reading the Gemfile, resolving it, building the
definition and setting up the load paths all agree, with the same rubygems and
bundler on both sides.

**2026-09-03 update.** For two weeks the whole harness read FAIL with
`Illformed requirement [""]`: a collection during the rubygems preload blanked
the interned frozen strings (`"lit".freeze`) because their table was not a GC
root, and bundler's gemspec is exactly a file of `"...".freeze` literals that
gets loaded twice. Fixed by rooting the table (and the four others
`tools/gc_roots_check.sh` found the same way); the gate now runs that check.
**2026-09-04, second update.** With the reference at ruby 3.4.9 the `versions`
divergence retired itself -- both sides answer the same bundler now -- and a
new one took its place, one step further in. Bundler 2.6.9 does
`require "bundled_gems"` inside `rescue LoadError`, a Ruby 3.3+ path 2.4.10
never took; mere-ruby cannot load that file and raises NoMethodError, which
the rescue does not catch, so `Bundler.setup` raises where ruby answers `:ok`.
Reading the Gemfile and building the definition still agree.

Two different things would each unblock it: raising LoadError for a file it
cannot load, which is what bundler is written to expect and would let it carry
on; or loading the file, which is the real answer. The first is not a fix for
the second -- a LoadError there means `Gem::BUNDLED_GEMS` does not exist and
bundler simply skips the warning it wanted to give.

**2026-09-05, third update: the last step agrees, and `bundlertest/run.sh` has
no recorded divergence left again.** Moving the reference to ruby 4.0.6 (whose
bundler is 4.0.16) broke `setup` three times over, each one a different fault
in this interpreter rather than a boundary:

1. Every step, `dsl` included, failed on `require "bundler"`. RubyGems 4's
   vendored uri writes `class << self; EscapedChars = "..."; def escape(name)
   ... EscapedChars`, and a method defined in a `class << self` body could not
   see a constant that body defined -- the body could. `register_class_sng_in`
   never set the lexical scope that `register_class_v` records for a `def`, so
   the methods carried the ENCLOSING class's scope.
2. `Bundler.setup` then raised `undefined method 'missing?' for an instance of
   Array` from bundler's materialization. Bundler sorts platform candidates
   through rubygems' `matching.sort_by.with_index {|spec, i| ... }`, and
   `with_index` answered `[spec, index]` PAIRS: it materialised the elements
   and re-ran the source method over pairs, where ruby calls the source once
   with the block wrapped in a counter. The same two phases truncated every
   short-circuiting source (`[3,1,2].find.to_a` was `[3]`, because the walk
   that materialises has to answer something and an Array is truthy).
3. `bundled_gems.rb` reads `RbConfig::CONFIG["rubylibdir"]` and appends "/" to
   it. This interpreter's RbConfig is a stand-in with the handful of keys
   libraries actually read, and that was not one of them, so the answer was
   `nil + "/"`. `rubylibdir`, `rubyarchdir` and `DLEXT` are derived from the
   same prefix now.

## A Range walks integers and strings, and nothing else

A Range holds its bounds as values, so `("a".."e")`, `(1.0..2.0)`, `(1..)`
and `(..5)` are all Ranges with the bounds that were written. Comparison —
`cover?`, `include?`, `===`, `min`/`max`, `size` — works for any bound that
answers `<=>`. *Enumerating* one is the narrower thing: `each`/`to_a`/`map`
walk an integer range or a string range (by `succ`), and any other element
type raises `TypeError: can't iterate from …` rather than calling the
object's own `succ`. A Date range, which ruby enumerates, is the case this
excludes.

## `Object#methods` lists only the methods defined in Ruby

`1.methods`, `nil.methods`, `[].methods` answer with the methods *defined in
Ruby* on the receiver's class chain — the builtins are branches in a
dispatcher, not entries in a table, so they cannot be enumerated. The call
answers rather than raising, which is what code like rubocop's
`nil.methods - Object.new.methods` needs; the answer is a subset rather than
a wrong shape. A plain object's `methods` is complete, since all of its
methods are Ruby-defined.

## `puts` and `raise` cannot be local variable names

Every other command word can (`require = ...`, `include = ...`,
`attr_accessor = ...`), but these two are treated as reserved words by the
lexer and the expression parser, so `puts = 1` is a parse error where Ruby
assigns. No installed gem does it — the tree was searched before the two were
left out. Fixing it means letting them read as ordinary identifiers in
expression position, which is where their statement syntax is decided.

## A block sees a local that is assigned only after it, lexically

```ruby
b = proc { r = 5 }
r = []
b.call
p r        # ruby: []   mere-ruby: 5
```

In ruby `r` inside the block is the block's own local: when the block was
parsed, no `r` was in scope, and a later assignment in the enclosing scope does
not reach back into it. mere-ruby decides a block's locals when the block runs,
not where it was written, so by then the outer `r` exists and the block writes
it. It is one example of core/enumerator/initialize_spec ("accepts a block").
Fixing it means recording, at each block, which names were in scope where it
was written -- a change to how every block binds, so it is left until it can be
made on its own.

## The regex engine has no true subroutine calls

`\g<name>` is implemented by INLINING the named group's pattern at the call
site, which is what ruby's RFC3986 URI pattern needs and what makes
`require "uri"` work here. The copy captures under the called group's number
(so `(?<foo>foo.)bar\g<foo>` leaves foo at what the call matched, as onigmo
does); the groups INSIDE the copy are shy. A group that calls itself would
inline forever, so genuine recursion — `(?<p>\(\g<p>*\))` for balanced
parens — is not supported, and neither is a backreference to another
recursion LEVEL: `\k<a+0>` is the plain `\k<a>`, `\k<a+1>` / `\k<a-1>` are
refused as unsupported (RegexpError). Real subroutine calls need a call stack
in the VM, and levels need captures kept per call. Two examples of
language/regexp/subexpression_call_spec.

The warnings onigmo prints while it parses a pattern are not printed: "nested
repeat operator '?' and '+' was replaced with '*'", "redundant nested repeat
operator", "character class has ']' without escape". The patterns themselves
match as ruby's do. One example of language/regexp/repetition_spec
(`{0,1}+` must complain).

A MatchData holds 64 capture groups (ruby exposes only `$1`..`$9` as globals,
but `m[10]` and `m[:name]` are answered up to 64). A pattern with more than
that silently keeps the first 64.

## `openssl`: native OpenSSL 3 and portable ASN.1

Native builds link OpenSSL 3's `libcrypto` and `libssl`. RSA/DSA/DH/EC and
EVP keys, PEM/DER and encrypted keys, signing, encryption and key exchange,
X509 names/extensions/certificates/requests/CRLs/stores, and real TLS sockets
are implemented. TLS supports nonblocking handshakes and I/O, certificate and
hostname verification, SNI, ALPN, client authentication, sessions and callbacks.
Digest, HMAC, KDF, Provider and Cipher use native provider contexts, including
AEAD modes. Available algorithms and protocol versions depend on the linked
OpenSSL installation and its providers.

ASN.1 encodes and decodes DER/BER, including constructed and indefinite values,
OIDs, high tags and traversal. BN supplies conversion and native arithmetic.
In Wasm the ASN.1 codec and BN conversions remain available, together with
portable Digest/HMAC and AES CBC/ECB. Provider-backed operations raise
`NotImplementedError`. The portable AES implementation uses table lookups and
is not constant-time. The playground reserves a 512 MiB Wasm heap before
running the prelude and libraries; each run starts with a fresh instance.

The measured selection (`unittest/openssl_files.txt`) contains 593 tests in
all 32 nonempty Ruby 4.0.9 files: 591 MATCH, zero RED, two shared FIPS skips
on macOS (OpenSSL 3.6.3) and Linux (3.5.7). PKCS12, PKCS7/S/MIME, OCSP,
Timestamp and Netscape SPKI use genuine native operations and pass all 93
previously remaining tests. Independent reference Ruby checks cover signatures,
encryption, trust, purpose, expiry, nonce and tampering in both directions.
OpenSSL 3.0 also passes the native ABI and format checks. Engine discovers
zero tests on the reference; zero discovery is not counted as success.
See `openssl-plan.json`, `openssl-completion-plan.json`, and
`unittest/openssl_baseline_coverage.tsv` for scope and baseline.

Real HTTPS and gem-load measurements are in `gemtest/latest.json` and
`gemtest/https_latest.json`. Bundled/external Net::HTTP, direct SSLSocket and
Excon pass trusted HTTPS and negative trust/hostname checks. Implicit
`Exception#set_backtrace` dispatch from a custom initializer is fixed and has
an independent regression. Reference Excon's earlier localhost EPIPE was
isolated by using the fixture's explicit IPv4 endpoint while retaining verified
hostname and SNI; blocking reference Excon also passed.

URI, Timeout, Net::Protocol, Net::HTTP, OpenURI and Resolv are now bundled from
pinned sources, along with net/ftp and resolv-replace. The selected upstream
network tests and independent DNS/TLS peers run on macOS and Linux. The
Win32Config file discovers zero tests on those references and is not counted
as passing. See `network-stdlib-plan.json` for platform skips and coverage.
Wasm supports URI and DNS/IP value codecs, without socket/DNS transport or
native TLS. Nonzero asynchronous Timeout explicitly raises NotImplementedError
on its non-suspending target; zero/nil blocks work. The actual browser host
reserves 512 MiB for the expanded runtime and network value checks.

Native handles are typed, generation-checked and owned by Ruby objects.
GC releases native resources directly. Worker threads run OpenSSL operations
and rendezvous with Ruby callbacks on the VM thread; callback StoreContexts
become invalid when the callback returns. Destructors do not call Ruby.
Provider messages are bounded to 64 MiB, ASN.1 nesting to 512 levels, and
scrypt allocation to 128 MiB. Session-removal notifications retain at most
4096 events per context between drains. The VM's conservative C-stack scan
can retain unreachable Ruby objects; the memory gate measures bounded growth
without disabling that scan, and checks native ownership separately.

Build with `sh tools/build.sh` after installing OpenSSL 3 development headers,
or set `OPENSSL_PREFIX`. Run `python3 unittest/openssl_provider_check.py`,
`python3 unittest/openssl_asn1_check.py`, `python3 unittest/openssl_formats_check.py`, and
`python3 unittest/openssl_memory_check.py --output /tmp/openssl-memory` for
independent provider, wire and lifetime checks. The memory output directory
must not already exist.

## `socket`: the addresses are whole, a socket is what the fd primitives reach

The ADDRESS half of CRuby's ext/socket is data, and it is all here: `Addrinfo`
keeps the sockaddr as the C struct's bytes, its readers and predicates and
`inspect` are raddrinfo.c's, `Socket::Option` and `Socket::AncillaryData` are
their structs, and `Socket::Constants` is the pinned reference's table in
mkconstants.rb's order. ruby/spec's addrinfo, option, ancillarydata and
constants directories went from 0 of 64 files to 64 of 64 on that alone.

The SOCKET half is what the runtime can do with a `struct sockaddr *`, which
no extern here can spell. Since compiler v0.1.555 it keeps the sockaddr on its
side -- an address crosses as text, the family as a name -- and binds, listens
on a chosen address and answers getsockname / getpeername itself:

- **A socket is an IO.** `BasicSocket < IO`, and a socket's stream methods
  are the prelude's descriptor layer -- the read buffer, write buffer and
  readiness loop an `IO.pipe` end has -- over fd_read / fd_write of the
  descriptor the tcp functions hand out (they are plain descriptors). A
  refused read or write carries the errno the runtime kept (fd_last_errno),
  so a connection the peer RESET is Errno::ECONNRESET and a refused write is
  whatever the kernel named -- for pipes and files too, since the layer is
  shared. The messages are the class's own text; ruby's sometimes add the
  call site (`@ io_fillbuf - fd:11`), which is not reproduced.
- **TCP, either family.** `TCPSocket.new` resolves IPv4 and IPv6 on native
  workers and polls nonblocking connections while yielding to Ruby threads.
  It enforces open, resolution, and connection deadlines, binds a requested
  local address/port before connecting, and supports the resolver delay/error
  controls used by Ruby's socket tests. Fast fallback prefers IPv6 within a
  50 ms resolution window and starts another attempt after 250 ms; disabling
  it serializes connection attempts. Resolver workers own libc data only and
  release it when a cancelled resolution eventually returns. `Socket#connect`
  still uses the older blocking `tcp_connect` path. `TCPServer.new` uses
  tcp_listen_at, which is init_inetsock_internal's loop: every AI_PASSIVE
  answer in turn gets socket(2), SO_REUSEADDR and bind(2), the first that
  binds is the listener, and a refusal is the Errno the kernel named
  (EADDRINUSE, EADDRNOTAVAIL, EACCES) with ruby's message. So
  `TCPServer.new("localhost", 0).addr` is `::1` where ruby says `::1`, and
  either family takes a chosen port.
- **getsockname / getpeername are the kernel's own** (sock_local_addr /
  sock_peer_addr). They were read from outside -- lsof(8) on macOS, /proc on
  Linux, about 35 ms a socket -- before the runtime could ask.
- **UDP supports addressed datagrams.** `UDPSocket#send` accepts host/port,
  packed sockaddr, and Addrinfo destinations; `#recvfrom` reports each packet's
  actual sender. The native sendto/recvfrom helpers preserve the socket's
  descriptor and binding, pass flags to the kernel, and carry binary and empty
  packets. `MSG_PEEK` leaves the datagram queued; short receives discard its
  remainder. Zero-length receives retain the host kernel's behavior.
  `UDPSocket#connect` still replaces the underlying descriptor, so preserving
  a prior binding across connect remains unsupported. Generic `Socket` and
  `IPSocket` datagram paths retain their existing limitations.
- **UNIX sockets** need a sockaddr_un for connect(2) and bind(2) and an array
  for socketpair(2); they raise NotImplementedError. `Addrinfo.unix` and
  `Socket.sockaddr_un` are data and work.
- **`Socket#bind` is bind(2)**, and `#listen` is listen(2) on the same
  descriptor. A connect after a bind is still the runtime's own socket (see
  below), so a chosen local PORT for a connect is refused by name and a
  local address the kernel did not choose is refused after the fact rather
  than reported as bound.
- **Socket options are read, not applied.** setsockopt(2) / getsockopt(2)
  take a pointer; `#setsockopt` checks its arguments as ruby does and changes
  nothing, and `#getsockopt` is missing (tcpserver/new_spec's SO_REUSEADDR
  example is an ERROR for it). SO_REUSEADDR itself is set by the runtime on
  every TCPServer, as ruby sets it.
- **A read waits in IO's readiness loop** (the socket is non-blocking, as
  every ruby 3 socket is), so under the thread scheduler the peer runs while
  a reader waits (a bare read(2) would stop the process).
- **`connect` hands back a new descriptor.** The runtime's connect functions
  make their own socket, so `Socket#connect` and `UDPSocket#connect` close the
  one `new` made and carry the new one: `fileno` can change across a connect.
- **Name resolution is the "files" half of the C library**: numeric hosts
  (inet_pton, then inet_aton's forms), /etc/hosts and /etc/services, with
  macOS's result order (DGRAM before STREAM, IPv6 before IPv4). There is no
  DNS client, so a name only DNS knows is "nodename nor servname provided, or
  not known" from `Addrinfo.getaddrinfo` -- while `TCPSocket.new` of the same
  name, which resolves inside the C runtime, connects.
- **The constants and the sockaddr layout are macOS's** (AF_INET6 = 30,
  sin_len first), as fcntl's are. What reaches the kernel is translated
  (socket(2) is asked for AF_INET6 as 10 on Linux), but a Linux program
  printing `Socket::AF_INET6` sees 30.
- **A connect cannot be given a deadline**: the runtime's connect(2) blocks.
  A timeout of zero is answered without connecting (no connect completes in
  no time; ruby's own nonblocking connect times out on it even over
  loopback), and a positive one is not enforced -- the kernel's own connect
  timeout applies.
- SIGPIPE is ignored from the first socket on (sigignore(2)), so a write to a
  peer that has gone is Errno::EPIPE rather than the end of the process.
  Before, only a program that had run tcp_listen got that.
- setsockopt reads and checks its arguments as ruby does, and does not apply
  them (setsockopt(2) takes a pointer); getsockopt, recvmsg and sendmsg are
  missing for the same reason.

## `bigdecimal` is not implemented

`require "bigdecimal"` is a LoadError: it is a C extension, and a faithful
BigDecimal needs arbitrary-precision integers, which mere-ruby does not have
either. A Float-backed stand-in would load and then answer arithmetic
questions wrongly, which is worse than not loading — so it is left out. This
is where devise stops, having loaded activesupport, i18n, concurrent-ruby and
its own Concerns first.

## Integers wider than int64 were a different value with fewer methods

Fixed, and worth recording because of the shape rather than the bug. An integer
that does not fit in an int64 is held as a decimal string (`VBig`) rather than a
machine word, and the arms that handle it were written one at a time:

| | `2**62` | `2**63` and up |
|---|---|---|
| `+ - * / % & \| ^ even?` | worked | worked |
| `>> << ~` | worked | **"type error"** |
| `bit_length` `digits` `to_r` | worked | **"undefined method"** |

`1 << 64` was worse than either: it returned **0**, and `1 << 63` returned a
negative number, because the native shift wraps at 64 bits. A wrong answer with
no error is the one failure a corpus cannot catch, and nothing in a program that
stays under 2**63 can produce it.

Two things came out of fixing it:

- **Shifts are arithmetic, so they are arithmetic.** `x << n` is `x * 2**n` and
  `x >> n` is `x` floor-divided by `2**n`; the bignum divide already floors, so
  `-1 >> 1 == -1` follows without a special case. The native path is kept, but
  guarded by a **round trip** (`shr_int (shl_int x n) n == x`) rather than by a
  hand-written bit bound -- a bound would be a claim about where the shift
  overflows, and the round trip is a check of it.
- **`divmod` already had its wide arm.** The mechanism existed and had been
  applied once. That is the same shape as the self-referential containers below,
  and it is worth looking for the OTHER arms whenever one is written.

`corpus/159_wide_integers_and_cycles.rb` pins the boundary from both sides.

## A container that contained itself died in three of four places

Fixed. `[1, [...]]` printed correctly, and the same cycle:

- in a **hash** ran the stack out (`{:x=>{...}}` is what ruby prints)
- through **`Array#hash`** ran the stack out
- through **`Array#<=>`** ran the stack out

One guard, `insp_seen`, written once for arrays inside the printer, in a file
with two printers and two other walks that recurse through the same values.

The interesting part is the key. Array handles come from one counter and hash
handles from another, both starting at zero, so a guard keyed on the bare
integer would have made "array 3" and "hash 3" the same entry -- and an array
that merely sat inside hash 3 would print `[...]`. The key carries the kind
(`a3` / `h3`), and the corpus program checks the case that would have caught it.

The non-printing walks use their own map rather than sharing the printer's: a
mark left by an inspect in progress would make a hash computed underneath it
return the cycle constant instead of the real value.

## A method call costs ~9 KB that is never given back

The interpreter allocates in a region it never reclaims, so **memory is linear
in the number of calls executed** — 100k calls is 0.9 GB, 200k is 1.8 GB, 400k
is 3.6 GB (`bench/alloc_per_call.sh`). Definitions are cheap by comparison:
1600 classes with two methods each is 0.06s and 25 MB.

What that 9 KB is made of, measured with `bench/alloc_sites.sh` (2026-08-20):
**240 allocations per empty method call, 7.4 KB of them requested**, and 19 in
every 24 are 32 bytes or smaller. It is not one big allocation that could be
made lazy -- it is hundreds of small ones, so reclaiming any of it means
reclaiming *objects*, which is a garbage collector or reference counting rather
than a tweak. A bare block iteration is 130 allocations and 3.7 KB, so the frame
machinery is most of it either way.

### What that costs the record: two spec files pass 6 GB (2026-09-22)

The sweep caps a spec run at 6 GB (`mspec/rss_guard.sh`), and two files reach
it where ruby needs megabytes:

| file | what it does |
|---|---|
| `core/module/define_method_spec.rb` | defines methods in a loop — the 9 KB above, times the loop |
| `core/enumerator/lazy/to_enum_spec.rb` | drives a lazy pipeline far enough to pay it per element |

⚠ Both are recorded as **SLOW**, not CRASH, and the distinction is the point:
the interpreter does not abort, the HARNESS stops it. Their rows in
`mspec/tags/` name which bound answered. ⚠ And both sit on two thresholds at
once — over 25 CPU-seconds AND over 6 GB — so which bound reaches them first
varies between runs. They are the two rows that keep the parallel sweep from
being byte-reproducible; see LOOP.md.

This is not a separate defect. It is the section above, observed from the spec
suite instead of from a benchmark, and it closes when the allocation per call
does.

One tempting shortcut was measured and does NOT work: the region doubles its
block size and abandons the previous block, so the waste looked like it might be
the 2x between 7.4 KB requested and ~9.5 KB resident. Capping the growth at 8 MB
changed 400k calls from 3.947 GB to 3.958 GB -- nothing. The resident bytes are
the requested bytes; there is no packaging to win back.

That is the whole of the rubocop timeout. `require "rubocop"` is ~250 files
and some millions of calls; it reaches tens of GB (117 GB peak footprint on a
ten-minute run), the machine starts faulting for every access, and the gem
gate's 120-second bound reports `TIMEOUT`. For a library that does finish,
`rubocop-ast` is CRuby 0.3s / 50 MB against mere-ruby 4.5s / 3.2 GB — 15× the
time and 64× the memory.

A profile of the slow load spent half its samples in `strcmp`. Half of that
turned out to be a cause rather than a symptom: the C backend emitted a fresh
region copy of every string literal *at every evaluation*, so each `str_eq
name "..."` in the dispatch chains allocated and memcpy'd before comparing.
Making literals static constants (Mere v0.1.258) took 32% off both time and
memory here; memoizing the ancestor chain took a little more. What is left is
the allocation that is inherent to the design above.

Two earlier readings of this were wrong and are worth recording. It is not
superlinear in the number of definitions (definitions measure linear and
cheap). And `racc/cparse` did not take 61 seconds — a require that *raises*
never returns, so a trace that closes files on return charges everything after
the raise to it; `bench/require_trace.rb` closes them in an `ensure`.

**A region per call is not the fix, and that was measured rather than
reasoned.** Wrapping every method body in `region R { }` reclaims **6.4%** of
what a call allocates: Mere's `map_new` and closure environments take the
default region explicitly, so the frame — the biggest thing a call builds —
never lands in the block region at all. Patching the generated C so both
follow the *current* region raises it to **17%**.

The other 83% is writes into global maps, and those are the Ruby heap: the
string / array / hash / object stores, which every value lives in and which
outlive any call by construction. No call-scoped region can reclaim them.
Reclaiming them means collecting the stores — reference counting or a GC over
the store maps — which is a different and much larger piece of work than the
escape analysis a per-call region would have needed.

So the honest statement is: allocation per call is now within ~2× of what a
tree-walking interpreter of this shape costs, and the remaining factor is that
**nothing is ever collected**, not that temporaries are held too long.

**2026-09-03 update.** The numbers above are from before the frame pool, the
statement/iteration regions and the store collector (Aug 2026); the section is
kept because the reasoning in it is still how this is measured. Where it stands
now, from `bench/block_env.sh` (400k iterations, region allocator's own
counters -- peak RSS at this scale is not reproducible run to run):

| program | default-region bytes | held by the loop statement | RSS slope |
|---|---|---|---|
| `while` + method call | 40 MB | 1 MB | 300 B/iter |
| `n.times { f(x) }` | 69 MB | 66 MB | 317 B/iter |
| CRuby, either | -- | -- | flat at 34 MB |

Still linear, but the slope of the block loop came down from 1121 B/iter in
one day of named changes: block envs now come from the frame pool and give
their `lv_up` entry back (`blk_env_get` / `blk_env_put`), parameter binding
and the body run in their own regions, and the per-call / per-statement
bookkeeping (`cur_pos`, `struct_ctr`, `call_lines`, `live_frames`, the
`call_*_s` names, run_block's ok-flag) stopped boxing scalars into the default
region -- `bench/def_maps.sh` had charged 260 of 302 MB to those eleven maps.
What remains is named in `bench/README.md`: ~165 B per block invocation held by
the iterator's enclosing statement until the loop returns (a `while` gets a
region per iteration, a block loop does not -- except, since note 272, the
iterators that throw the block's value away: each, times, upto, step and the
combination family run each turn in a region of their own, because the value
kept there was read by the collector's stack scan and kept every proc a
`n.times { proc { } }` made), and the collector's trigger,
which watches the object stores and so never fires for a loop that allocates
only frames.

### What the language allows (measured, `bench/reclaim.sh`)

**A container created inside `region R { }` IS reclaimed with the block.** A
million such blocks, each building a Map with a key and a value:

    init=2  bytes=5242880  acquire=1000000  release=1000000

The region is acquired and released a million times, reused every time, and the
region allocator asked malloc for 5 MiB in total. The map, its keys and its
values go with the block.

**This corrects the opposite conclusion recorded here earlier**, and the way it
was wrong is the useful part. Those probes measured peak RSS, and peak RSS grew
linearly with the iteration count -- so the report said "a Map created inside a
region block is still there when it exits". What actually grew was the STACK: a
region block in a recursive function's body stops clang turning the self-call
into a loop (the C codegen says so in its own comment), so the recursion keeps
about 250 bytes a frame. Three probes separate it:

| probe | peak MiB | what it says |
|---|---|---|
| a recursion that allocates nothing | 1 | the tail call IS optimized when nothing interferes |
| the same plus 1M strings, no region block | 162 | strings in the default region stay |
| the same with a region block and a Map | 247 | heap is 5 MiB (above); the rest is stack |

**Peak RSS cannot answer "was this reclaimed?"** — it answers "how much did the
process hold", which sums a reclaimed heap and an un-optimized stack. The harness
now reads the region runtime's own counters, which is the measurement that can.

(2026-08-22 correction: the "~250 bytes a frame of stack" attribution above was
itself wrong. Those probes format a string per iteration, and each format leaked
its asprintf buffer -- the v0.1.294 leak below. With the leak fixed, the
region+Map probe peaks at **1 MiB**, not 247; and a region block in a 10M-deep
tail recursion runs in the default 8 MB stack with a 1 MiB peak, so the
self-call stays a tail call. The numbers in the table above are of their date.)

What is still true from the earlier round: `map_delete` and overwriting a key do
not give memory back **within a living container** (231 MiB after a million
set-then-delete pairs, zero entries left), and the handle scheme forbids deleting
anyway, since `arr_new` takes its id from `map_len arr_store`. And the frame is
still the bigger half of what this interpreter leaks: 200k plain method calls
cost 2588 MiB while adding nothing to any store.

But the conclusion that follows is the opposite of the earlier one. **Reclamation
does not wait on new language support.** A per-call `region R { }` in the
interpreter's own source would put the frame's `map_new` in that region -- the
typer binds a container created inside a block to the block's region, the way it
already does for `strbuf_new` -- and the block would hand it back. A prototype was written, and it does not compile yet -- for two reasons that are
worth more than a working patch would have been.

**A frame has two lifetimes, and the typer said so.** Wrapping `run_meth`'s body
in `region CALL { }` fails with `expected &__heap unit, got &CALL unit` on the
frame binding: a `define_method` body's frame is a child of the scope the block
was written in, so a closure reads it after the call returns and it has to live
as long as that closure; an ordinary method's frame is reachable only while the
call runs. They were one `if` with two branches, and the language refused to give
them one type. Written the other way round -- one lifetime for both -- a closure
would be reading a freed region.

**A shared helper cannot be region-polymorphic inside a recursive group.** Split
the two lifetimes into two branches and give them a common `run_meth_in frame
...` and the same error moves to the call: the helper's frame parameter unifies
with `__heap` from the first branch. Annotating it `Map['r, str, Val]` does not
help. `let rec ... and ...` is monomorphic in its own group, and this interpreter
is one enormous group.

**And closure environments always take the default region.** In the generated C
there are 2558 references to the default region against 1346 to the current one,
and **2548 of those are closure environments** -- so even with the block in
place, every closure the body builds would stay. That is consistent with the
older measurement: patching the generated C so `map_new` follows the current
region reclaimed 17%, and the rest is mostly these.

One of those two landed upstream and was then measured here, which changed what is
left. Closure environments now follow the current region and carry a copier that
lets them leave one -- so a region block in this interpreter's own source can
reclaim what it allocates.

A region **per statement** (every statement of a body but the last, whose value is
discarded) was tried, and it works: it needs no region-polymorphic helper, because
a statement creates no frame. Measured on 200k plain method calls it was **1181
MiB against 1358-1996 before, and the same number three times out of three** --
bounding what is live is what makes peak RSS repeatable, which is worth as much as
the megabytes -- and it was FASTER, 1.16-1.20s against 1.43-1.58s, because less
allocation is less page faulting. A block-storing loop went 1068 to 651 MiB.
corpus stayed at 157/157.

**It is taken.** Getting there corrected two claims of mine, and the corrections
are the useful part.

The first attempt attributed the cost to the closure struct growing from two
pointers to three -- a closure is passed by value through every frame of this
interpreter's dispatch, so that is a real per-frame cost, and `ld` caps
`-stack_size` at 512 MB on arm64 with this interpreter already there. Upstream
then moved the copier into a header on the env, so the closure is two pointers
again for every program. **The pair still overflowed**, so the third pointer was
not the cause, or not the only one.

What the pair actually is: `Thread.new { while true; // =~ "" end }` plus a regex
loop, and its outcome depends on WHICH LIMIT TRIPS FIRST -- the interpreter's
50M-iteration step budget or the native stack. It flips on changes that have
nothing to do with either: the same source at `-O1` overflows and at `-Os` does
not. It is a canary sitting on the line, not a signal about a change. Recorded
here so the next person to see `err=59` does not read it as a fresh regression:
**bootstraptest is pass=1568 fail=12 err=59**, and the 59th is that pair.

Everything else is at its record with the region in place: corpus 157/157, rgtest
at its tallies, bundlertest all four MATCH, and the memory and time numbers above.

Still open, unchanged: region-polymorphic functions inside a mutually recursive
group, which is what a region per CALL needs -- a frame has two lifetimes (an
ordinary method's dies with the call, a define_method body's is read by a closure
afterwards) and every frame-taking function here is in one recursive group.

### Where the remaining memory sits, split by pool (2026-08-22)

`bench/region_split.sh` counts every bump allocation into one of two pools with
opposite fates: the DEFAULT region (nothing reclaims it, ever) and BLOCK regions
(statement regions; handed back at each block's exit). 200k iterations each,
after the v0.1.294 leak fix below:

| workload | peak MiB | def bumped | def blocks | blk high-water |
|---|---|---|---|---|
| `i += 1` and nothing else | -- | 38 | 60 | **1024** |
| temp strings (w1) | 929 | 138 | 252 | **1024** |
| dead objects (w2) | 1795 | **1051** | **2044** | 1025 |
| plain calls (w3) | 1133 | 352 | 508 | **1025** |

Three mechanisms, now separately sized:

**A loop is one statement, so the statement region does not help inside it.**
The while's own region holds every iteration's temporaries until the loop ends:
~1 GB high-water even for a body of `i += 1` (4-13 KB per iteration). The
statement-region work reclaims BETWEEN statements; a 200k-iteration loop never
gets there. The counterpart move -- a region per loop ITERATION -- needs no
region-polymorphic helper for the same reason statements did not: an iteration
creates no frame. Untried, and it is the largest single number in every
workload above.

**A local-variable write permanently costs 60-190 bytes.** Differential probes
(1 vs 4 writes per iteration): an int overwrite is ~64 B, a small string ~178 B,
copied into the env map's region -- the default -- where the orphaned previous
copy is unreachable and unreclaimed. `map_set` on a bump arena never reuses the
slot. This is the whole of w3's def growth: its census shows NO store growing;
352 MiB of def is nothing but assignment copies.

**Dead guest objects are the def majority in object code, and the oracle says
they are all collectable.** w2's 200k objects leave 1.4M store entries
(ivars 2/obj, ocls 1/obj, arr_store 2/`new` + 2/instance-call -- the recorded
`__args`/`__params` pair) and 1051 MiB of def. The same program under ruby holds
**17,657 live slots after GC.start** -- less than an empty interpreter's
baseline. Everything mere-ruby keeps here, a guest collector may take.

And one runtime inefficiency that costs time rather than footprint: statement
regions NEST, the region-struct cache is one deep, and releases arrive out of
cache order -- so w2/w3 malloc and free ~196 GB of 1 MB seed blocks over a run
(`blk_blocks_cum`). A small stack of cached regions would end it.

### A region per loop iteration (taken, 2026-08-22)

The largest number in the pool split -- ~1 GB of block high-water held because a
loop is one statement -- is gone. `run_while` / `run_dowhile` wrap each
iteration, CONDITION INCLUDED, in `region ITER { }`; "condition false" leaves
the block as `FBreak VNil`, which already means "leave the loop with nil" to
the match around it. A first version wrapped only the body and a 10M-iteration
loop still held 19 GB of condition temporaries and flow copies; wrapping the
condition took it to 2.2 GB, all of it the def-region write cost below.

| workload | before | after | blk high-water |
|---|---|---|---|
| `i += 1` x200k | 807 | **46** | 1024 -> 9 |
| temp strings (w1) | 929 | **142** | 1024 -> 9 |
| dead objects (w2) | 1795 | **1021** | 1025 -> 10 |
| plain calls (w3) | 1133 | **359** | 1025 -> 10 |

w2's remainder is the def region almost exactly (1051 bumped): dead guest
objects, the collector's half of the problem, untouched by construction. Time
got slightly better (w3 1.33s -> 1.27s), as with the statement region. The
self-call stays a tail call with the region in the body -- measured, 10M deep,
default stack, 1 MiB peak -- because block regions are heap structs behind a
per-thread cache since v0.1.290-293.

The one-deep cache is now the visible cost: the iteration region nests inside
the while-STATEMENT's region and around the body's statement regions, releases
arrive out of cache order, and one 1 MB seed is malloc'd and freed per
iteration (~200 GB of churn per 200k x N-statement run, `blk_blocks_cum`).
Time says libc absorbs it; a small stack of cached regions upstream would end
it.

Loop-flow semantics against ruby: break-with-value, next, redo, begin/end
while, until, a raise crossing iterations, and a stored string outliving its
iteration all match byte-for-byte. Gates: corpus 158/158, bootstraptest
pass=1570 fail=12 err=58 (one better than the record; the canary pair fell on
its passing side), parsetest 34 (was 37), rgtest / bundlertest at their
tallies.

### Strings, arrays and hashes are collected too (slice 2, 2026-08-22)

The collector now takes the value stores, with ZERO threading: mere v0.1.297
gave containers `map_compact` / `vec_compact` (a compacted container owns its
own arena and swaps generations -- semantically invisible, allocator-visible),
so the globals stay global and their helpers keep their shape. The planned
alternative -- threading the stores through their access paths -- was measured
first and killed by the measurement: 518 functions in the transitive no-world
closure, on top of ~2100 direct call sites.

At a collection, after ivars/ocls rebuild: dead arrays are dropped from
arr_store (survivors out, `map_clear`, survivors back, compact), dead hash and
string slots are blanked ONCE in their vecs (ids are positional, so a dead id
stays valid-and-empty: ~17 bytes of stub forever), both vecs compact, and the
str_enc / str_frozen side tables are filtered the same way. Array ids come
from a counter now (map_len shrinks when entries drop). VStr joined the mark.

What it took to get right, each measured:

- `map_delete` rebuilds the hash index INTO THE MAP'S REGION per call --
  deleting a store's dead entries key by key grew its fresh private arena to
  68 GB. mere v0.1.298's `map_clear` is the mass-deletion primitive; the
  clear-and-reset pattern replaced every deletion loop. (This interpreter
  also had its OWN `map_clear` -- a delete-per-key quadratic version --
  shadowing the builtin; it is gone and its six callers now hit the builtin.)
- The trigger charges the vec scans: a collection walks every slot EVER
  created (positional ids), so the scan term includes `vec_len str_store` --
  without it, arr_store's deletion shrank the old term to its floor and a
  200k-object run collected 100+ times, 83 seconds of walking a million
  string slots.
- Blanking is idempotent-guarded: re-blanking every dead slot every
  collection allocated a fresh "" per slot per collection.

Measured: a string-dominated run (20k dead objects x 20 KB strings) peaks at
365 MiB against slice 1's 464. A frame-dominated run is unchanged (1059 vs
1001 within arena-slack noise) -- frames were never this slice's target.
corpus 158/158, bootstraptest pass=1570 fail=12 err=58 (the record),
bundlertest 4 MATCH, gemtest 21/6/2.

Honest limits, recorded as next lanes: the trigger counts ENTRIES, so a
byte-heavy store (20 KB per entry) under-collects -- an allocation-volume
counter is a language lane; vec dead slots are stubs forever (id reuse needs
a free list); and frame env maps remain the largest uncollected share.

### `require "rubocop"` loads (2026-08-23)

The 68 GB arena had a name after all: **an infinite ancestor walk**, triggered
twelve requires in by pp.rb. Two fidelity bugs, found by correlating the
require timeline with >128 MB block allocations, then prefix-bisecting pp.rb:

- **`class Object < BasicObject` (pp.rb line 609) put a cycle into the
  default ancestor chain.** The reopen legitimately writes
  sup["Object"] = "BasicObject" -- but four walkers (has_meth, lookup_meth,
  meth_private, meth_protected) knew only "Object" as their terminal and
  defaulted everything else to Object: BasicObject -> Object -> BasicObject,
  forever, allocating per step -- one method call after the reopen was the
  whole 68 GB. The walkers now know the real root (BasicObject terminal,
  Object -> BasicObject by default), matching what ancestors_of_raw always
  knew; the superclass-mismatch check's default had the same blind spot.
- **`class << ENV` (pp.rb line 389) hid ENV's builtins.** Opening an object's
  singleton retags ocls with the singleton-class name so mixed-in methods
  dispatch -- but the builtin arms match by class NAME, and "(sng:...)"
  matches none of them: ENV['HOME'] was a NoMethodError for every reader
  after pp loaded. When the singleton chain does not answer a name, dispatch
  falls back to the singleton's superclass, where the builtins live.

With both fixed: `require "rubocop"` -- ~250 files, the load that defined
this interpreter's memory problem -- **completes: OK in 89 s at 19.8 GB
peak**, against 117 GB and a 10-minute timeout when this arc began. The
remaining 19.8 GB is dominated by frames (the env-store lane), which is now
the last big number standing.

### The collector reaches inside require chains now, and what it found there (2026-08-23)

Four pieces landed together, each gated on corpus/bundler (bootstraptest on
the final tree):

- **The world's region loop is gone.** Since map_compact, every store --
  ivars and ocls included -- reclaims by rebuilding in place through its
  stable handle, so a collection is a plain function (gc_collect, its scratch
  in its own `region GCC` block) callable from any depth, and the driver is
  plain recursion. The carry, the cursor tuples and the arena swap all
  dissolved.
- **Top-level while chunking shipped on the third attempt**, after classifier
  v2 -- which reads the GENERATED C's map value types instead of guessing
  from setter sites -- found 12 missed roots (load_ctx, holding the current
  require's file and dir as VStr, was the one that broke bundler). w2-shaped
  loops: 1020 -> ~815 MiB.
- **In-stack safepoints**: between any two statements of any body, when no
  eval context above may hold an unrooted in-flight value (gc_unsafe == 0)
  and the stores have outgrown gc_collect's own thresholds. Method and block
  bodies count as unsafe -- their callers' half-evaluated expressions are
  invisible to the mark -- EXCEPT a call that is exactly `name literal...`
  as a whole statement (the gc_bare baton): literal arguments admit no
  intervening call to steal the baton, and a bare statement holds nothing
  else, which is precisely the shape of a require chain under rubygems'
  Kernel#require replacement.
- **A region per call, body only.** The 2026-08-20 attempt died on the
  frame's type; creating the frame OUTSIDE and running only the body inside
  `region MCALL` passes the typer, and nested calls' machinery now dies with
  the nearest enclosing call instead of landing in whatever ancestor
  statement's arena was current.

What rubocop measured after all of it: **still ~88 GB**, and the pool split
finally names the remaining two beasts precisely. (1) The default region
holds 12 GB at 75 seconds -- frames, the D-lane, as expected. (2) In the
final phase ONE block arena's doubling chain explodes from ~2.7 GB live to
~68 GB (blk_bump +86 GB in the same phase) -- a single held region absorbing
a giant allocation episode, present before the per-call region and not
dented by it. Unattributed. The next probe is a require-timeline correlation
(bench/require_trace.rb) to name the file being loaded when it detonates,
and the candidate mechanisms to check first are: a giant while inside a
method whose per-iteration copy-outs cascade into a held arena; a single
method body whose MCALL arena absorbs a parse; and the collection itself
running inside region GCC against some store it walks quadratically.

### The interpreter minted a string id per method call, for backtraces (2026-08-22)

The largest string churn in the interpreter was its own position bookkeeping:
every call recorded its name, file and method as VStr Vals -- one fresh
str_store slot PER RECORDING, immediately overwritten. Measured: one slot per
`i += 1` (operator dispatch records too), eleven per `P.new`; a 45-second run
minted 2.6M slots, and since vec ids are positional, every collection walks
every slot ever minted, forever. The bookkeeping maps (call_names, call_files,
call_meths, cur_pos "m"/"f") hold RAW strs now: an overwrite is map-internal,
reclaimable by the map's own compaction, and no id is ever issued. A 10k-
iteration `i += 1` loop went from 10,209 str slots to 202; w3 (plain calls)
from 359 to 287 MiB, w1 142 -> 134, w2 1104 -> 1078.

Top-level while chunking was attempted AGAIN on top of this (its first
precondition, the churn, now fixed) and held back AGAIN, one bug further in:
w2 with chunking measured 816 MiB at normal speed (the storm is gone), but
bundler's definition/setup steps regressed to DSLError. Bisected: the churn
fix alone keeps bundler green; the chunking's byte-pressure trigger makes a
collection fire at a NEW moment between the probe's statements, and that
collection eats something bundler needs -- a missed root. The root list was
classified from setter sites whose value argument is a LITERAL constructor;
setters that store a VARIABLE were classified by hand, and at least one
Val-holding global slipped through. Precondition for the third attempt: a
root classifier that covers variable-argument setters (or: enumerate the gap
by diffing "maps whose values unify with Val" from the typer's view against
the root list).

### What the collector still cannot reach, measured to its edges (2026-08-22)

Three measurements close the day, each naming the next wall precisely:

**`require "rubocop"` is one statement, so the collector never runs.** 88 GB
peak, died at ~155 s -- barely moved from the pre-collector 117 GB, and the
byte-pressure trigger (below) moved it not at all, because the entire ~250-file
load happens INSIDE one top-level `require`: the safepoint discipline (collect
only at the driver's loop head, where no arena handle is on the interpreter's
stack) never gets a turn. rubocop-ast, which loads as its own statement chain,
went 3.2 GB -> 0.99 GB. The lesson generalizes: this collector helps programs
whose life is many statements, and a safepoint INSIDE the call stack -- which
is the frame-collection problem again -- is what rubocop-class loads need.

**A byte-pressure trigger exists upstream now (mere v0.1.299 map_bytes /
vec_bytes) and it fixed the byte-blind case**: a store of 20 KB values went
365 -> 190 MiB. Absolute byte floors do NOT work -- vec stub mass grows
monotonically past any constant and pins the pressure true (a collection per
iteration, each copying every slot ever issued). Incremental (2x the
post-collection baseline) is the shape that held.

**Top-level while chunking was built, measured, and REVERTED.** Bounded
stretches of a top-level while with collections between them work
mechanically (corpus stayed green), but the measurement found a pre-existing
churn this file had never seen: w2-shaped code creates ~30-60 VStr per
iteration (invisible before -- they accumulated silently in the default
region; the collector makes them visible because every one becomes a vec slot
that every blank-and-compact pass walks), and late in a run each collection
is O(slots-ever) against a trigger interval that stopped scaling with it. A
GC storm: 164 collections in 45 s. Until the per-iteration string churn is
attributed (its source is NOT obvious: the workload allocates no Ruby
strings) and the trigger charges the vec-scan cost on the byte axis the way
it does on the entry axis, the chunking stays out. The branch's diff is
preserved in this entry's history; corpus/bootstraptest were green when
reverted -- the revert is about the storm, not correctness.

### gemtest went red the day the rubygems preload landed, and nobody ran it

The interpreter preloads the stdlib's rubygems now; gemtest exists to load a
CHECKOUT's rubygems. Both at once redefine `Gem::LoadError` with different
parents, so every gem "CRASH"ed with a superclass mismatch -- ok=0 fail=29,
both with and without the loop change, which is what cleared the loop change.
The gate now sets `MERE_RUBY_NO_GEMS=1` (the preload's own escape hatch):
ok=21 fail=6 skip=2, its recorded shape. The lesson is the CI one at repo
scale: a gate that is not in the routinely-run set is not green, it is
unknown.

### A guest collector, over the world the region loop carries (2026-08-22)

The interpreter now has a garbage collector for Ruby objects. The world's four
maps (meths / sup / ocls / ivars) are created inside `region GCW loop` in
run_src -- they were already threaded through every function, so not one call
site changed -- and the driver runs top-level statements in chunks: when the
object stores grow past a threshold at a safepoint (the loop head, where
nothing on the interpreter's own stack holds an arena handle), it marks every
reachable object id from the roots, rebuilds ivars / ocls with only the live
entries into maps born in the loop's scope, and `Continue` swaps arenas. The
copy is the compaction; dead entries and every dead map-internal copy stay
behind in the released arena.

What made it possible, and what it cost to learn:

- **Object ids come from a counter now** (`"$next"` inside ocls, seeded from
  map_len on first use), not from `map_len ocls` -- with entries being dropped,
  map_len shrinks and a fresh object would collide with a survivor.
- **One line had pinned the whole world to `__heap`.** Five sites built a
  placeholder blk tuple with `ivars` in the env slot ("unused; must be
  Map[str,Val]"). That unified the world's region with the env region -- envs
  are genuinely __heap, through bind_store -- and the carried world became a
  type error 5,000 lines away. The placeholder is now one shared empty map
  (per-call `map_new` placeholders cost ~200 bytes per `new` -- measured as a
  112 MiB regression before being shared).
- **The root set is every Val-holding global, classified from all 120
  setter sites, not picked by intuition.** The intuitive ten collected the
  current Thread object out from under bundler (Monitor#synchronize raised
  ThreadError). The type checker keeps the list honest in one direction only
  -- a non-Val map here will not build; a MISSING map is the direction to fear.
  The env-shaped stores (bind_store, lv_up scope-chain parents, proc_store /
  proc_yblk captured envs) are walked through their map values.
- **The collection trigger charges cost against garbage**: a collection scans
  arr_store / hash_store whole (not compacted in this slice), so triggering on
  ivars growth alone went quadratic (450 collections, +28% time) and
  triggering on total size collected twice and reclaimed nothing. Live size
  plus half the scan size: several collections a run, and FASTER than no
  collector on the collector's home turf (2.42s vs 2.56s -- less allocation is
  less page faulting).

Measured, 200k dead objects of 10 ivars across 200k top-level statements:
**1012 -> 848 MiB**, faster. Final census after 20k dead objects: ivars=298,
ocls=174 -- bounded. corpus 158/158, bundlertest 4 MATCH, gemtest 21/6/2,
rgtest at its tallies.

What this slice does NOT collect, in order of size: frame env maps (lane (2);
they are __heap by unification with captured envs), arr_store / hash_store /
str_store entries (their helpers close over the globals; threading them
through ~500-1300 call sites is the next slice), and anything inside a single
top-level statement -- the safepoint is the loop head, so a program that is
one big `while` never collects (w2: +8% peak from the second arena's doubling
slack, the honest price until top-level whiles run chunked, which is the
planned counterpart of the statement chunking).

### The formatter leaked, and it wore the mask of a different problem

Mere v0.1.294 (2026-08-22): both native backends copied every asprintf result
into the region at the `__lang_str_of_cstr` boundary and never freed the buffer
-- 160 bytes per `str_of_int`, quadratic for `show` of a list. Found by
`bench/region_reuse.sh` asking an unrelated question: whether a region whose
chain GREW past one block hands memory back in reusable form (the property a
compacting collector stands on). The answer looked like no -- peak grew ~38 MiB
per sibling region, linear in the count -- while the runtime's own counters
said everything was returned. Both meters were honest; the gap between "we
returned it" and "it came back" was a third party holding it.

With the fix, the original question answers itself: 1, 8, and 32 sibling ~64 MB
grown regions all peak at 36-39 MiB. **Released grown chains are fully reusable
through plain libc; a compaction loop's footprint is bounded by about one live
generation, and no runtime block pool is needed.** On this interpreter the fix
alone was worth 16-30% of peak: w1 1297 -> 929, w2 2555 -> 1795, w3 1354 -> 1133.

### Two wastes the census found, and what they were worth

`senc_set` recorded `"UTF-8"` for every string, in a map whose *absence* of an
entry already means UTF-8: 200k interpolated strings left **1.2M permanent
entries** saying nothing. Skipping the default (and clearing a tag when one is
there, which is a real change) takes that to **0** -- but peak RSS moves about
1%, because 1.2M entries are ~34 bytes each and the memory is in the strings and
the frames. **Entry counts are not proportional to memory**, which is worth
knowing before optimising against a census.

Every call into a user-defined method stores `__args` and `__params` as two fresh
arrays in `arr_store`, permanently, and the only reader of either is a bare
`super`. Removing them entirely (which breaks `super`) is worth **6.6%** on
object-heavy code -- 6286 MiB to 5874, three runs each, identical every time --
and nothing at all on top-level calls, which do not take that path. Doing it
properly needs a per-method "contains a bare super" flag, computed once and
cached; it is recorded here rather than done, because 6.6% does not change what
the interpreter can run.

### What tagging an encoding costs, and it is measurable

`Integer#to_s` answers US-ASCII now, which is right, and 200k interpolated
strings therefore leave **200k permanent entries** in the encoding map -- one per
number that became text. Correctness bought a per-temporary entry, at ~34 bytes
each. The census is what makes that visible rather than mysterious, and it is a
reason the encoding side table wants to become something reclaimable rather than
a program-lifetime map.

### What would change it

A per-call region reclaims 6.4% today, 17% with the generated C patched so
`map_new` follows the current region -- and the paragraph above says why that
patch is not the only way: the language already reclaims a container bound to a
block's region, so the interpreter's own source is where the block belongs. The rest is the `Map`s themselves. The one
capability that would change the picture is upstream: **a container whose memory
dies with its region** (or can be freed), which would let a region-per-call take
the whole frame -- the 13.4 KB a call leaks now. Failing that, the alternative
inside this repo is to stop using Mere `Map`s for the Ruby heap and put objects
in a self-managed arena with its own free lists, which is a rewrite of the value
representation rather than an addition to it.

### The upstream capability arrived, and the frames came back (2026-08-22)

Mere v0.1.300 added `map_recycle`: wipe a map AND wind its private arena back
to one warm 4 KB seed, freeing the growth blocks through libc. That is the
"container whose memory dies" the paragraph above asked for, in the form this
interpreter can actually use -- not tied to a region's lexical extent, because
a frame's extent is dynamic (it dies at return, UNLESS a proc captured it).

On top of it, the frame pool: `call_method` / `run_meth` take each method
call's frame from a pool of recycled frames and hand it back at return. The
one soundness question is capture -- a proc, a captured yield block, or a
Thread body holds its env beyond the call -- and the answer is a `__captured`
mark written at the choke points every proc-shaped store already goes through
(`store_proc` / `store_yblk`, wrapping the twenty-two `proc_store` and four
`proc_yblk` write sites), walking the scope chain via `lv_parent_of`. A marked
frame is simply never pooled. Bindings need nothing: `binding` stores an
`lv_flat` copy, not the frame.

Measured (all on the same day, same machine, three runs each):

| workload | before | after |
|---|---|---|
| dead objects (w2) | 815 MiB | **454 MiB** |
| plain calls (w3) | 296 MiB | **174 MiB** |
| rubocop load, peak RSS | 12.1-13.9 GB | 11.2-12.6 GB |
| rubocop load, frames created | one per call | **5,967 for 5.47M calls** |

The counters (`MERE_RUBY_STORE_STATS=1` prints them) are the deterministic
answer peak RSS is not at this scale: 5.47M method calls were served by 5,967
actual frames (916x reuse, zero pool drops), and 22.4 GB of frame-arena bytes
were wound back over the load -- with the caveat that ~4 KB of that figure per
return is the seed floor, so it measures traffic through the pool, not what
the old code would have leaked. What peak RSS does say: the frame share of a
rubocop load is gone (the honest ~1.5 GB, not the 12 GB a single noisy run
suggested the day before -- yesterday's 19.8 GB baseline measured 12.1-13.9
today, same binary semantics; the non-reproducibility section above exists for
a reason). The mountain that remains is the other stores -- str_store /
arr_store / ivars and friends, the "next slice" threading already recorded.

### The mountain was not the stores, and "the last statement runs bare" (2026-08-22)

The prediction above was wrong, and the byte rows that `MERE_RUBY_STORE_STATS=1`
now prints are what killed it: after the frame pool, ALL the object stores
together hold ~430 MB of a ~10 GB rubocop load. The resident memory lives in
REGIONS -- and sampling the default region's allocation sites (a scratch
instrumented build; the sampler pairs each allocation's PC with its caller)
named two causes, one here and one upstream.

Here: `run_stmts` wrapped every statement of a body in `region STMT { }` --
EXCEPT the last one, whose value is the body's result and which therefore ran
bare, "into whatever region is current". When the current region is the
default one and the last statement is `require "rubocop"`, the entire 250-file
subtree runs with every method call's copy-out (~600 bytes each, one per
call, 3.3 GB of a load) and every statement's scratch going to the region
that never frees. The last statement now runs under the same region and
per-type copy-out as every other statement; sound by the same two rules
(flow values copy out, stores copy in on write).

Upstream (mere v0.1.301): a `fail` that longjmped out of nested region blocks
leaked every chain it jumped over -- recorded in the compiler as acceptable
when regions were rare. An interpreter that wraps every call in a region and
models every guest exception as a fail leaked ~1 MB per caught failure
(measured: 2,000 rescues = 2.1 GB; flat at 4 MB with the fix). The C backend
now unwinds an active-region stack from try_or's catch arm.

Measured after both (same day, same machine, three runs each): rubocop load
11.2-12.6 -> **9.1-10.1 GB**, time unchanged; w1/w2/w3 unchanged (their
last statements were cheap). What remains is quantized arena slack (the
default region's doubling chain counts 17.2 GB of address space for ~2 GB
of use -- blocks that grew and were abandoned half-empty) plus what the load
genuinely keeps live; the next honest step is a compacting pass or a
smaller-doubling policy, not another leak hunt.

## The Wasm playground has no sockets, no files, and no stderr of its own

`docs/build.sh` works again (Mere v0.1.259 — four Wasm-backend bugs, of which
the first was `unbound variable: skip` in the vendored mgz package). What the
page cannot give the module, it stubs: every socket call fails, so
`TCPSocket.new` raises `Errno::ECONNREFUSED`; `File.read` of a real path
returns nil; and stderr is a separate import now, which the page routes to the
same output panel the program's own output goes to. A program that needs any
of those needs the native build.


## `pack`/`unpack` cover the integer, string and float directives, not all of them

`pack("E")` and its family (`E`/`e`/`G`/`g`/`D`/`d`/`F`/`f`) hand out real
IEEE-754 bytes, recovered by arithmetic rather than by looking at the
representation: scale the value into `[1, 2)` to find the exponent, and the
remaining fraction is an exact integer. Zero (both signs), subnormals,
infinities and NaN are all handled, and `unpack` inverts every one of them.
The directives that remain unimplemented are the width-suffixed and
platform-dependent integer ones (`l`, `q`, `w`, `j`, `!`-suffixed), `B`/`b`
bit strings, `M`/`m`/`u` encodings, and `@`/`X` positioning.

## A String's instance variables do not survive `dup`

`str.instance_variable_set(:@x, 1)` works, and so does reading it back — the
storage is keyed by the string's handle. `dup` copies the string but not that
storage, so the copy answers nil. An object's `dup` does copy its ivars; this
is the primitive path, which does not have the world to copy them through.

## A Binding is a snapshot of its scope, not a view of it

```ruby
x = 1
b = binding
x = 2
b.local_variable_get(:x)      # mere-ruby: 1     ruby: 2
b.local_variable_set(:x, 5)
x                             # mere-ruby: 2     ruby: 5
```

`binding` copies the variables it can see (bnd_snapshot) and puts a frame of
its own on top. What is defined THROUGH the binding stays in it, and a
#dup / #clone shares what the binding already had -- both as in ruby, since
2026-09-30 -- but the copy is taken when the binding is made, so the scope
and the binding stop agreeing about a variable the moment either assigns it.
TOPLEVEL_BINDING is the exception: it IS the main script's frame.

**Why it is a snapshot.** Two readers depend on it. A numbered parameter is
not a binding local since ruby 4.0 (`binding.eval("_1")` is NameError), and
the snapshot is where they are filtered out; a live view would reach the
block's `_1` through the scope chain. And the frame pool recycles a frame at
return unless something captured it, which a snapshot does not need to know.

**What it costs.** `core/binding/local_variable_set_spec`'s "overwrites an
existing local variable defined before a Binding", and every program that
reads a local through a binding after changing it.

**What fixing it would take.** Make `binding` a child of the LIVE frame
(`lv_child env`, with `mark_captured env` so the pool keeps it), and give
numbered parameters the rule ruby's parser already enforces: one is read only
in the frame that bound it, never through the chain (`_1` of an outer block
inside a block with parameters is a SyntaxError, so no correct program reads
one that way). That rule is a check on the variable-read path, which is why
it was not done on the side.

### ...and it lists only the variables assigned so far

ruby's local table is fixed at parse time: `binding.local_variables` in a
method lists the locals assigned LATER in that method too (as nil), and
`core/binding/local_variables_spec` and `dup_spec` read that (3 examples).
Here only the main script's declared locals are known ahead (tl_decl); a
method's or a block's are known only once assigned. The list exists at parse
time (deep_targets), but a frame does not carry its body, and a map stores a
deep copy of what it is given, so keeping it per frame is the same problem
Binding#implicit_parameters solved with a count -- and a count does not
carry names.

## A character literal is one BYTE unless it is an escape

`?a`, `?\001`, `?\x41`, `?\n`, `?\s` and `?\u00e9` all read as ruby reads
them. A literal *multibyte* character — `?é` written directly — takes only its
first byte, because the source is scanned as bytes there. Written as an escape
it is correct, and inside a string (`"é"`) it is correct either way.

## A top-level `def` is reachable without a receiver, or on Object if made public

Ruby puts a top-level `def` on Object as a **private** method. Here it lives in
a table of its own, which is what a bare call looks in; `"str".m` therefore
raises NoMethodError, exactly as it does in ruby for a private method. What
`public def m` (or `public :m`) adds is a copy in Object's table, so every
receiver finds it — which is the whole observable difference between the two
in ruby. A top-level method that is redefined *after* being made public
updates the original, not the copy.

## `block_given?` inside a define_method body sees only the immediate frame

A `define_method` body is a block, and Ruby's `block_given?` inside it asks about
the frame the block was **written in** — never about the call that reached the
method. `C.new.dm { }` answered `true` here, where Ruby answers `false`; it does
now too, and a body defined inside a method that *was* called with a block
answers `true`, as Ruby does.

Both were fixed in later slices: a block asks about the enclosing *method* frame,
which records whether its call was given one, and a `define_method` written
inside a block records that same answer from the environment it was written in.
`def mk; C.module_eval { define_method(:m) { block_given? } }; end` called as
`mk { }` answers true, as it does in Ruby.

`yield` inside a define_method body is a SyntaxError in Ruby and is accepted here
(it reaches the block captured at definition time). `|&b|` receives the caller's
block in both, which is the supported way to take one.

## An exception in flight lives in one slot, and that slot has been consumed twice

The pending exception is one entry (`$exc`) plus a few keys recording where it was
raised. Anything that *handles* an exception consumes them, so any handling that
happens while an exception is already in flight destroys the one in flight. Two
such places were found by asking the interpreter where the loss happened rather
than by guessing — `MERE_RUBY_LOST_EXC=1` prints the internal message, the frames
of the last raise, and the frames of the spot that reports the loss:

- `rescue *[]` — an empty splat — rescued *everything*, because it reached the
  matcher as the same empty list that a bare `rescue` does. In ruby it rescues
  nothing. bundler writes `rescue *[const_get_safely(:ENOTSUP, Errno)].compact`.
- an `ensure` body that handles an exception — inline, or inside a method it calls
  — consumed the slot of the exception it was running under, which then came out
  as `StandardError` with an interpreter message. bundler's `Definition#lock` does
  this on every write.

Both are covered by `corpus/150_exception_identity.rb`.

A third report of the same placeholder was **not** a lost exception, which is
worth keeping written down: the diagnostic said the last raise was shallower
than the report, and that reads as "something destroyed it" only if you assume a
raise happened at all. Nothing had. `File.open` was refusing bundler's Pathname
below the level that has a ruby exception to raise (see the path-argument entry),
so there was no exception to lose. The lesson is about the diagnostic, not the
bug: "no raise since" and "the raise was destroyed" produce the same evidence,
and only reproducing the failing call separates them.

## Error message wording follows ruby 3.4, and every gate compares against 3.2.2

`undefined method 'x' for an instance of C` is 3.4's wording, chosen here on
purpose (`undef_blame`): it names the receiver, where 3.2's `for x:C` names the
receiver's inspect output. The reference ruby in every gate is 3.2.2, which also
quotes differently (`` `x' `` against `'x'`). So any spec file that prints a
NoMethodError or NameError message is a DIFF **by construction** -- not a missing
feature, and not something a corpus program can hold, since the corpus is
byte-exact against 3.2.2. corpus/151 prints `e.class` for that reason.

**It has been measured, and it is negligible**: of 6791 failing examples across
the 629 DIFF/CRASH files, **12** are a message whose shape differs (`mspec/classify.sh`,
which buckets mere-ruby's own FAILED/ERROR lines by cause rather than by file).
So the DIFFs are real gaps, and changing the wording policy would buy almost
nothing. The ranked causes, from the same run:

| cause | examples |
|---|---|
| `NoMethodError` -- the method does not exist | 1168 |
| an encoding tag (`expected #<Encoding:US-ASCII>, got #<Encoding:UTF-8>`) | 816 |
| `ArgumentError` / `TypeError` expected and not raised | 673 |
| errors out with NameError / ArgumentError / StandardError | 476 |
| a method answering nil where a number belongs | 700+ |
| the wording of a message | 12 |

The encoding row was **774 of its 816 in one file**, `core/integer/chr_spec.rb`,
and one method: `Integer#chr` tagged everything UTF-8. It is now 25 (see the chr
entry below). A concentration like that is what the classifier is for -- a
per-file list makes every cause look equally rare, and the largest one had no
name.

One thing the classifier makes plain: **a file's verdict and its examples are
different measurements**. `chr_spec.rb` went from 774 failing examples to 25 and
is still a DIFF, because a file MATCHes only when every example does. Progress on
a cause has to be counted in examples.

## instance_variable_get accepts a name that is not an instance variable name

`Object.new.instance_variable_get("x")` raises `NameError: 'x' is not allowed as
an instance variable name` in ruby. Here it answers nil -- a silently wrong
answer, the kind that is worse than a refusal. `instance_variable_set` has the
same hole.

## Errno exceptions raised from ruby code do not prefix the system message

`raise Errno::ENOENT, "boom"` reads `No such file or directory - boom` in ruby:
an Errno class puts its own strerror text in front of whatever message it is
given. Here the message is `boom`. The Errno exceptions this interpreter raises
itself carry ruby's full text (`No such file or directory @ rb_sysopen - path`,
which is what `rescue SystemCallError => e` reports and what bundler prints), so
the gap is in the class, not in the file layer: it needs a strerror table, and a
table of some names would answer wrongly for the rest -- worse than answering
short. `corpus/152` covers the raises that come from the interpreter.

## `Integer#chr` answers a byte or a codepoint, and knows when it cannot

With no encoding argument `n.chr` is a BYTE: US-ASCII under 128, ASCII-8BIT at or
above it, `RangeError: N out of char range` outside 0..255. With one it is a
codepoint in that encoding -- UTF-8 to 0x10FFFF, US-ASCII to 0x7F (beyond it,
`invalid codepoint 0x80 in US-ASCII`), ASCII-8BIT / BINARY / ISO-8859-1 to 0xFF.
`Integer#to_s` is US-ASCII too, in any base.

For an encoding whose character table this interpreter does not have (Shift_JIS,
EUC-JP, CESU-8), two things can still be said, because they hold in every
encoding: a negative number and one past Unicode's last codepoint are out of char
range. Producing the bytes for a codepoint that IS valid needs the table, and
that is refused with NotImplementedError rather than answered with a byte that
means something else -- which leaves about 14 of chr_spec's examples failing, the
ones that ask what is invalid in Shift_JIS.

## A signal handler is recorded and never delivered

`Signal.trap` / `Kernel#trap` accept a handler, return the previous one, and
store it unread; `Signal.list` and `Signal.signame` answer from a name table.
Nothing in this interpreter delivers a signal -- there is no source for one -- so
the handler cannot fire. Refusing instead was measurably worse: every CLI traps
INT on its first line (`bundle` does, line 5), so refusing stops the program
before it starts, while accepting loses only a handler that could never run.

`Process.kill` is not implemented, which keeps the picture consistent: nothing
sends a signal here and nothing receives one.

## rubygems is preloaded when it can be found, as ruby does

ruby loads rubygems before the program (`--disable=gems` turns that off), and
this did not: `bundle --version` stopped at `uninitialized constant
Gem::Requirement`, because bundler expects the gem library to be there already.
Now, if `rubygems.rb` is on the load path, it is required first. With no `-I` and
no `RUBYLIB` -- the corpus, the playground -- nothing is found and nothing is
loaded, so nothing slows down. `MERE_RUBY_NO_GEMS=1` is this interpreter's
`--disable=gems`.

## How far `bundle` gets as a command

`bundle` now runs bundler's own code rather than failing in the interpreter: four
walls came down for that -- `Signal.trap`, the rubygems preload, a module
appearing twice in the ancestor chain (which made thor's `super`-calling
`method_added` recurse 15000 deep), and `Array#*` with a String separator, which
`ui/shell.rb` uses to join its wrapped lines.

That `require "bundler/cli"` raised `Bundler::GemfileNotFound` was NOT eager
evaluation, which is what the first guess said. ruby evaluates the same
`method_option ... :lazy_default => Bundler.settings[...]` at class-body time;
the difference was that `Bundler.settings` **rescues its own GemfileNotFound**
and the rescue did not match, because a rescue clause's bare name was compared as
text rather than resolved through its lexical scope. Five more walls came down
after it (Exception#cause on both representations, RUBY_REVISION, RbConfig.ruby,
`yield "str"`, and a module appearing twice in the chain), and `bundle` now runs
bundler's own code from end to end of its startup.

What stops `bundle --version`, measured with a backtrace rather than guessed:

    NotImplementedError: IO.pipe is not implemented here
      bundler/cli.rb:34:in `dispatch'
      thor/base.rb:485:in `start'
      bundler/cli.rb:28:in `start'

`dispatch` sends `warn_on_outdated_bundler`, which in ruby returns immediately for
a parseable command -- `PARSEABLE_COMMANDS` is `%w[check config help exec platform
show version]` and it is asked `PARSEABLE_COMMANDS.include?(current_command.name)`.
Here that early return is **not taken**, so bundler goes on to its version check,
which reaches Open3 and therefore `IO.pipe`.

Half of that is now fixed, and the half tells the story. thor asks
`public_method_defined?(meth)` inside `method_added` and returns unless the method
is public -- and this interpreter fired the hook BEFORE recording the visibility,
so every one of bundler's `private` helpers looked public to thor and was
registered as a command. Six of them, warned about by name. **The hook fires after
the visibility now, and those warnings are gone (6 to 0).** The same commit fixed
where the hook fires at all: a `def` inside a block or an `if` never reached it,
because it was fired from the class-body walker rather than from the place a
method is installed -- which is the shape `no_commands do ... def ... end` needs.

What remains is one call, and the hunt for it ruled out a lot -- worth writing
down so the next attempt does not repeat it. Not the aliases (`normalize_command_name("--version")`
answers `"version"`, and `map` / `all_aliases` are identical to ruby's); not the
command registry (`all_commands.key?("version")` is true and its value is a
`Thor::Command`, though mere-ruby registers 29 commands against ruby's 31, which
is its own thread to pull); not the visibility or the hook (both now verified);
not hash aliasing through calls and ivars; and **not
`warn_on_outdated_bundler`** -- running with `BUNDLE_DISABLE_VERSION_CHECK=true`,
which returns that method early, changes nothing, so the pipe is reached from
`print_command`'s side of `dispatch`'s block. thor gets its terminal width from
backticks (`stty size`), not from Open3, so the pipe is somewhere else again.

Two things made the caller hard to name, and both are gaps of their own:

- **A block has no frame**, so `dispatch`'s `super do |i| ... end` is the innermost
  thing a backtrace shows: the two methods it sends are invisible.
- **A user-defined singleton method on a builtin class does not win.** `def
  IO.pipe(*a); ...; end` is ignored -- the builtin branch answers first -- so the
  usual trick of overriding a primitive to print `caller` does not work here. That
  is a fidelity gap in its own right: in ruby a singleton definition on IO wins
  over IO's own method.

`IO.pipe` itself now refuses by name -- a real pipe pair needs the OS and nothing
here can hand one out (the socket FFI has no pipes, and `run` shells out instead
of plumbing descriptors). A named refusal is worth more than a NoMethodError on
IO: it says which primitive is missing.

Also open, and found while fixing the rescue clause: a rescue whose class name
resolves to nothing should raise NameError (ruby does) and here it simply does
not match, so the original exception continues. And `Exception#cause` on the
built-in class-and-message representation is always nil, since there is nowhere
on it to record one -- an exception OBJECT records its cause properly.
## `rationalize` is not answered, and now says so

`Numeric#rationalize` returns the SIMPLEST rational within the receiver's
precision -- `0.3.rationalize` is `(3/10)`, where `0.3.to_r` is the float's
exact value `(5404319552844595/18014398509481984)`. Those are two different
algorithms, and only the second one is implemented.

The name used to be in `is_num_method`, the curated list of primitive method
names, with nothing behind it. That made `respond_to?(:rationalize)` answer
**true** and the call raise -- the list asserted a method the dispatcher did
not have. It is out of the list now, so `respond_to?` answers false: a
divergence from ruby that is at least honest about which way it goes.

`integer?` and `to_c` were in the same state and are now implemented, so the
list and the dispatcher agree on everything else it claims. What found all
three was counting from the definition side -- every name the list asserts,
against every name that appears in a dispatch condition -- rather than reading
the list and believing it.

## ENV shadowed everything it had not thought of

Fixed. ENV's dispatch matched on the RECEIVER -- "is this the EnvHash object?"
-- and then handled a fixed list of names, ending in

```
else raise_exc world "NoMethodError" ("undefined method '" ++ name ++ "' for ENV")
```

That last line is the bug. A branch keyed on the receiver **ends the search**, so
every name it did not enumerate was reported absent, including the ones no
object gets to decline: `ENV.equal?(ENV)`, `.frozen?`, `.hash`, `.itself`,
`.object_id` all raised on the one object in the program where they do not work.
Some universal names happened to be answered earlier in the chain and worked,
which is why this looked like a scatter of missing methods rather than one
structural fault.

Two changes, and the second is the one worth copying:

- The arm now declines the universal protocol (`is_prim_method`), keeping only
  `to_s` and `inspect`, which ENV genuinely owns. Anything else falls through to
  the code that answers it for every other object.
- **What ENV answers, it answers as a hash** -- because it is one. The fallback
  builds a hash from the environment and re-dispatches, which is where `each`,
  `invert`, `select`, `values_at`, `slice`, `except`, `merge`, `rassoc`,
  `has_value?`, `group_by`, `sum` and the rest come from. The mutating names
  delegate the same way and then write the resulting hash back.

A delegation like that has one hazard: a mutator that runs on the **copy**
reports success while the environment stands still. That is a silently wrong
answer, so the fallback refuses anything ending in `!` or `=` that it has not
explicitly handled. It is a rule rather than a list, so a name nobody thought of
fails loudly. (Without a block those same names do not mutate at all -- they
answer an enumerator -- so that path is exempt, deliberately.)

`ENV.shift` and `ENV.rehash` are implemented; `ENV.delete_if` with no block
answers a hash where ruby answers an Enumerator, which is the general
enumerator-from-a-method gap rather than an ENV one. `ENV.class` is still
`EnvHash` where ruby says `Object`.

Delegating found two bugs that had nothing to do with ENV, below.

## `Hash#slice` returned the value instead of the sub-hash

Fixed. `slice` was an unconditional alias of `[]`, which is right for String and
Array and wrong for Hash: `{"a"=>1,"b"=>2}.slice("a")` answered `1` instead of
`{"a"=>1}`. A value where a Hash belongs, and quiet about it -- nothing raises,
the caller just gets the wrong type.

It surfaced by delegating ENV to Hash, which is the general shape: **routing one
implementation through another tests the second one with inputs it had not seen.**

## "A bang method answers nil when it changed nothing" was a rule applied to two methods

Fixed. Ruby's in-place methods answer `nil` when they made no modification, and
`self` when they did. mere-ruby had that for `Array#compact!` and
`String#upcase!` and not for:

| | before | ruby |
|---|---|---|
| `[1,2].reject! { false }` | `[1, 2]` | `nil` |
| `[1,2].select! { true }` | `[1, 2]` | `nil` |
| `[1,2].uniq!` | `[1, 2]` | `nil` |
| `[1,2].flatten!` | `[1, 2]` | `nil` |
| `{"a"=>1}.reject! { false }` | `{"a"=>1}` | `nil` |
| `{"a"=>1}.select! { true }` | `{"a"=>1}` | `nil` |

`delete_if` and `keep_if` answer self either way and were already right, which is
what made the inconsistency easy to miss: two of the five names in the same
branch had the opposite contract, correctly.

`flatten!` needed a different test from the others. Length cannot see it --
`[[1],[2]]` flattens to `[1,2]`, same length, different value -- so it asks
whether any element was an array. A rule copied without checking what it is
measuring gives the wrong answer in exactly one of the six cases.

## The numeric protocol was answered by some of the classes that share it

Fixed. `numerator` / `denominator` are Numeric's, not Rational's: Integer and
Rational answered them and Float and Complex said "undefined method". `fdiv` was
missing on Rational. `Numeric#i` was missing everywhere. `polar` returned a Float
angle where ruby returns the Integer `0` for a non-negative real.

Measuring it mattered more than the list did. The absent-name list built from
spec filenames suggested fifteen names each under `integer` and `rational`; a
matrix of every protocol name against every receiver showed **most of the
protocol was already there** and the real gap was five rows. `conj`, `imag`,
`real`, `angle`, `rect`, `abs2`, `magnitude`, `to_c` all worked on all four.

The first matrix was wrong, which is worth recording too: it called `quo` and
`fdiv` with **no argument**, so both showed as absent on every receiver. A probe
that does not pass what the method needs measures the arity error, not the
method. Re-run with arguments, they were fine.

## `rationalize` is implemented, and it is not `to_r`

`Numeric#rationalize` answers the SIMPLEST fraction within the receiver's
precision; `to_r` answers the exact value. `0.3.rationalize` is `(3/10)` where
`0.3.to_r` is `(5404319552844595/18014398509481984)`.

This file used to say the name was deliberately unclaimed, because putting
`to_r` behind it would be "a wrong answer wearing a right one's face". That was
the right call on the wrong premise: the simplest-fraction search is a **defined
algorithm** -- the continued-fraction descent through the Stern-Brocot tree,
which is what CRuby's `nurat_rationalize_internal` runs -- so it could be
implemented exactly rather than approximated.

The interval is what needed care. With an explicit tolerance it is
`[x-|eps|, x+|eps|]`. With none, it is **half an ulp on each side**, taken from
the neighbouring floats (`prev_float` / `next_float`) rather than from the
denominator of the exact expansion: `1.5`'s exact pair is `3/2`, so a
denominator-derived interval would be `±1/4` and happen to give the right answer,
while `0.3`'s would be `±1/2^55` and give back the exact value instead of
`(3/10)`. One case agreeing is not the interval being right.

The name went back into `is_num_method` **with** the implementation. A claim
removed while a thing is absent and restored when it exists is the only order in
which a name list stays true.

## A Struct answered part of its own read surface

Fixed. `to_a`, `values`, `members`, `to_h`, `[]` and `each` were generated for
every Struct class; `size`, `length`, `values_at`, `dig`, `deconstruct_keys` and
`each_pair` were not. Part of one protocol implemented and the rest never reached
for -- the same shape as ENV's missing Hash methods and the numeric tower's
missing arms, in a third place.

They are defined in terms of `to_a` and `to_h` rather than per member, so a
struct of any width gets them and each answer has one source. `deconstruct_keys`
is `to_h.slice(*(keys || members))`, which makes the `nil` case fall out.

**The yield was one file.** `core/struct` went 8 to 9 MATCH for six methods,
where ENV's structural fix moved six. That is worth calibrating against: the
absent-names table in `CAUSES.md` ranks files by their **first** divergence, so
supplying the name it names often just reveals the next thing wrong in the same
file. Five of the remaining 21 are still NoMethodError, three NameError, and the
rest are argument checks and a `to_h` on a keyword-init struct.

The table says where to look, not how much each fix is worth.

## A pair that takes 87 seconds is not an error, and the tally said it was

`bootstraptest/test_yjit_30k_methods/p0` is a generated program of **121,024
lines** that sums to 1000000. mere-ruby gets the right answer and takes about
**87 seconds** on an unloaded machine. The harness's alarm is 60. So the pair
timed out, `perl` exited 142, and `all.sh` counted it under `err` — the same
column as a `NoMethodError`.

That put a number which moves with **machine load** into a gate. It cost a whole
investigation: the tally read `1571/12/57` against a recorded `1572/12/56`, which
reads exactly like a regression from the change in the working tree. It was not.
Rebuilding the recorded commit and running it produced **57**, with an err set
that was **byte-identical** to the new one. Nothing had regressed; the meter had
moved.

`mspec/scoreboard.sh` already knew this. It grew a **SLOW** column on 2026-08-19
for the same reason — "ran past this harness's per-file limit — working, not
aborting" is a different claim from "the interpreter aborted". bootstraptest never
got that fix, so one fact about this project had two writers and only one of them
had written it down.

Now `all.sh` reports `slow=` as its own column and `triage.sh` writes the timed-out
pairs to `bootstraptest/SLOW.txt` instead of grouping them with the causes. Both
key on exit 142/14 so the two scripts cannot disagree about what a timeout is.

**Raising the alarm is not the fix.** It was already raised once — 15 to 60,
because a 241k-line if/else chain ran ~16s and flipped the tally run to run — and
a bigger generated test walked past the new number anyway. A limit that a passing
program can cross will always be crossed by the next one; only a separate verdict
stops the tally from moving when nothing did.

The pair itself stays unpassed, and that is the honest reading: this is a
tree-walking interpreter, and 121k lines of generated method definitions cost 87
seconds. That is a speed gap, recorded as one, in a column that says so.

## Five spec files allocate past 6GB, and the sweep only bounds time

Measured with `mspec/rss_guard.sh` polling every 5s during a full sweep:

| file | RSS when the guard saw it |
|---|---|
| `core/integer/even_spec.rb` | **15.3GB** (reached in under 5s) |
| `core/integer/*` (a second file) | 14.5GB |
| `core/method/call_spec.rb` | 6.8GB |
| `core/method/*` (a second file) | 6.7GB |
| `core/rational/to_f_spec.rb` | 6.9GB |

`run_one` puts a 60s alarm on each file and no bound at all on bytes. Those are
not symmetric: at this interpreter's measured allocation rate (~2.7GB/s) a 60s
alarm still permits ~160GB, and macOS offers no `ulimit -v`/`-d` to fall back on.
The sweep is therefore a harness that can take the machine with it, and did.

The five show up in `mspec/tags/` as CRASH with the cause `(no output before
aborting)` — which reads as "the interpreter aborted" when what happened is that
the guard shot it. That text is the honest limit of where the bound currently
sits: outside `run_spec.sh`, where mere-ruby's exit status is no longer visible.
Moving it inside would let a killed run have a verdict of its own, the way a
timeout does.

What the numbers are NOT is a claim about which construct is at fault. A 15GB
`even?` spec says a bignum path is running away; it does not say which one. That
is the next measurement, not a conclusion from this one.

### The measurement, 2026-09-04: a digit was costing the whole number

Asked of the interpreter directly rather than through a spec file, and beside
the reference:

| | before | after | ruby 3.4.9 |
|---|---|---|---|
| `99999**621` | 8.72 GB | **287 MB** | 18 MB |
| `2**10000` (3011 digits) | 12.0 GB | **268 MB** | 18 MB |
| `(2**10000).to_s.size` | 15.7 GB | **286 MB** | 18 MB |
| `(1..300).reduce(:*)` (615 digits) | 0.10 GB | — | 18 MB |

The fourth row is what pointed at the answer: 615 digits cost 0.1GB and 3011
digits cost 12GB, so the cost was not in the size of the number.

`mag_add`, `mag_sub` and `mag_mul1` each built their result by prepending one
character per digit — `chr d ++ acc`. A string here is immutable, so that
allocates a fresh one of the current length every time round the loop: an
n-digit operation allocates **n²/2 bytes to produce n of them**, and none of it
returns before a safepoint. At 3011 digits one addition is 4.5 MB, and
`2**10000` did ten thousand of them, because `big_pow` multiplied `e` times
where fourteen squarings will do.

Both are fixed: the magnitude routines push into a `StrBuf`, which grows in
place, and reverse once at the end; `big_pow` reads the exponent's bits. The
loops are the same loops. (Probe first, so the claim was not a hope: 200,000
pushes into a StrBuf is 2 MB, where the same by concatenation is 20 GB.)

Ruby is 18 MB for all three, so this is not finished. What is left is a
different order of problem, and worth naming separately: a digit still costs a
byte here where CRuby packs nineteen into a 64-bit limb, the multiply is still
schoolbook where CRuby switches to Karatsuba above a threshold, and
intermediates are still not reclaimed until a safepoint. Those are three
choices, each with a known shape; the quadratic was not a choice, it was an
idiom that reads as O(n) and is not.

Five of the seven spec files the guard was shooting now run to an answer. The
two that still do not are not the same finding as each other:
`core/integer/bit_length_spec` peaks at 7.1 GB running many bignum examples in
one process that never reclaims, while `core/method/call_spec` reaches 15 GB
**with no bignum in it at all** — that one is the interpreter's own per-call
growth (see "A method call costs ~9 KB that is never given back"), and it is
the arc this one is not.

## The record was measured a slice at a time, and the untouched groups drifted

A full 28-group re-sweep against the same binary the previous slices were built
with put the total at **491/1081 MATCH** where the checked-in table said
**517/1072**. Nothing regressed between those two runs; the table had simply never
been remeasured for the groups each slice did not name:

| group | recorded | measured |
|---|---|---|
| core/float | 38 | **29** |
| core/kernel | 54 | **47** |
| core/integer | 27 | **20** |
| core/method | 13 | **8** |
| core/proc | 9 | **5** |
| core/complex | 29 | **26** |
| core/unboundmethod | 9 | **7** |

Against that, `core/env` moved 16 to 25 and `core/exception` and `core/rational`
each gained one, so the net is -26 across 1081 files. The gains are this session's
work; the losses were already pushed.

The rule the slices followed was "gate on corpus, bootstraptest, and a sweep of the
group you touched". The group is the wrong unit when the change is not group-shaped:
the alias and reflection work touched `original_name`, `canon_alias`,
`builtin_has_meth` and `===` on callables — machinery every builtin class goes
through — and then swept `core/method`, `core/unboundmethod`, `core/queue` and
`core/sizedqueue`, because those were the groups the work was *about*.

Confirmed with the binaries rather than inferred: sweeping `core/float` with the
previous commit's binary also gives 29/50, so this is the state that was already
pushed, not something the working tree did. `Float.instance_method(:inspect) ==
Float.instance_method(:to_s)` is `true` in ruby and `false` here, and
`original_name` answers `:inspect` where ruby answers `:to_s` — builtin aliases
are not in the table the new code consults.

Two file counts also moved (`core/integer` 67 to 70, `core/method` 25 to 26): the
ruby checkout the specs come from is newer than the run that recorded those rows.
A row carries no note of what it was measured against, which is why this took a
rebuild of two older binaries to tell apart from a regression.

## The locale fix named a tool, and the exposure was never tool-specific

`scoreboard.sh` has pinned `LC_ALL=C` on one `tr` since 2026-08-19, because that
`tr` was what failed the day the bug was found: a spec whose output carries bytes
that are not valid UTF-8 (core/string's `chars`, `chr`, `grapheme_clusters`) made
it exit, the captured output came back empty, and the verdict became SKIP.

`run_one` also puts that same output through `sed` and `grep`. BSD `sed` exits
"illegal byte sequence" on the same bytes, an empty `rb` is read as "ruby did not
run this file", and the verdict is SKIP again — by a second route that the first
fix did not close. Measured on core/string with one binary and one spec tree:

| locale | MATCH | DIFF | CRASH | SKIP |
|---|---|---|---|---|
| ja_JP.UTF-8 | 32 | 69 | 1 | **12** |
| LC_ALL=C | 32 | 81 | 1 | **0** |

`mspec/causes.sh` had it a third time, in awk: it stopped on the first bad byte
with "towc: multibyte conversion failure" and then wrote out what it had
classified so far as though that were everything — 430 records and 24 CRASHes
where the tags hold 584 and 28. A record that silently drops a third of its input
is worse than one that fails, because the ranking it prints still looks plausible.

Both scripts now export `LC_ALL=C` for their whole body rather than for the tool
that happened to fail. The check that this is enough is not that the number looks
right: core/string swept twice in a row gives 32/81/1/0 both times, and that
agrees with what the table already said, which is what a reproducible measurement
of an unchanged group is supposed to do.

This one cost a wrong conclusion before it was found. The contaminated sweep
showed several groups losing MATCH, and the first reading was that the record had
drifted; the second reading was that the locale explained it. Re-measuring under
`LC_ALL=C` settled it: **core/string and core/symbol were the locale, and the
other groups had really regressed.** Two causes were live at once, and each one
was a complete-sounding explanation of the other's evidence.

## A cause field held the whole process environment, and it was published

`core/env`'s specs print ENV. Once `ENV.filter` became reflectable here, the first
line on which mere-ruby and ruby disagree became a Method object whose inspect
carries **the entire environment** — and that line is copied verbatim into
`mspec/tags/` and `CAUSES.md` as the DIFF's cause.

So an 11KB "cause" was committed and pushed to a public repo, containing `PATH`,
`HOME`, `SSH_AUTH_SOCK`, `SECURITYSESSIONID`, a session id, and an internal
package-index host. One commit, at the tip; every earlier one is clean, because
before that fix `ENV.filter` raised NameError and the cause was one short line.

Three things were wrong, and only the first is about ENV:

- `strip_noise` masked the tmpdir and heap addresses and not `$HOME`. Those are
  the same kind of thing — text that identifies the machine rather than the
  interpreter — and only two of the three were named.
- **The cause field had no bound.** Its contract is "short enough to read in a
  table"; nothing enforced it. ENV is merely the first object big enough to show
  that. A large hash, a long array or a deep struct reaches it the same way, so
  the fix is a cap (`CAUSE_MAX`, 240 chars) rather than a mask for ENV.
- There was no check. `mspec/record_hygiene.sh` is now one, and it is a real
  detector rather than a claim: run against the leaking records it named both
  files and every pattern, and it fails the gate rather than warning.

What it does NOT fix is the group being environment-dependent at all. `core/env`
measures the process it runs in, so its MATCH count moves between sessions with
no change to the interpreter — 43 in one session and 25 in another, from the same
binary. A gate whose subject includes its own execution environment cannot be
compared across runs, and that one is still open.

## A spec that accepts both answers is still a DIFF, because the harness counts assertions

`core/method/source_location_spec.rb`'s "works for core methods" example is
written to accept two answers:

```ruby
loc = method(:tap).source_location
if loc == nil
  loc.should == nil
else
  loc[0].should.start_with?('<internal:')
  loc[1].should.is_a?(Integer)
end
```

ruby 3.2 answers `["<internal:kernel>", 89]` — `Kernel#tap` is genuinely written
in Ruby, in a file CRuby carries inside its own binary. mere-ruby's `tap` is a
primitive with no source file, so it answers `nil`, which is the branch the spec
puts first and the truthful answer for a method that was never written in Ruby.

Both branches pass. But they run a **different number of assertions** — one in
the nil branch, two in the other — and the gate compares mere-ruby's
`pass=/fail=/err=` line against ruby's byte for byte. So the row reads `pass=16`
against `pass=17` and stays DIFF while every example passes on both sides.

The only way to close it is to invent an `<internal:kernel>` line number for a
method that has no source, which is a worse answer than `nil`: it would name a
file that does not exist and a line inside it. The row is left DIFF.

This inverts the usual reading of the counts. A lower `pass=` here means
mere-ruby **asserted less**, not that it failed more; `fail=0 err=0` on both
sides is the part that says the behaviour agrees. Any row whose two sides differ
only in `pass=` is worth reading this way before it is treated as a gap.

## Ten CRASH rows, and what each one actually was

The 2026-09-04 sweep left ten spec files classified CRASH — mere-ruby aborting
where ruby does not. Read as a list of missing features it would have suggested
ten feature gaps. It was nothing of the kind: **four of the ten were one
algorithm each doing linear work where the answer is logarithmic**, one was a
regression I had introduced two commits earlier, and only three were genuinely
absent behaviour — and one of those three was four constructs wearing one
error message. The classification names the symptom, not the cause, and the
symptoms collapsed into far fewer causes than there were rows.

| spec file | reported as | what it was |
|---|---|---|
| `core/proc/compose_spec` | stack overflow | **my own regression**: `f >> g` is composition, the `EBin` arm hands `>>` to the dispatcher, and my new operator-in-method-form arm handed it back |
| `core/float/exponent_spec` | stack overflow | `9.5 ** 0xffffffff` walked `b * pow_flt b (e - 1)` — 4294967295 frames for an answer of `Infinity` |
| `core/integer/digits_spec` | stack overflow | `12345.digits(1)` divided by 1, which never reaches zero |
| `core/range/bsearch_spec` | stack overflow | `(0...Float::INFINITY).bsearch` MATERIALIZED the range first |
| `core/integer/bit_length_spec` | killed at the memory cap | `(2**10000).bit_length` halved a 3011-digit string 33220 times; building the number itself costs 0.27 GB, the halving 6.56 GB |
| `core/numeric/step_spec` | killed at the memory cap | `1.step(to: Float::INFINITY, by: 42).size` materialized the sequence to count it |
| `core/integer/left_shift_spec` | killed at the memory cap | `0 << (2**40)` built 2^(2**40) in order to multiply by it |
| `core/integer/right_shift_spec` | `raised StandardError, expected TypeError` | two of them: `arith_bin` is a leaf helper with no world to raise from, so every shift refusal came out as a bare `StandardError`; and `1 >> (2**40)` halved one step at a time |
| `language/constants_spec` | `uninitialized constant CS_SINGLETON4_CLASSES` | `class << obj` ran with the singleton's own name as its lexical scope |
| `language/assignments_spec` | `expected end of statement` | **four separate parse gaps in one file**; see below |
| `language/for_spec` | `expected a variable after for` | two `match` arms for the same token kind; the first won, so the splat arm was dead code |

Six notes worth keeping.

**A quadratic-or-worse inner loop reports as four different failures.** The
memory cap kills one process, the stack limit aborts another, and a third
merely takes long enough to look like a hang — but `bit_length`, `pow_flt`,
`digits(1)` and the materializing `bsearch`/`step` are all the same mistake:
walking a structure one step at a time when the answer follows from its size.
`(2**10000).bit_length` now comes from the DIGIT COUNT (`10^(d-1) <= m < 10^d`
bounds `log2 m` inside one decimal digit) with each candidate checked against a
real power of two, so the estimate decides nothing and the walk is four
divisions instead of 33220.

**A shift wider than the number is not a shift.** Every one of the shift specs'
huge-width examples — `0 << (2**40)`, `1 << -(2**40)`, `-1 << -(2**40)` — has a
trivial answer: everything is shifted out, and ruby's `>>` floors, so a
negative value lands on `-1` rather than `0`. Nothing in the spec ever needs
2^(2**40) to exist. The width is now compared against the DIGIT COUNT (a
d-digit magnitude has fewer than 4d + 8 bits, so no exact `bit_length` is
needed to decide it), and the native `shr_int` keeps the widths it can hold —
routing every shift through the bignum divide would have made `x >> 3` pay for
the fix. A decimal-string bignum still makes a genuine `1 << 100000` slow;
that is the representation, and it is a different question from these rows.

**A refusal that has no world to raise from becomes the wrong class.** The
shift specs were not asking for a feature; the behaviour was right and only its
name was wrong. Any refusal reached from a leaf helper is worth checking for
this — the helper has `fail`, and `fail` is a `StandardError`.

**`class << self` hid a missing cref for a long time.** That singleton's
ancestors include the enclosing module, so a bare constant in its body was
found by the ancestor route and the lexical one was never exercised. Only
`class << some_other_object` — whose singleton inherits from Object — showed
that the scope was wrong. The fix has to satisfy two things at once: a class
DEFINED in the body belongs to that singleton (so `class << a` and `class << b`
each get their own `X`), and a constant READ in the body continues up the
enclosing chain. Naming the enclosing module alone gave up the first, and the
second body's `CONST` overwrote the first's. The scope now keeps the singleton
as its innermost segment — `N::(sng:111)` — because `lex_const_key` already
walks a qualified name one segment at a time.

**One parse error hides every construct behind it.** `language/assignments_spec`
was a single `expected end of statement`, and the line it named was not even the
line that failed — the reported number moved every time the file was truncated.
Behind it were **four** separate gaps, each of which had to be fixed before the
next became visible:

1. `(list << :a; obj).attr, ... = ...` — a parenthesized RECEIVER as a masgn
   target. The same `(` opens a destructuring group; which one it is shows up
   only AFTER the matching close paren (a group is followed by `,` or `=`, a
   receiver by a call), and every `(` was read as a group.
2. A `;` lexes as a newline, and the scan that decides "is this a multiple
   assignment" stopped at one — so the statement above was not read as an
   assignment at all.
3. A grouped target list may WRAP after its comma (ruby/spec writes one nested
   group across five lines). Leaving the newline in place made the next target
   a `TNL`, which is not an assignment target.
4. `self[k1], self[k2] = ...` and `self::A, self::B = ...`. Only `self.attr`
   was recognised as a self-receiver target.

...and behind those, one behaviour gap: a constant write (`m::A`) was the only
target kind whose receiver was not pre-evaluated, so it ran AFTER the RHS and
the recorded evaluation order came out reversed. The file now MATCHes.

Fixing #2 alone turned a clean parse error into a SIGABRT with no output at all
— worse than the failure it replaced, because a multi-line grouped target then
drove the parser somewhere it could not report from. A change that widens what
a scanner accepts has to be paired with the parser actually handling the wider
input.

**Two `match` arms for one constructor make the second dead.** `parse_for_vars`
had `Cons (TP lp, r0)` for the paren form and, further down, `Cons (TP star, r)`
for the splat. The compiler said nothing; every `for *r in` reached the first
arm, failed `is_lparen`, and raised "expected a variable after for" — the error
of the arm that did not want it.

### The result

| | before | after |
|---|---|---|
| ruby/spec CRASH | 10 | **0** |
| ruby/spec MATCH | 750 | **756** |
| runs killed at the memory cap | 3 | 0 |
| corpus | 170 | 175 |
| bootstraptest | `pass=1586 fail=19 err=54 drift=37` | unchanged |
| rgtest / bundlertest | baseline | unchanged |

Five of the ten files now MATCH outright (`bit_length`, `exponent`, `digits`,
`for`, `assignments`); the other five report an ordinary DIFF. The sweep was
measured with one pinned binary from end to end, and `mspec/rss_kills.log` is
empty.

### What is left in `core/range/bsearch_spec`

The row is DIFF, not CRASH, and the 18 remaining assertions are all the same
thing: ruby's float `bsearch` bisects the **integer encodings** of doubles, so
`±Float::MAX` and `±Infinity` are ordinary elements of the search and come back
as answers. mere-ruby bisects the doubles themselves, which cannot reach
`-Float::MAX` from an `-Infinity` bound (an infinite bracket end halves to NaN,
so the bracket is first narrowed by probing outward). Closing it needs a
double↔int64 bit mapping, which this language has no direct way to write —
`ldexp` is the only libm route in, and there is no `frexp` with an out-parameter.

## `defined?` was answering a different question, 116 times in one file

`language/defined_spec.rb` failed 116 of its assertions — the largest single
concentration of failures in the record, and all of one keyword. Working it
down took eleven separate rules, and the shape of the mistake was the same in
most of them: **mere-ruby was answering "is there a method with this name",
where ruby asks something narrower.**

The rules, in the order the oracle gave them up:

1. **`&&`, `||`, `and`, `or` are control flow, not method calls.** They answer
   `"expression"` however undefined their operands are, and nothing is
   evaluated. `EBin (_, _, _) -> "method"` covered them along with `+` and
   `==`, and that one line was most of the 116.
2. **Every other operator IS a method call, and ruby EVALUATES its operands.**
   `defined?(1 == nope)` is nil because evaluating `nope` raises;
   `defined?(DS.side_effects == 1)` really does run `side_effects`. Then it
   asks whether the value the left operand produced *has* the operator, which
   is why `defined?(DS.side_effects / 2)` is nil while
   `defined?(DS.fixnum_method / 2)` is `"method"`.
3. **A desugared string or regexp literal is `"expression"`**, not the `+`
   chain it is built from — including one whose interpolation would raise,
   because `defined?` never evaluates it. The lexer opens both with an empty
   `TStrL`, so the leftmost leaf of the chain is the marker.
4. **`a[0] = 1` is the `[]=` CALL** (`"method"`); `x = 1` is an
   `"assignment"`. Only a plain `=` splits that way — an op-assign is
   `"assignment"` whatever it writes through — and the two tokens before the
   `=` say which.
5. **`$!` and `$~` are `"global-variable"` even when nothing was raised or
   matched** (MRI special-cases them, and the spec says so in a comment).
   `$&`, `` $` ``, `$'` and `$+` are read out of `$~`, so they follow the last
   match rather than having slots of their own.
6. **A bare word inside `defined?(...)` is taken as a NAME by the parser**, so
   `__LINE__` never becomes an `EInt` and `break` never becomes an `EFlow`.
   Read as names they were neither a local nor a method, and every one of them
   was nil where ruby says `"expression"`.
7. **An array literal is defined only if every element is.**
8. **The answer is a frozen string**, which the spec checks. The parser answers
   some forms without evaluating them, and those went out unfrozen until they
   were routed through the same wrapper as everything else.
9. **`defined? super` without parens is a real super node** — the
   parenthesised spelling reaches `EVar "super"` instead — so that arm was
   missing and all of them answered `"expression"`.
10. **`super` walks the ancestors, modules included**, exactly as a real super
    does. Reading only the direct superclass missed every super that lands in
    an included module, which is the shape ruby/spec uses to test it.
11. **A constant read walks the lexical nesting and then the ancestors.** Only
    the bare name was tried, so `defined?(MixinConstant)` inside a class that
    includes `Mixin` was nil.

116 failures became 8. Five of the remaining eight are `defined?` asked about a
receiver's method in ways this dispatcher cannot yet answer; two are
`const_missing` suppression; one is the `$~`-in-a-block gap below. ruby's own
side of that file fails one assertion and errors on five, all of them this
shim's missing mocks rather than the interpreter's.

### ...and `respond_to?` did not know the operators

Rule 2 needs `1.respond_to?(:/)`, and it was **false** — as were `+ - * % **`,
the bit operators, the shifts and the orderings, on every primitive. The
dispatcher answers `1.send(:+, 2)` and `1.+(2)` through one allowlist, so the
question and the call were the same fact spelled two ways and only one of them
was right. Every arithmetic operator was invisible to a duck-type check.

The operator sets are now asked **per receiver kind**, from ruby: a Float has
no `<<` or `~`, a Complex has no ordering, a Hash orders but does not add, an
Array has `&` and `|` but no `^`. `!` and `===` come from Object and belong to
everything. Symbol had no arm in `respond_to?` at all, so `:s.respond_to?(:to_proc)`
was false for a method that works; its list was built by asking mere-ruby to
CALL each of ruby's Symbol instance methods, so the claim cannot be wider than
the implementation.

## `$~` is scoped to the frame that matched, and a block is not a frame

```ruby
def yielder; yield; end
"abc" =~ /a(b)c/
yielder { $~ }     # ruby: #<MatchData "abc" 1:"b">   here: nil
```

`$~` (and with it `$1`..`$9`, `$&`, `` $` ``, `$'`) is frame-scoped: a method's
match is invisible to its caller and the caller's invisible to the method.
mere-ruby implements that by saving and clearing one global slot around each
method frame, and **the comment on that code asserts the wrong rule** — that a
block is not a frame and shares the method's. It does share a frame, but the
frame it shares is the one it was DEFINED in, not the one it is yielded into.
So a block passed to a user-defined method sees that method's (empty) match
instead of its own scope's.

A block passed to a BUILTIN is fine (`[1].each { $& }` works — no frame is
made), and `proc.call` and `lambda.call` are fine, so the gap is narrow: a
block that reads its caller's match while yielded from a user-defined method.

Closing it properly means `$~` living in the frame rather than in a global,
with the read walking the env chain — and the eighteen places that publish a
match are leaf regexp helpers with no env to write into. The single global slot
is what makes them possible, so this is a design change, not a patch.

The visible cost meanwhile: a helper like `def show(l); puts yield; end` cannot
be used to test the match globals, because it tests this instead. corpus 176
reads them at top level for that reason.

## The predefined globals accepted everything, and one refusal found a wrong default

`language/predefined_spec.rb` failed 75 of its assertions, and almost all of it
was one shape: **mere-ruby accepted every assignment and answered nil for every
switch**, where ruby refuses, coerces, or has a default.

| | ruby | was |
|---|---|---|
| `$& = ""` written literally | SyntaxError `Can't set variable $&` | silent write |
| `alias $x $&` then `$x = ""` | NameError `$x is a read-only variable` | silent write |
| `$! = []`, `$: = []`, `$" = []`, `$< = []`, `$? = []` | NameError, every spelling | silent write |
| `$/ = 1` | TypeError `value of $/ must be String` | silent write |
| `$-0 = 1` | TypeError `value of $-0 must be String` | silent write |
| `$; = 1` | TypeError `value of $; must be String or Regexp` | silent write |
| `$~ = 1` | TypeError `wrong argument type Integer (expected MatchData)` | silent write |
| `$. = "x"` | TypeError, and `#to_int` converts | silent write |
| `$0 = nil` | TypeError, and `#to_str` converts | silent write |
| `$stdout = obj` with no `#write` | TypeError `$stdout must have write method, Object given` | silent write |
| `$VERBOSE = 1` | `true` — only nil/false/true are kept | `1` |
| `$-d`, `$-v`, `$-w` | aliases of `$DEBUG` / `$VERBOSE` | separate slots reading nil |
| `$-a`, `$-l`, `$-p` | `false` | `nil` |
| `$+` | the last NON-NIL capture | `nil` |
| `$_` after `gets` | the line read, `nil` at EOF | `nil` always |
| `STDOUT.external_encoding` | `nil` (STDIN has one) | NoMethodError |
| `STDOUT.set_encoding(a, b)` | records both, answers self | NoMethodError |

**The long spellings are now real aliases**, not separate slots. `$LOAD_PATH`,
`$-I`, `$LOADED_FEATURES`, `$FILENAME`, `$PROGRAM_NAME` and `$-0` had slots of
their own that happened to hold the same array as `$:` / `$"` / ... — which made
`.equal?` accidentally true while `object_id` disagreed, and left `$-I` with
nothing keeping it in step. Three readers had to be moved onto `gvar_slot` with
them: the one that searches the load path and the two that record a loaded
feature read the long spelling directly, and aliasing it emptied that slot.
`require` stopped working entirely until they were found — the same rule written
in four places, and only one of them changed.

### ...and `$.` was nil where ruby starts it at 0

The `$.` refusal above broke **bundlertest completely**, and the trace pointed
at rubygems:

```ruby
saved_lineno = $.           # rubygems/stub_specification.rb
...
ensure
  $. = saved_lineno         # TypeError: no implicit conversion from nil to integer
end
```

rubygems saves and restores `$.` around every gemspec stub it reads. In ruby
`$.` starts at **0**, so restoring it is harmless; here it started at **nil**.
The check was right and the value it refused was this interpreter's own default,
which nothing had ever read strictly enough to notice.

Worth keeping: **that failure could not come from the spec.** The spec reads
`$.`; only real third-party code writes it back. A refusal is worth running
against the gates that execute someone else's library, not only against the
suite that describes the behaviour.

`predefined_spec` went from 75 failures to 25. What is left is the encoding of
the matched string (7 — `$&` has to carry the source string's encoding, and the
spec compares `Encoding` objects by identity), the `$~`-in-a-block gap above
(5), `$@` as a rescued exception's backtrace (2), and singles.

## Four layers so a secret cannot reach a record again

The leak above was masked and the history rewritten, but "we added the missing
name to the list" is what was said in August too. What follows is what changed
so that the *class* of accident is closed, and every layer was poison-tested --
run against a record that really does hold a secret-shaped value -- before
being trusted.

### 1. Elimination: the spec subprocesses get an ALLOWLISTED environment

`mspec/run_spec.sh` now starts both interpreters under `env -i` with an
explicit list: `PATH`, `HOME`, `TMPDIR`, a fixed `LANG`/`LC_ALL`, and the
`RBENV_*` / `GEM_*` / `RUBYOPT` / `RUBYLIB` values they need to find a stdlib.
Anything else on the machine is simply not in their environment.

This is the layer that matters, because the other three are all "notice it
afterwards". A variable added to this machine tomorrow -- any name, any
contents -- cannot reach a record, because the process that would have printed
it was never given it.

It was worth checking whether the dump could be removed at the source instead,
and it cannot: **ruby does this too.** `ENV.method(:filter).inspect` is 6143
characters of environment under ruby 3.4.9 and 4845 under mere-ruby. The
receiver is part of `Method#inspect` on both sides, so agreeing with ruby means
carrying it.

The same change closes the drift this file has had open on `core/env`: its
MATCH count moved between sessions with no change to the interpreter, because
its subject WAS the session. The subject is now that list.

### 2. The mask collapses a hash literal WHOLE

`{"` up to its `}` (or to the end of a clipped line) becomes `{...}`. Two
earlier versions tried to keep the keys and rewrite only the values, and each
failed differently:

- the first knew only ruby 3.4's `"K" => "V"` spacing. The records span the
  reference-ruby upgrade and 3.2 writes `"K"=>"V"`, so **three older commits
  kept the token through the first pass of the scrub** -- the same question
  asked in one spelling.
- the second matched pair by pair and ran off its quote boundaries on a line
  the other masks had already rewritten, producing
  `{"K" => "V"LC_ALL" => "en_US.UTF-8"`: a mask that leaves half of what it was
  meant to remove.

Collapsing costs a little readability -- an ordinary `{"a" => 1}` in a cause
goes too -- and removes a whole class of accident, because there is no boundary
left to get wrong.

### 3. The check is STRUCTURAL, not a list of names

`record_hygiene.sh` refuses any record containing `{"` at all. It still carries
the named patterns for home paths and the tmpdir, but the environment is no
longer enumerated: the list is what failed, and `CLAUDE_CODE_SESSION_ID` being
on it while the token beside it was not is the whole argument.

### 4. It is REQUIRED, in three places

- `a/gates.sh` runs it first and exits 3 if it fails, before anything that
  takes time.
- `.github/workflows/ci.yml` runs it as its first step, so it is enforced for
  anyone, not only for whoever remembers.
- `.githooks/pre-push` refuses the push. Install it with
  `git config core.hooksPath .githooks` -- git does not share hooks, so this
  one is a local guard rather than a repository guarantee, which is why the CI
  job exists as well.

The reason for the third layer is not that the second was wrong. It is that on
2026-09-04 the push-time check was run **by hand**, looked for the previous
incident's shapes, and reported clean -- and a check nobody is required to run
is a check that gets skipped on the day it matters.

## A range is valid when `<=>` answers, not when its class is on a list

`(["a"]..["f"])` is an ordinary ruby range. `Array#<=>` is element-wise, so the
endpoints compare, so `Range.new` accepts them. mere-ruby raised
`ArgumentError: bad value for range` at CONSTRUCTION, because it decided
validity by enumerating the kinds it knew compared: numeric, String, Symbol,
and an object whose class defines `<=>`. Array was not on that list.

The comment above the check already stated ruby's actual rule -- *"does the
class define `<=>` is NOT the question ruby asks; ruby asks whether `lo <=> hi`
ANSWERS"* -- and the code below it still enumerated kinds. Asking is now what
it does: `cmp_possible_w`, which for an object invokes its own `<=>` and reads
a nil as "no", and for two Arrays asks `arr_spaceship_w` (Array#<=> itself,
cycle guard and nested pairs included) rather than restating the rule a second
time. `([1]..[2])` is valid, `([1]..["a"])` is not, and `([1,[2]]..[1,["a"]])`
is refused by the pair that decides.

Refusing at construction hid every later question about such a range. Once it
was built, seven more answers were wrong -- and they were wrong for a second,
separate reason.

## The BEGIN alone decides whether a range can be walked

ruby walks a range from its begin, comparing against its end. So the begin
alone decides whether a walk is possible, and the end only has to be something
the walk can compare against:

    (1..10.0).max(2)          # => [10, 9]     -- integer begin, Float end
    (1.0..10).max(2)          # => TypeError: can't iterate from Float
    (["a"]..["f"]).max(2)     # => TypeError: can't iterate from Array
    (["a"]..["f"]).min        # => ["a"]       -- no walk needed
    (["a"]..["f"]).minmax     # => [["a"], ["f"]]
    (["a"]...["f"]).minmax    # => TypeError -- an exclusive end must be NAMED

mere-ruby decided walkability from EITHER endpoint, so all three `(1..10.0)`
forms were refused, and it hard-coded the class in the message, so
`(["a"]..["f"]).max(2)` reported *"can't iterate from Float"*. The question is
now asked in one place (`rng_walk_from`) and the message names what it was
asked about.

That question turned out to be written in THREE spellings. `rng_iter_refusal`
-- the one `#to_a` consults -- had an arm for an integer begin with a bignum
end but none for a bignum BEGIN, so `(2**64..2**64+2).to_a` said "can't iterate
from Integer" while `#each`, `#map`, `#count` and `#include?` all walked the
same range happily. The third spelling now derives from the first.

## An empty list reads as "no elements", never as "cannot iterate"

`range_vals_raw` answers `Nil` for a range it cannot walk. Every caller read
that as *no elements*, so a whole family of methods answered instead of
refusing:

| | ruby | mere-ruby was |
|---|---|---|
| `(["a"]..["f"]).sum` | TypeError | `0` |
| `(["a"]..["f"]).first` | `["a"]` | `nil` |
| `(["a"]..["f"]).first(2)` | TypeError | `[]` |
| `(["a"]..["f"]).minmax` | `[["a"], ["f"]]` | `[nil, nil]` |
| `(..5).sum` | TypeError | `0` |
| `(1.0..3.0).sum` | TypeError | `0` |
| `(t1..t2).to_a` | `can't iterate from Time` | `can't iterate from Object` |

Two shapes of bug in one table. The refusals are missing because an empty list
is indistinguishable from an empty range; the endpoint answers are missing
because `#first`, `#min` and `#minmax` never needed the walk in the first
place. And `class_name` reads any object as `Object`, so even the refusals
mere-ruby did produce could not name the class -- naming it needs the world,
which is why the object cases are now answered at the world level, where
`display_cls_msg` can.

## A bignum bound is not an unwalkable bound

`(2**64..2**64+2)` has three elements. `(1..2**64)` has a size, a count, a sum
and a first two -- ruby answers all four instantly, because none of them is a
walk:

    (1..2**64).size      # => 18446744073709551616
    (1..2**64).count     # => 18446744073709551616
    (1..2**64).sum       # => 170141183460469231740910675752738881536
    (1..2**64).first(2)  # => [1, 2]

`#size` and `#count` are arithmetic on the bounds; `#sum` is Gauss; `#first(n)`
counts n times from the begin. mere-ruby materialised the range for all of
them, and materialising gave up on a bignum end, so the answers were `nil`,
a TypeError, `0` and `[]` respectively. They are arithmetic now, on decimal
strings, so the width of the bound does not matter.

`#to_a` and `#each` DO walk, and now walk bignum bounds -- up to a million
elements, past which the walk is not attempted (that is where ruby exhausts
memory rather than answering).

## `#minmax` is `#min` and `#max`, and has to agree with them

mere-ruby computed `#minmax` a second way -- materialise the range, take the
ends of the list -- and it disagreed with the very methods it is defined as:

    (1...10.0).minmax   # ruby: TypeError (cannot exclude non Integer end value)
                        # mere: [1, 9]
    (1.5...3).minmax    # ruby: TypeError (cannot exclude end value with non
                        #                  Integer begin value)
                        # mere: [nil, nil]

Both of those are `#max`'s refusals, and `#max` was already producing them
correctly when asked directly. `#minmax` now asks `#min` and `#max`, so there
is one rule rather than two. An empty range still answers `[nil, nil]`,
because that is what `#min` and `#max` say.

## `#size` is not "how many elements" but "how many WITHOUT walking"

    (1..10).size        # => 10
    ("a".."f").size     # => nil     -- walkable, but not counted
    (["a"]..["f"]).size # => TypeError
    (1.5..3.5).size     # => TypeError  (ruby 3.4; 3.2 answered 3)
    (Succ(1)..Succ(3)).size  # => nil  -- an object range with #succ

Three different answers for three different begins, and mere-ruby had one:
count the elements. `("a".."f").size` was already nil, but an object range with
`#succ` answered 3 (it had the walked array to hand), a Float begin answered 3,
and an Array begin answered nil.

## Membership in a half-open range says so in ruby's words

    ("aa"..).include?("a")   # => TypeError: cannot determine inclusion in
                             #    beginless/endless ranges
    (["a"]..).include?(["b"]) # => the same message

A walk needs both ends. mere-ruby raised the WALK's error there instead --
`can't iterate from String` -- naming the missing end for a question that never
got as far as iterating. Numeric and Time endpoints still compare, so
`(1..).include?(5)`, `(1.5..).include?(2)` and `(t1..).include?(t)` are all
true.

## One question, four places to answer it: Range#inspect

`p (a..b)` inspected the bounds through the world and printed `Cmp(1)..Cmp(2)`.
`(a..b).inspect` fell through to the world-free printer and said
`#<object>..#<object>`. `(a..b).to_s` said the same. An ARRAY holding those two
objects printed them correctly -- which is the tell: a container that knew how,
next to one that did not.

The world-free printer cannot dispatch a user's `#inspect`, so a Range asked
for its own rendering has to be answered where the world is. It is, now, in
both spellings -- and this is the same shape as the note two sections up about
`respond_to?` and the operators, and the one about `rng_iter_refusal`: **when a
question has more than one spelling, the spellings drift.**

## What ruby cannot answer, a corpus program cannot ask

`(0...2**64).max(2)` is arithmetic for mere-ruby and an infinite enumeration
for ruby: `Range#max(n)` hands off to `Enumerable#max(n)`, which walks. The
reference never returns, so the line cannot go in a corpus program -- not
because mere-ruby is wrong, but because the oracle has no answer to compare
against. Corpus 179 says so where the line would have been.

The same asymmetry, the other way around, is why the reference is run with
`$stdout.sync = true` when locating a hang: a block-buffered pipe loses
everything the process printed before it was killed, so "ruby produced no
output" read as "ruby failed immediately" when ruby had in fact printed 90
lines and then hung on line 91.

## Time is a stub — SUPERSEDED, and every sentence of it is now false

⚠ **Kept because a reader who greps for `strftime` lands here first.** What this
entry said, and what is true instead:

| this said | now |
|---|---|
| `Time#strftime` is undefined | implemented in the core prelude; matches the reference over the flag, width, `%:z`, `%^a` and `%N` forms |
| `#zone`, `#utc_offset` are undefined | both answer |
| `#to_s` / `#inspect` render `#<Time:0x...>` | they render `1970-01-01 09:00:00 +0900` |
| the formatting is untouched | see also *Time keeps its subsecond now*, below |

What Time DOES have is `<=>` (in the dispatcher, not the method table), which is
why Time ranges compare, cover and refuse to walk exactly as ruby's do. That
sentence is the only one that survived.

## A block used to leak into the calls made inside a proc (fixed)

    def w(&b); b.call; end

    (0...2**64).min(2)        # => [0, 1]
    w { (0...2**64).min(2) }  # => []      <- mere-ruby, before

A plain call -- no block literal, no `&` -- passed the FRAME's block on, so
inside a proc invoked through an `&b` parameter every builtin that asks "was a
block given?" saw one that was never passed. `yield` never had the problem
(it runs the body under no block); `&b` + `#call` did, and every ruby/spec
example runs in exactly that shape, which is why min_spec disagreed with the
same expression typed at a prompt.

The fix is two lines: the receiver call's final dispatch hands `invoke_val_c`
an empty block instead of `blk`. The frame block is still what `yield` reads.
Twenty-nine block-sensitive builtins were checked in that shape before and
after (they were already right, because the iterating path is chosen before
the question is asked); corpus, rgtest, bundlertest, bootstraptest and a
twelve-file spec sample did not move by one assertion. Corpus 181 pins the
shape.

## `(0...Float::INFINITY).max` -- fixed, and a retraction

This file said the one-branch fix took mere's type inference "from 73 seconds
to over 10 minutes" and blamed a quadratic cliff. That was wrong. Re-timed in
isolation the next morning, the same branch compiled in 77 seconds, in all
three shapes tried (bind the flag only; a helper outside the chain; the inline
form itself). The slow compiles had another cause -- most likely a compile
orphaned by a timed-out command and still running while the next attempts
were timed -- and "reverting made it fast again" coincided with that orphan
finishing. The branch is in: an excluded infinite end is "cannot exclude non
Integer end value", as ruby says.

## The mspec shim's mock used to ignore `.with` (fixed)

    @x.should_receive(:<=>).with(@y).and_return(-1)
    @x.should_receive(:<=>).with(@x).and_return(0)

`MockObject#method_missing` answers from the FIRST registration for that
symbol, so both send -1. Six of `core/range/minmax_spec`'s nine examples error
under BOTH mere-ruby and ruby because of it -- the shim is the limit there,
not either implementation. Two more errored under mere-ruby alone, and those
were real: `cmp_possible_w` reads a bare object as comparable with ITSELF
(Object#<=> is 0 for the same object) while `cmp_vals_w` sent that same pair
to the world-free comparison, which raises. Two functions answering "can these
compare?" and "what IS the comparison?" have to agree, or the first one's yes
walks straight into the second one's raise.

`.with(args)` is recorded now and `method_missing` answers from the first
registration whose arguments match (one without `.with` matches any call).
core/range/minmax_spec went from six shared errors to MATCH.

## A singleton class is a second name for the same class

    t = Time.utc(1970)
    def t.succ; self + 1; end
    t + 1                  # => "Integer can't be coerced into Object"  <- before
    t == Time.utc(1970)    # => false                                    <- before

`def t.succ` gives the object a singleton class, and from then on the
bookkeeping name of its class is "(sng:111)" rather than "Time". Every place
that compared the class name to the literal "Time" -- the operator table, the
arithmetic arm, the primitive-equality list, the routing into the Time
methods, the builtin `<=>` lookup -- stopped matching, and the object fell
through to Object's answers. `display_cls` resolves a singleton to the class
it stands for; those comparisons go through it now. ruby/spec's Range#each
Time example is exactly this shape, and it is why the example was a TypeError.

The same family: `[t1] == [t2]` and `[t1].include?(t2)` compared identity
while `t1 == t2` alone was true, because the element search asked only the
method table for a `==` and Time's is a primitive. `has_own_eq` answers both
questions in one place now.

## The `#succ` walk stepped past the end

ruby's walk yields the END object itself when the walk reaches it and asks
`#succ` no further. mere-ruby asked `#succ` of a value that merely EQUALLED
the end and reached an object the end never was -- a Time one second on,
without the singleton `#succ` the spec had defined on the end -- and raised
NoMethodError where ruby was already done. At the end, the end is the last
element.

## `Range#bsearch` over doubles bisects the ORDINAL

A double's sign, exponent and fraction read as one integer order exactly like
the values do, so bisecting ordinals visits every double once and can land on
Infinity (ordinal 2047 * 2^52) and Float::MAX (one below). Doubling outward
from a finite point never got there: `(-inf..0.0).bsearch { true }` answered
-1.8e19 after 64 doublings where ruby answers -Infinity, and an excluded
infinite end was approached rather than refused.

Two ordinals of opposite sign do not subtract: the difference between the
ordinals of -Infinity and +Infinity does not fit an int, and `lo + (hi - lo)
/ 2` produced a garbage midpoint, so `(-inf..inf).bsearch { |x| x >= 3 }`
answered Infinity. The midpoint is `lo/2 + hi/2` (the float bisection had the
same note for the same reason). When the bracket closes, the lowest candidate
is asked directly, so a boundary that satisfies is the answer --
`(1.0..3.0).bsearch { |x| 3.0 - x }` is 3.0, which a midpoint walk never
lands on.

## `Range#step` over Floats and Strings, and a zero step

Float bounds on either side make an ArithmeticSequence, exactly as
`1.0.step(2.0, 0.5)` does, and the block form walks `begin + i*step` for a
count computed once. The exclusive count follows ruby_float_step_size: after
flooring with the error allowance, one more term still counts if it lands
strictly before the excluded end, so `(1.0...55.6).step(18.2)` has four terms
(bugs.ruby-lang.org/issues/16612); the floor alone said three.

A String range steps by `#succ` k times per yield, a Float step there is "no
implicit conversion of Float into String", and without a block the result is
a plain Enumerator (nothing is added). A zero step is refused when the
sequence is MADE, block or not. A beginless numeric range makes the sequence
(ruby/spec asks its class) and walking it is the TypeError; with a block ruby
says "#step iteration for beginless ranges is meaningless" for every kind of
end. A stray object as the step makes a plain Enumerator and is refused when
walked.

`(1..).step(Object.new).first(1)` is [1] in ruby (the begin is yielded before
the step is ever added) and a TypeError here. Not in ruby/spec's unguarded
set; left.

## `ruby_version_is` is a no-op in the shim

The shim skips every `ruby_version_is` block, on both sides. mere-ruby
reports RUBY_VERSION 3.2.2 and the reference is 3.4.9, so honouring the
guards would run DIFFERENT subsets on the two sides and the record would
compare different examples. Skipping them is the cheaper asymmetry -- but it
means the guarded examples (String `#step` with a String step, beginless
`#step` refusals, `#to_int` conversions of a step) are unmeasured, not
passing.

## Ranges are values, so `dup` is the same object

    r = (1..2)
    r.dup.equal?(r)   # ruby false, mere-ruby true

A Range is an immediate value here; `dup`, `clone` and `equal?` see one
value. Giving ranges heap identity is a representation change, not a Range
fix, and core/range/clone_spec and dup_spec are the two files it costs.

## Time as a Hash key — and the reason is not the one this entry used to give

```ruby
{Time.at(5) => 1}[Time.at(5)]   # nil, where ruby answers 1
Time.at(5).hash == Time.at(5).hash   # true
Time.at(5).eql?(Time.at(5))          # true
```

⚠ **This entry used to say "Time's `eql?` and `hash` are still identity".**
They are not, as of the work that gave Time `#hash`: both answer from the
INSTANT, and the two lines above prove it. The lookup still misses, so the
cause is somewhere else, and knowing which is the difference between a
half-hour fix and a wrong one.

**Where it actually is.** Hash's key path consults `hash` and `eql?` through
the METHOD TABLE. A user-defined class that defines both is looked up
correctly:

```ruby
class K
  def initialize(v) = @v = v
  def hash = @v.hash
  def eql?(o) = o.is_a?(K) && o.instance_variable_get(:@v) == @v
end
{K.new(1) => :x}[K.new(1)]   # :x, here and in ruby
```

Time's `hash` and `eql?` live in the DISPATCHER, not in a method table, so the
key path does not find them and falls back to identity. This is the same
shape as *Reflection cannot ENUMERATE a builtin class's methods*: a name the
dispatcher answers is invisible to anything that looks the name up rather than
calling it.

**What fixing it would take.** The Hash key path asking the dispatcher when
the method table has no answer — which is the general fix, and would close
this for every builtin-dispatched class at once rather than for Time.

## Adding a statement to a prelude method can OOM the interpreter at startup

The prelude is parsed and evaluated at every startup, and the parser walks a
statement list by NON-TAIL recursion (see PAIN.md §M9). Adding one `if` to each
of two prelude methods -- six lines of Ruby -- was enough to turn `p 1` into a
SIGKILL: the walk commits the whole 512 MB stack the build asks for and the
kernel takes the process before any `SystemStackError` can be raised. Folding
the same three refusals into ONE `if/elsif/elsif` (same behaviour, one
statement instead of three) fits again.

That means the prelude is sitting AT a cliff, not near one, and the next two
lines added to it may not fit either. There is no gate for this: the symptom is
"every program produces no output", which no scoreboard row expresses, so it
has to be noticed by running the interpreter once after touching the prelude.
The fix is the one PAIN.md already names -- a tail-recursive (or explicitly
stacked) statement walk -- and until then a prelude change is measured by
whether `mere-ruby -e 'p 1'` still prints.

## `Enumerator::Lazy` has six operations, and `with_index` is not one of them

The lazy pipeline is a list of ops replayed by a driver object, and the driver
knows `map` / `select` / `reject` / `filter_map` / `take_while` / `drop_while`
(block ops) plus `take` / `drop` (integer ops). `with_index` needs the driver to
carry a counter of its own, which is a change to the pipeline rather than a new
entry in a table -- so `[1, 2].lazy.with_index` is a NoMethodError and the
enumerator printer's lazy branch has an untested shape (`#<Enumerator::Lazy:
#<Enumerator::Lazy: [1, 2]>:with_index(3)>`).

## A custom RNG is accepted and ignored

`[1, 2].shuffle(random: obj)` and `#sample(random: obj)` do not call `obj.rand`:
the keyword is parsed and dropped, so an object that cannot answer `rand` is
shuffled without complaint where ruby raises NoMethodError, and a mock that
counts its calls sees none. Honouring it means routing the Fisher-Yates draws
through the object (a Float answer scales by the range, an Integer is used as
is), which is a change to the shuffling itself; core/array/shuffle_spec and
sample_spec are the two files it costs.

## Reflection still cannot enumerate a builtin's own methods

`Comparable.instance_methods` is `[]`, `Complex.private_instance_methods(false)`
is `[:initialize]` where ruby answers `[:marshal_dump]`, and
`Integer.respond_to?(:sqrt)`, `Hash.respond_to?(:[])`, `Process.respond_to?(:pid)`
and `Signal.respond_to?(:list)` are all false while the calls themselves work.
The class-method side of respond_to? reads a curated list
(`builtin_class_method`), and `.new` is claimed for every class -- including
Integer and Float, which have none. The general answer is the one the arity
table gave the instance side: a generated table, asked from the oracle. A hand
kept list is what is there now, and it is as incomplete as the last person's
attention.

## `loop` without a block is a NameError

`loop` is a special form in the evaluator rather than a method, so `loop` with no
block reports "undefined local variable or method 'loop'" instead of answering
the infinite Enumerator ruby gives (`loop.first(3)` is `[nil, nil, nil]`).

## A singleton class prints its object by id, not by inspect

`"y".dup.freeze.singleton_class.inspect` is `#<Class:str:526>` where ruby writes
`#<Class:#<String:0x...>>`. Both halves are unstable (an address on one side, an
internal handle on the other), so no spec compares them -- but the shape differs:
ruby nests the object's own inspect and this prints a kind and a handle. The
same printer answers `#<Class:#<Object:0x..>>` correctly for a user object, so
it is the primitive branch of `prim_sng_cls` that names itself differently.

## A top-level `return` inside a block is an internal failure

`[1].each { return }` at the top level of a script stops the script in ruby (a
top-level return is allowed, and a block inherits it). Here the return unwinds
past every live frame -- there is no method frame to consume it -- and the
driver reports `mere-ruby: (unhandled return)` with exit status 1. The
LocalJumpError path added for a DEAD home frame deliberately does not cover
this: `home == 0` means "no defining method", which is the top level, and ruby
does not raise there either. What is missing is the top level's own frame as a
return target.

## A NaN hash key is not found by the object that stored it

```ruby
n = Float::NAN
h = {}; h[n] = :v
h[n]        # ruby: :v    here: nil
h.key?(n)   # ruby: true  here: false
```

Ruby's hash lookup compares the REFERENCE first, inside the bucket, so a key
whose `eql?` answers false about itself still finds its own entry -- and NaN is
exactly such a key (`n.eql?(n)` is false in both). A *different* NaN correctly
finds nothing, in ruby and here.

⚠ **This needs object identity for Floats, which this interpreter does not
have.** A Float is `VFlt f`, a value: `equal?` and `object_id` compare the
bits, so two distinct NaNs are indistinguishable here --
`Float::NAN.equal?(0.0/0.0)` is `true` here and `false` in ruby. Implementing
the rule means giving Floats handles the way Strings and Arrays have them,
which touches every float operation in the interpreter.

Measured cost of leaving it: **zero spec rows**. No file under core/hash tests
a NaN key (the grep that suggested otherwise was matching "ba*nan*a"), and
`assoc_spec` / `rassoc_spec` both MATCH. The hash index excludes NaN for the
same reason -- a content digest cannot tell two NaNs apart -- so this gap is
one place, not two.

## Copying a Hash re-hashes its keys, so a stale container key comes back

A Hash entry here is found through the digest its key had when it was STORED
(`hash_index`), which is ruby's rule: mutate a key in place and it stops
finding its own entry.

```ruby
h = {}; res = []; res << "one"; h[res] = :v; res << "two"
h.key?(res)        # false, in ruby and here
h.dup.key?(res)    # ruby: false    here: TRUE
h.merge({}).key?(res)            # same
h.select { true }.key?(res)      # same
```

⚠ **Every operation that BUILDS a hash stores each key under the digest it has
at that moment**, so a copy re-hashes a key that has drifted from the digest it
was first filed under. Ruby copies the stored hashes with the table. Matching it
means carrying the per-entry digest through `dup`, `clone`, `merge`, `select`,
`reject`, `transform_values`, `to_h` and every other producer -- the digest
would have to become part of what a Hash IS here, rather than a side index.

Measured cost of leaving it: **zero spec rows**. The observable version of this
gap -- `[]` and `key?` disagreeing about the same key, which made
`Set#classify` raise `nil.add` -- is fixed: every keyed read door (`[]`,
`key?`, `has_key?`, `member?`, `include?`, `fetch`, `fetch_values`, `delete`)
now goes through the index, so they agree. What is left is only the copy.

`#rehash` is the supported way to file the keys again, in ruby and here.

## `# frozen_string_literal` is read where the literal RUNS, not where it is written

```ruby
# a.rb  (no magic comment)      # b.rb  # frozen_string_literal: true
module B; def self.call; "t"; end; end
B.call.frozen?   # ruby: true    here: false
```

The magic comment is a property of the FILE A LITERAL IS WRITTEN IN. Here it is
read from one slot that the loader sets as each file is parsed and restores as
that file finishes, so a method defined in a frozen-literal file and called
from an ordinary one builds unfrozen strings -- the loader had long since put
the outer file's answer back.

⚠ **Implemented, measured, and taken out again.** Recording the answer per file
and asking "which file is the running statement from" is correct and costs
**10% of a literal-heavy program** (every string literal in the program asks).
Resolving it once at each file boundary instead moves the cost to the two
places that stamp the current file -- one of which is the method-frame restore,
on every return -- and cost **13% of a method-call-heavy program**. Both were
measured against the same tree, best of five.

Making it free needs the answer to travel with the literal, decided at PARSE
time. The parser already does that for a non-UTF-8 magic comment (the
`__lit_enc~` marker), but that marker is one wrapper node per literal, which
is affordable for the handful of literals in a file with a coding comment and
not for every literal in a file with this one.

Cost of leaving it: **one spec row** (core/proc/call). The command-line forms,
`--enable-frozen-string-literal` and a file whose own top level runs under its
own comment, are both correct.

## `obj.extend Enumerable` gives the object nothing when `each` is a singleton method

```ruby
o = Object.new
def o.each; yield 1; yield 2; end
o.extend Enumerable
o.to_a               # ruby: [1, 2]   here: NoMethodError
o.respond_to?(:to_a) # ruby: true     here: false
```

⚠ **The class-defined case works**, which is why this went unnoticed:

```ruby
c = Class.new { def each; yield 1; end }
i = c.new; i.extend Enumerable
i.to_a               # [1] on both sides
```

Enumerable's methods are not table entries here -- they are synthesised from
the receiver's `each` by the dispatcher, guarded by `has_meth world cls "each"`
where `cls` is `dispatch_cls_of`. That function DELIBERATELY looks past a
hanging singleton class (it answers the class a `super` should resume above),
so an `each` defined with `def o.each` is invisible to the guard.

**Attempted, measured, and taken out again.** Teaching the guard about the
singleton is two lines, and it makes `to_a`, `map`, `sort` and the rest work --
but three more answers then disagree with ruby and with each other:

- `respond_to?` still says false (a different predicate, `responds_x`, asks the
  same question its own way)
- `to_h(:a, 1)` forwards the arguments to `each`, and the arity check refuses
- `to_h` over elements that are not pairs answers `{}` where ruby raises
  TypeError

A guard that admits a receiver three other answers still refuse is the shape of
bug this interpreter keeps finding, so the two lines are not in the tree. The
fix is one arc: every place that asks "does this receiver have an each" has to
ask it the same way.

Cost of leaving it: **one spec row** (core/enumerable/to_h).

## A block's repeated `_` parameters share one default, and #parameters cannot tell them apart

```ruby
proc { |_:, _: 2| }.parameters
#   ruby: [[:keyreq, :_], [:key, :_]]
#   here: [[:key,    :_], [:key, :_]]
```

Ruby lets the ignore-name `_` repeat in one parameter list. The `def` parser
gives each repeat a unique internal storage key (`_~1`, `_~2`, ...) so they bind
to distinct slots -- `uniq_param` -- and #parameters strips that key back off
before reporting (see `param_report_name`). ⚠ **The BLOCK parser does not
uniquify**, so both `_:` parameters are stored under the same name, the single
default recorded for the second one answers `bm_has_default` for both, and the
required one is reported as optional.

The method form is right:

```ruby
def m(_, _, _=1, *_, _:, _: 2, **_, &_); end
method(:m).parameters   # identical to ruby
```

Fixing the block form means uniquifying there too, which changes what every
block parameter is stored under -- binding, `super`, the defaults prologue and
the destructuring path all read those names. Cost of leaving it: **part of one
spec row** (core/proc/parameters; its other half, the method form, is fixed).

## FileTest answers the predicates it can — and the eleven that needed stat(2) now answer too

`FileTest` is the same set of predicates ruby's `File` gets by including it, and
it had no door at all here: the constant was undefined, so all 25
core/filetest spec files died on their first line. It answers now, through the
File class methods that already existed.

⚠ **This entry used to end "closing the rest means a stat syscall the
interpreter does not have a door for", and listed eleven absent predicates.**
They are answered as of the `File::Stat` work below: the type bits
(`pipe?` `socket?` `blockdev?` `chardev?`), the special mode bits
(`setgid?` `setuid?` `sticky?`), the ownership pair (`owned?` `grpowned?`)
and the two that report the mode as an Integer (`world_readable?`
`world_writable?`). The door is `stat(1)`, not `stat(2)`, and what that costs
is the entry that follows.

## Only part of a library, on purpose

Some libraries are shipped as the half of themselves that can be answered
exactly, because the other half would have to invent something:

| shipped | absent, and why |
|---|---|
| `cgi` — escapeHTML, unescapeHTML, the URI encoders, escapeElement | the request-shaped instance methods `#params`, `#header`, `#out`, `#[]`: they need a request environment, and this process is not a CGI script. ⚠ `CGI.new` itself SUCCEEDS and hands back an object none of them answer for -- the one row here that fails somewhere other than the name you asked for |
| `io/console` — `StringIO#getch` | `#getpass`: ruby consumes one character more than "a line without the newline", and a method that is close but not the same is a wrong answer where a missing one is an honest refusal |
| `openssl` — native OpenSSL 3 keys, X509, TLS, primitives and container formats; portable ASN.1 | Native provider operations unavailable in Wasm; algorithms depend on linked OpenSSL/providers; Engine has zero reference tests |
| `socket` — Addrinfo, Option, AncillaryData, constants; TCP in both families, addressed UDP | `UDPSocket` supports addressed send/receive; generic socket datagram paths and binding preservation across UDP connect remain limited (see the `socket` entry) |

⚠ Each of these was added because something failed by NAME rather than by
behaviour: `require "fcntl"` on line four of core/io/reopen_spec took that
whole file down, and the record called it a CRASH because the process dies
before it can report. A missing library is not a small gap when a file
requires it at the top.

## `send` reaches most of Kernel's private methods, not all

`obj.__send__(:rand)` works now: `send` bypasses privacy, so Kernel's private
instance methods have to be reachable that way. Seven that were not are:
`rand`, `caller`, `caller_locations`, `iterator?`, `set_trace_func`,
`trace_var`, `untrace_var`.

⚠ Twenty-four of Kernel's thirty-one names are still counted ABSENT by
[`MISSING_NAMES.md`](MISSING_NAMES.md), and they are not one gap but FOUR --
which is the reason to probe both spellings instead of reporting a number:

| how many | what it is | which names |
|---|---|---|
| 12 | not implemented, in either spelling | `autoload` `autoload?` `define_singleton_method` `format` `gem` `gem_original_require` `load` `open` `printf` `singleton_method` `sprintf` `test` |
| 8 | a DISPATCHER gap: written bare it works, sent it does not | `__callee__` `__dir__` `__method__` `block_given?` `global_variables` `local_variables` `lambda` `proc` |
| 2 | syntax rather than a method: `1 !~ 2` parses and runs, `o.!~(1)` and `o.===(1)` raise NoMethodError | `!~` `===` |
| 2 | present with a block (`1.then { }`, `o.__send__(:yield_self) { }`), absent without one -- ruby returns an Enumerator there | `then` `yield_self` |

Only the eight in the second row are the door: they are implemented in the
EXPRESSION arm (eval_e's `ECall`), which `send` does not go through. Closing
that means moving them into a function both doors can call -- the same shape
as the Math and namespace arms, one rule that lived in two places.

⚠ And the arm that routes them tests the receiver's ancestors for `Kernel`,
which is not decoration: `BasicObject` does not include it, and
`[1,2].sample(random: BasicObject.new)` must raise NoMethodError for `#rand`.
Without that test the route answered for every receiver and took two recorded
rows with it.

## The ten CRASH rows are closed, and what each one really was

Measuring `core` and `language` in full put ten aborts in the record. All ten
are gone. Each was one of two shapes: a CYCLE nobody had guarded, or a REFUSAL
that killed the process where ruby raises.

### `Enumerator::Lazy` materialised its source (was 4 CRASH, 8 SLOW)

The pipeline keeps a list of ops and pushes ONE element through at a time.
Every operator missing from that list fell through to `lz_run ... (-1)`, which
runs the source to the end FIRST -- against `(1..Float::INFINITY).lazy` an
allocation loop that reached 6-17 GB before `mspec/rss_guard.sh` killed it.

Lazy now: `grep`, `grep_v`, `uniq`, `compact`, `flat_map`/`collect_concat`,
`with_index`, `each_with_index`, `zip` over Arrays, the no-argument `to_enum`,
and the BUFFERING five -- `chunk`, `chunk_while`, `slice_before`,
`slice_after`, `slice_when` -- which emit a group at a boundary and so need a
flush when the source ends (`lz_flush`), or the last group is simply lost.

⚠ Three of those read backwards from the name, and all three were measured:
`uniq { blk }` dedupes by the BLOCK's value and emits the ORIGINAL;
`with_index { blk }` runs the block and emits the ORIGINAL, so
`inf.with_index { 99 }.first(3)` is `[1, 2, 3]`; and `#size` is preserved by
map/with_index/zip, arithmetic for take/drop, and nil for everything that can
drop or multiply elements, because none of those can say how many survive
without running the source.

Still materialising, on purpose: `to_enum(:m, ...)` by method name (it needs a
lazy version of whatever `m` is), and `zip` over a non-Array (ruby pulls from
any enumerable and the ORDER it pulls in is observable, so claiming only the
Array case is a refusal that names what it refused).

### A cycle is a third container kind, and only two were guarded (was 3 CRASH)

Arrays and hashes printed `[...]` and `{...}`; everything else walked forever.

| what | was |
|---|---|
| `#inspect` of an object holding itself | SIGSEGV. It shows the address again and then `...`, as ruby does |
| `Marshal.dump` of a cycle | SIGSEGV. It writes ruby's OBJECT TABLE now: every non-immediate, non-Symbol value gets an index the first time it is written and a later mention is `@<index>`. Symbols have their own table and do not consume one; Floats do. That is also why `[s, s]` writes the string once, and the READ side registers containers BEFORE their contents so a cycle can resolve |
| `==` and `eql?` between two cycles | SIGSEGV. A pair already on the comparison stack is taken as equal, which terminates the walk -- and `[1,[...]] == [2,[...]]` is still false, because the 1 and the 2 differ before the cycle closes |
| `Thread.new { Thread.current.exit }.value` | SIGSEGV, and a good illustration: this model runs the body to completion, so the block returned the THREAD and the thread ended up holding itself. A killed thread's value is nil now |

### A regexp literal this engine cannot compile (was 2 CRASH)

`\g<1>` (subexpression call by NUMBER), `\k<-1>` (relative) and `\k<01>`
(zero-padded) are implemented -- ruby refuses all three once the pattern has a
NAMED group, and refuses group 0 always, and so does this.

⚠ The deeper defect was the REFUSAL. The load-time check validates every
literal with `rx_lenient` set, under which an unsupported construct parses as
empty instead of failing -- so the literal passed the check and then died in
the REAL parse, at MATCH time, inside `rxc_get`. Two things changed: the check
now tells "malformed" (still a SyntaxError, as in ruby) from "unsupported"
(left alone), and `rxc_get` raises RegexpError instead of `fail`ing. A literal
using a construct this engine lacks now costs its own example, not the file.
`Regexp.new` had always answered RegexpError for exactly these patterns.

### `Enumerator::Product` did not exist (was 1 CRASH)

It is ordinary ruby -- a depth-first walk and a product of sizes -- so it is
ruby source behind an autoload on the constant, like `Data`.

## StringIO answers the IO surface now, with one gap left on purpose

Twenty-five names were missing (`binmode`, `close_read`, `close_write`,
`closed_read?`, `closed_write?`, `each_byte`, `each_char`, `each_codepoint`,
`fcntl`, `fsync`, `getbyte`, `lineno`, `lineno=`, `pid`, `putc`,
`read_nonblock`, `readbyte`, `readchar`, `readline`, `reopen`,
`set_encoding_by_bom`, `sysread`, `ungetbyte`, `write_nonblock`), and the group
went from 11 of 64 to 29. Three behaviours were measured rather than guessed
and all three read backwards from the name: `#putc` returns its ARGUMENT,
`#lineno` counts calls to `#gets` (so `readline` advances it and `getc` does
not), and `#ungetbyte` PREPENDS at position 0 while overwriting anywhere else.

⚠ Three bugs in what was already there came out with them:

  - `#write` APPENDED. ruby writes AT the position, so
    `StringIO.new("ab").write("q")` is "qb"; it was "abq". A gap past the end
    is NUL-padded.
  - `#string` handed back a NEW string on every write, so a reference taken
    earlier never saw later writes. ruby returns the live buffer, and #write,
    #ungetbyte and #truncate now mutate it in place.
  - the mode was not enforced at all. `StringIO.new("ab", "r").write("q")`
    succeeded; it raises IOError now, which is also what makes `close_read`
    and `close_write` mean anything.

What is left, all of it PRE-EXISTING and none of it introduced here:

| gap | why |
|---|---|
| `@pos` counts CHARACTERS, ruby counts BYTES | the whole class is written that way -- `read(len)`, `seek` and now `getbyte` all agree with ruby for ASCII and disagree for multibyte. `set_encoding_by_bom` leaves pos at 1 where ruby says 3, and that is the same one gap |
| `StringIO.new(frozen_string).string.frozen?` is false | it dups its argument; ruby keeps the object (and refuses writes to it) |
| `StringIO.new(nil).string` is `""` | ruby keeps the nil |


## Time keeps its subsecond now, and what it still cannot know

A Time was epoch SECONDS and nothing else. `#usec` answered a hard-coded 0,
`#nsec`, `#subsec`, `#to_r`, `#ceil` and `#floor` did not exist, `Time.at(x.5)`
dropped the half, and two Times 300 ms apart subtracted to 0. The nanosecond
rides beside the second now: `make_time_at_ns` is the one door that builds a
Time and `time_nsec_of` the one that reads the fraction (0 for a Time built
before any of this). Comparison, `+`/`-`, `#to_f` and `#inspect` all carry it.

`#to_s` and `#inspect` did not exist either -- a Time printed as
`#<Time:0x.. @__t=1577934245, @__utc=true>`, publishing the ivars this
implementation happens to store. Added with `#asctime`/`#ctime`, `#zone`,
`#to_a`, `#tv_sec`/`#tv_usec`/`#tv_nsec` and `#iso8601`/`#xmlschema`, so every
Time instance method ruby has is now answered.

⚠ Two of the values read backwards from the name and both were measured:
`#subsec` is an Integer `0` when there is no fraction (not `(0/1)`), and
`#iso8601(n)` ZERO PADS to n digits, so half a second at 3 places is `.500`.

⚠ And the LIST that lets a name in is a third thing. respond_to? (and through
it reflection) has to ask under the CANONICAL name: Time carries a dozen
aliases inherited from C's struct tm -- `gmtime`, `gmt?`, `getgm`,
`gmt_offset`, `gmtoff`, `isdst` -- every one of which DISPATCHES, while the
list held only the canonical spellings. `Time.instance_method(:ctime)` was a
NameError and eight of core/time's files open by comparing two of these as
UnboundMethods.

| still missing | why |
|---|---|
| the local time zone | there is no zone database here. `#utc_offset` is 0, `#zone` is "UTC" or nil, and a Time that is not marked UTC prints `+0000`. `Time.now.iso8601` is therefore Z-relative where ruby shows the machine's offset |
| `Time.respond_to?(:utc)` and the other CLASS methods | there is no table for class-level respond_to? at all -- not for Time and not for any other dispatcher class -- so `Time.method(:gm) == Time.method(:utc)` is still a NameError. That is one table, and it would answer for every class at once |


## "X is an alias of Y" is one question asked of four tables

Forty-four of the record's files open by comparing two names as one Method --
`Time.instance_method(:tv_nsec) == Time.instance_method(:nsec)`. A name that
DISPATCHES is not enough. Four things have to agree, and each was missing
somewhere:

| table | what it decides | symptom when missing |
|---|---|---|
| the arm's ENTRY guard | whether the implementation is reached at all | the method answers "undefined" however well it is written |
| `builtin_obj_has` | `respond_to?` | callable, but respond_to? says false |
| `builtin_owns_here` | `instance_method` | `X.instance_method(:m)` is a NameError |
| `canon_alias` | which of two names is the definition | both exist, and the two Methods compare unequal |

⚠ And `builtin_cls_has` is a FIFTH, for class methods: it did not exist at all,
so `Time.respond_to?(:utc)` was false and `Time.method(:gm)` a NameError -- for
every class in the dispatcher, not just Time.

⚠ The direction is per class and cannot be guessed by symmetry: `File#path` is
the ALIAS and `to_path` the canonical, while for `IO` it is the other way
round. Every pair here was read out of the ruby/spec file that asserts it.

⚠ For a class written in RUBY (StringIO, Pathname), the fix is `alias`, not a
table row: two `def`s that behave the same are two methods, and reflection is
right to say so. Four StringIO files were exactly that.

What is left of the 44:

| left | why |
|---|---|
| ARGF's six (`each`, `eof`, `path`, `tell`, `to_a`, `to_i`) | the methods do not exist. ARGF here is "the whole input as one string" while ruby's walks a FILE LIST, so `filename`, `argv`, `pos` and `fileno` are all relative to the current file. Backing it with a StringIO (the way ENV delegates to a Hash) is the shape, but it needs the per-file state first. These six are all that is left of the 44 |


### ...and the three shapes the last of them turned out to be

`Dir#tell` / `IO#tell` / `IO#to_i` were a POSITION the arm already kept and
never exposed (`@pos`, `@__f_pos` -- `#rewind` and `#eof?` both used it) and a
second name for `fileno`, which refuses here because a File has no descriptor;
`to_i` gets the same refusal rather than a NoMethodError, which is also what
makes the two one method.

`Marshal.restore` and `Thread.fork` resolved to `Kernel#load` and `Kernel#fork`
-- the class's OWN class method has to shadow Kernel's, and `bm_owner_of` fell
through to the Kernel arm. Calling them always worked; only reflection reported
the wrong definition.

⚠ And `Dir#to_path` is the DEFINITION with `path` as its alias, which is the
opposite of what writing it the other way round suggests. One method either
way -- but `#original_name` then disagrees, and that is what the spec reads.

## `File::Stat` reads through `stat(1)`, one subprocess per snapshot

```ruby
File.stat("x").mtime     # correct value, one `stat` process
File.mtime("x")          # the same, and the same process count
```

Every field CRuby reads from `stat(2)` is read here by running `stat(1)` once
and parsing its output. The values are the operating system's own, so they
match the reference; what diverges is the cost and the dependency.

**Why it is still here.** The host language's FFI carries ints, floats and
strings, and `stat(2)` fills a `struct stat`. The two ways to bridge that from
this repository are a hardcoded offset table -- an ABI claim nothing here can
check, and a different one on the macOS this is developed on and the Linux CI
runs -- or a subprocess. The subprocess is the one whose wrongness would be
LOUD: `File::Stat.__raw` requires the exact field count and rejects a token
that is not a number, so a wrong dialect raises instead of reporting zeros.
The unit is the snapshot, not the field, which is what CRuby's `File::Stat`
is too, so `st.uid` and `st.mtime` on one object cost one process between them.

**What fixing it would take.** A `file_stat` host builtin in the Mere compiler,
of the shape `file_pread` and the socket family already have: the C side does
the `stat(2)` with the real headers and hands back fields in a layout Mere
defines, so no offset is ever guessed. That is a change in merelang/mere across
its backends, not a change here.

## `Date` is proleptic Gregorian: the 1582 reform window is missing

```ruby
Date.civil(1583, 10, 14).prev_year   # mere-ruby: 1582-10-14
                                     # ruby:      1582-10-04
Date.civil(1581, 1, 1).jd            # mere-ruby: 2298509
                                     # ruby:      2298519   -- ten days
```

`Date.civil(y, m, d)` here converts through a Julian day number with one
formula for all of history. CRuby's `Date` takes a `start` argument naming the
day the Gregorian calendar took effect (`Date::ITALY`, 2299161, by default) and
uses the Julian calendar before it, so the ten days 1582-10-05..14 do not
exist and dates before the reform differ by up to ten days.

`#start` answers `2299161.0` because that is what the reference answers and
because every date outside the window agrees with it; `#julian?` is therefore
`false` everywhere, which is the visible edge of the same gap.

**What fixing it would take.** Carrying `start` on each Date and branching both
conversions on it -- which is the real feature, not a patch. Two spec files
(`library/date/next_year_spec.rb`, `library/date/prev_year_spec.rb`) fail on
exactly this and name the date 1582-10-09 when they do.

## A 64-bit mask is a bignum, and a loop of them is 9.5 GB

```ruby
M32 = 0xffffffff
x = 0x12345678
i = 0; while i < 200_000; x = (x * 3 + 1) & M32; i += 1; end   # 0.39s,  28 MB

M64 = 0xffffffffffffffff
x = 0x123456789abcdef
i = 0; while i < 200_000; x = (x * 3 + 1) & M64; i += 1; end   # does not
                                                               # finish in 2 min
```

Values past the native integer become the bignum representation, every
operation on one allocates, and a method call does not give its memory back
(see *A method call costs ~9 KB that is never given back*). The two costs
multiply inside a loop.

**Where it was measured.** `Digest::SHA512` was first written the way the
algorithm is specified -- one Integer per 64-bit word, masked with `M64`. It was
correct against the reference on every input tried, and hashing **1000 bytes
took 24 seconds and 9.5 GB of resident memory**, against 0.11s and 28 MB for
SHA-256 on the same input. Seven spec files apiece for SHA-512 and SHA-384 were
stopped by the sweep's memory cap and recorded SLOW.

Rewriting it on 32-bit halves -- hi and lo carried separately, exactly as a C
implementation on a 32-bit machine does, so no value ever reaches 2\*\*32 --
gives byte-identical digests at **0.65s and 34 MB**.

⚠ The lesson is not about SHA-512. It is that **the width a Ruby program picks
for its masks decides whether it runs here**, and nothing in the program says
so: the 64-bit version is the more natural transcription of the standard, it is
correct, and it is unusable. A dogfood that only checked answers would have
shipped it.

## Zlib streams and gzip IO are resumable (closed 2026-11-09)

The historical one-shot implementation buffered all input, ignored flush and
compression options, and could not set a compression dictionary. Both engines
now retain state between calls. The pure Mere implementation is
`m_zstream.mere`, using mgz's format tables and bit writer, with the Ruby API
in `lib/zlib_ext.rb`, `lib/zlib_stream.rb`, and `lib/zlib_gzip.rb` (embedded by
`tools/gen_zlib_lib.rb`). It adds no libz or native-extension dependency.

Deflate handles raw, zlib and gzip framing, compression levels and strategies,
preset dictionaries, partial/sync/full/final flushes, params, duplication,
reset and close. Blocks are bounded by 16,383 tokens; the input lookahead is
bounded, and the dictionary is at most 32 KiB. Inflate commits complete
symbols, keeps its bit reader and Huffman tables, and produces output before
the stream ends. Partial input is not replayed from the beginning. Raw, zlib,
gzip and automatic-header readers validate headers, checksums and trailers.
Dictionary negotiation, sync recovery, output buffers, block breaks and
post-stream passthrough are exercised against the reference.

GzipReader reads incrementally and retains bytes after its member for
`unused` and `zcat`; GzipWriter emits incremental compressed output. Header
metadata, finish without closing the underlying IO, rewind, encoding,
pushback and the distinct footer/CRC/length errors are covered. Checksums
accept IO input and support Adler-32/CRC-32 composition.

The old 30 KB/s figure predates the indexed mgz engine and is not a current
measurement. `unittest/zlib_compression_check.py` measures large streams in
both directions against an independent native decoder.
`unittest/zlib_stream_check.py` compares protocols, one-byte input, malformed
streams and repeated lifecycles with Ruby 4.0.9. Scratch vectors have explicit
region owners: the former per-call default-arena growth is a regression gate.
On macOS the reference's 96 Zlib tests produce 95 MATCH and one shared skip.
Linux discovers one additional native-extension memory test. Its `LOADED_ZLIB`
lookup requires a loaded `zlib.so`; this implementation loads `zlib.rb`, so the
helper constructs a bare `-r` and fails before exercising gunzip. The unchanged
Linux run records 95 MATCH, one RED and one shared skip. A direct supervised
1,000/10,000 gunzip repetition passes; family peak RSS is 68,500/90,652 KiB.
The independent 50/500 stream-lifetime allocation gate also passes on Linux. The
compressor is an independent implementation: compression choices can differ
from libz for arbitrary inputs even when both streams represent identical
bytes; the checked ruby/spec compression fixtures agree byte for byte.

## Two small refusals that are representation, not effort

* **`Range#dup` / `#clone` answer an object `equal?` to the original.** A
  range here is a VALUE (`VRange (lo, hi, excl)`), not an object with an
  identity, so there is nothing a copy could be distinct FROM.
  `core/range/dup_spec`'s "duplicates the range" asks `should_not
  equal?`, and that one assertion cannot be satisfied without giving ranges
  an identity -- which would be a change to every range operation.
* **`StringScanner#fixed_anchor?` answers false whatever was asked for.**
  Fixed-anchor mode changes what `\A` and `^` mean (the start of the whole
  string rather than the scan pointer), and this scanner matches the rest of
  the string from the pointer. Answering true would claim a mode it does not
  run; two library/stringscanner rows read the flag and stay red.

## `Module#dup` answers the RECEIVER, and a real copy needs something first

`M.dup` and `M.clone` hand back the module itself. That is wrong in two ways a
program can see: writing to the copy writes to the original
(`M.dup.send(:remove_class_variable, :@@v)` takes the variable off M), and
`M.dup.name` is `"M"` where ruby answers nil.

⚠ **A REAL COPY WAS WRITTEN AND MEASURED, AND IT LOST MORE THAN IT WON.** A
fresh anonymous name carrying copies of the methods, singleton methods,
constants, class variables, visibility marks, superclass and mixins is about
forty lines, and it works for a class or module the program itself defined:
`core/module/remove_class_variable` went green. It BREAKS every builtin-backed
class and module, because a builtin surface here is reached BY CLASS NAME --
`Time.dup.now`, `Struct.new(:a).dup.new(1)`, `Math.dup.sqrt(4)`,
`Comparable.dup` used as a mixin and `Kernel.dup.format` all become
NoMethodError the moment the copy has a different name. Measured on the full
sweep: core/module +1, core/exception -1, core/struct -1, core/time -1.

So the copy is not the missing piece; a **builtin identity separate from the
class name** is. The same mechanism would answer the other half of this:
`SubModule.new` where `SubModule < Module` is an ordinary object here, so
`core/module/initialize_spec` and `module_exec_spec` cannot pass either -- a
module object that is an INSTANCE of something is not a shape this
interpreter has.

## Which libc functions an `extern` can reach, measured

`mere-ruby` calls a few libc functions directly (`chdir`, `symlink`, and now
`rename` and `link`). Which ones are POSSIBLE is not a matter of taste, and
this is the measurement, taken 2026-09-23 with the build's own clang. Three
walls, in the order a new extern hits them:

| wall | what it refuses | examples |
|---|---|---|
| **header** | Mere emits `<stdio.h>` and `<unistd.h>` and no more, so anything declared elsewhere is "call to undeclared function" -- an ERROR since C99, which `-w` does not silence | `chmod`, `umask`, `mkfifo` (`<sys/stat.h>`) |
| **types** | Mere emits `extern int f(const char*, int)` for `str -> int -> int`, so a parameter that is a TYPEDEF rather than a plain int is a conflicting declaration | `chown` (uid_t, gid_t), `truncate` (off_t), and `chmod` / `umask` / `mkfifo` AGAIN (mode_t) |
| **shape** | a parameter that is a pointer OUT of the function cannot be an arena offset: clang refuses `long long` where `char *` is wanted | `readlink`, and `stat(2)` for the same reason |

What survives all three is a function whose parameters are `const char*` and
plain `int` and whose result is a plain int. That is why `File.rename` and
`File.link` are here and `File.chown`, `File.readlink`, `File.umask` and
`File.mkfifo` are not.

⚠ **TWO OF THAT LIST ARE NOW IMPLEMENTED WITHOUT THE SYSCALL, and what they
cost is worth naming.** The table says which *externs* are possible, not which
*methods* are -- a distinction the earlier version of this list blurred by
putting method names in it.

* `File.chmod` / `File#chmod` shell out (`run "chmod 0644 <path>"`). One
  subprocess per path, and `run` is a constant 127 in the Wasm build, so
  neither works there.
* `File.truncate` / `File#truncate` read the file and write it back at the
  new length, NUL-padding when the length is larger. It is not atomic, it
  needs the whole file in memory, and it only means anything for a regular
  file -- `ftruncate` on a device or a pipe is a different operation. For the
  files a Ruby program truncates it is the same answer.

Neither is a reason not to build the `file_stat`-shaped host builtin below;
both are reasons the builtin is worth less than the table alone suggests.

⚠ **The walls are not alternatives, and the first reading of this table got that
wrong.** "chmod is only behind the header" suggested a one-line fix -- emit
`<sys/stat.h>` unconditionally -- and that was tried: the Mere compiler builds,
its 2817 tests pass, and `chmod` goes from "call to undeclared function"
straight to "conflicting types for 'chmod'", because mode_t is a typedef too.
The header buys nothing on its own. Every function in `<sys/stat.h>` that this
would want takes a mode_t, so wall 1 never stands alone in practice, and the
change was reverted rather than pushed.

**What would close all three at once** is the `file_stat`-shaped host builtin
noted under *`File::Stat` reads through `stat(1)`*: the C side is written with
the real headers, so it sees `<sys/stat.h>`, it converts the typedefs itself,
and it can hand bytes back through the arena it already owns. The point of
writing the three walls down is that they say exactly what that builtin buys,
and it is more than one method.

⚠ `File#flock` was written here as behind a FOURTH wall -- it takes a file
descriptor, and a File was a path, a mode and a buffer. That wall went when a
File began opening its descriptor alongside (`fd_open`, compiler v0.1.522), and
flock(2) itself then turned out to need no builtin: <sys/file.h> is not
included, so a plain extern had nothing to conflict with. It goes through the
compiler's `file_flock` now (v0.1.550) for a different reason -- the extern
answered 0 or -1, so a lock held elsewhere and a bad descriptor were one
number and the prelude raised EBADF for both; `file_flock` answers 1 for the
first.

### `Process.getrlimit` / `setrlimit` / `getpriority` / `setpriority`: walls 2 and 3, and what closed them

Measured 2026-09-30 with the build's own clang (macOS SDK), one extern each in
a four-line Mere program:

```
extern fn getpriority: int -> int -> int;   error: conflicting types for 'getpriority'
extern fn getrlimit:   int -> int -> int;   error: conflicting types for 'getrlimit'
```

⚠ **The header is NOT the wall here**, which an earlier note in m_state.mere
said it was. `<sys/resource.h>` is in every emitted program already --
`<stdlib.h>` includes `<sys/wait.h>`, which includes it -- so the prototype
Mere writes meets the real one and loses: `getpriority(int, id_t)` is wall 2
(`id_t` is an unsigned typedef) and `getrlimit(int, struct rlimit *)` is wall 3
(the limits come back through a struct pointer).

**Closed by the compiler's `proc_*` runtime (v0.1.550)**, the shape this entry
asked for, with one change: the resource crosses **by name** rather than by
number, so RLIMIT_NOFILE being 8 on macOS and 7 on Linux stays in C, and the
Process::RLIMIT_* constants are made at startup from what the runtime says this
platform has (`proc_rlimit_names` / `proc_rlimit_resource`) instead of being
darwin's numbers written in the prelude. A limit of -1 is RLIM_INFINITY both
ways, RLIM_INFINITY itself comes back in decimal (2^64-1 on Linux is a Bignum),
and the errno of the last call is kept beside the answer because -1 is a
legitimate priority. The coercion the specs spend most of their examples on is
ordinary Ruby in the prelude on top of the calls. getrlimit_spec 0/9 err ->
29/29, setrlimit_spec 0/30 err -> 28/30, getpriority_spec 0/4 err -> 4/4,
setpriority_spec 0/1 err -> 2/2.

**What is left: the two `:STACK` examples of setrlimit_spec, and they are this
binary's link line rather than the method.** `Process.setrlimit(:STACK,
*Process.getrlimit(:STACK))` -- setting the limits to exactly what they are --
is Errno::EINVAL here and nil under ruby. A six-line C program reproduces it
with no Mere in it: macOS refuses a stack soft limit below the stack the main
thread really has, and `tools/build.sh` links with `-stack_size 0x20000000`
(512 MB, the evaluator's recursion; see mere.toml), while getrlimit still
reports the 8 MB the process inherited. Built without that flag the same call
succeeds. It goes when the evaluator stops needing the big main stack, not
before.

Two differences that no spec reads, both from the runtime's contract refusing
before the kernel is asked: a negative limit other than RLIM_INFINITY's is
EINVAL here (ruby wraps it to a huge unsigned value and darwin says EPERM), and
a priority selector that is not 0 / 1 / 2 is EINVAL here (darwin says EPERM).

### `Process.daemon` is NoMethodError, like `Process.fork`

`core/process/daemon_spec` runs its 24 real examples only where
`Process.respond_to?(:fork)`, and this interpreter has no fork (Kernel#fork is
NotImplementedError). Daemonizing IS fork -- the parent exits and the child
carries on -- so there is nothing to build until fork exists.

## `File.delete` removed one file however many it was given

```ruby
File.delete(a, b)   # removed a, left b, and answered 2
```

It matched `Cons (VStr ph, _)` -- the first path -- ran `rm -f` on it and
returned the literal `1`, while `core/file/delete_spec.rb` reads the count. The
count and the work had to be the same walk, so both now come from one.

⚠ And `rm -f` is the wrong verb: ruby raises `Errno::ENOENT` for a path that is
not there, and `-f` is precisely the flag that does not. The walk asks first.

## `ensure` does not replace the exception in flight

Measured 2026-09-23. An exception raised INSIDE an `ensure` block should
replace the one that was propagating; mere-ruby keeps the original.

```ruby
def f
  raise ArgumentError, "inner"
ensure
  nil.close
end
f  # ruby: NoMethodError (undefined method 'close' for nil)
   # mere-ruby: ArgumentError (inner)
```

Found from core/dir/chdir_spec, where ruby/spec writes `it ... ensure dir.close
end`: when the fixture is missing, `Dir.new` raises, `dir` is nil, and the
reference reports the ensure's NoMethodError while mere-ruby reports the
original Errno::ENOENT. Both sides are failing the example for the same
reason; only the name of the failure differs. It is not specific to Dir --
this is `ensure` everywhere.

## `break <value>` through a yielding method can lose the value

Measured 2026-09-23.

```ruby
Dir.foreach(".", encoding: "ISO-8859-1") { |x| break x.encoding }
# ruby: #<Encoding:ISO-8859-1>   mere-ruby: nil
```

The block breaks out of `names.each(&block)` inside `Dir.foreach`; the value
does not come back out of the enclosing method.

## `Dir.glob` and `**` with `File::FNM_DOTMATCH`

core/dir/glob_spec is the one file left DIFF in core/dir after the 2026-09-23
work (17 rows -> 2). `**` on its own matches the whole tree here where ruby
matches one level, and `**/` with FNM_DOTMATCH answers nothing. This is the
glob engine's recursion, not the Dir surface.

## `Dir.pwd` does not resolve symlinks

`Dir.chdir("/tmp"); Dir.pwd` is `/tmp` here and `/private/tmp` under the
reference on macOS. mere-ruby tracks the cwd as the string it was given;
ruby answers getcwd(3), which has resolved every symlink on the way.

## `Dir.mkdir`'s permission argument is not reduced by the umask

`mkdir -m` sets the mode directly. ruby's `mkdir(2)` subtracts the process
umask from the mode it is given, so `Dir.mkdir(path, 0777)` is 0755 under a
umask of 022 there and 0777 here. There is no chmod primitive to do it the
other way round.

## `Dir#fileno` raises NotImplementedError

A Dir here is a path and a position; there is no `opendir(3)` behind it and so
no descriptor. NotImplementedError is what ruby raises on a platform without
`dirfd`, and it is the honest answer -- a made-up number would be accepted by
every caller and wrong for all of them.

## A descriptor IO reads and writes through its descriptor; a File still does not

Updated 2026-09-29. There are two kinds of stream here, and they are no longer
the same model with a descriptor bolted on:

  - A DESCRIPTOR STREAM -- what IO.new / IO.for_fd / IO.open / IO.sysopen /
    IO.pipe / IO.popen make, and STDOUT.dup -- is ruby, in the prelude's IO
    layer (m_driver's core_prelude_k), over one-system-call primitives
    (io_fd_prim: open, read, write, lseek, close, dup, dup2, pipe, fsync). It
    has a read buffer and a write buffer the way ruby's rb_io_t does, and every
    stream method answers from the descriptor. The dispatcher sends such an
    object's `x` to the layer's `__fd_x` (fdio_route), so none of it shadows
    the File model.
  - A FILE is still a path, a mode, a position and a write buffer over the
    whole-file externs. Its READERS AND WRITERS are ruby now (read, write,
    print, puts, gets, each_line, readlines, getc, ungetc ...) over two
    builtin byte primitives (`__f_read`, `__f_write`), which is what gives it
    the separators, limits, paragraph mode, #lineno, pushback, BOMs, keyword
    options and the encodings -- none of which the builtin arm could see.

What the kernel cannot be asked, and how each is answered instead:

  - fcntl(2) is variadic and no extern can declare it. The process keeps its
    own table of what it opened (fd_acc / fd_nb / fd_keep in m_state): the
    access mode (IO.new refuses a mode the descriptor was not opened with --
    EINVAL, as F_GETFL tells ruby), O_NONBLOCK, and close-on-exec. `#fcntl`
    answers F_GETFD / F_SETFD / F_GETFL / F_SETFL from it and refuses the rest.
  - CLOSE-ON-EXEC is honoured where this interpreter starts a child: the shell
    Process.spawn and IO.popen start closes every descriptor the process holds
    except those the program cleared the flag on (and the ones a redirect
    hands down). `system` and backticks go through the runtime's own spawn and
    still inherit them.
  - `nonblock = false` cannot clear O_NONBLOCK (fcntl again). It is recorded
    on the stream and #nonblock? reports it; reads on it wait for data as a
    blocking one would, which the layer does on a would-block anyway.
  - A pipe's ends are non-blocking, as ruby 3's are, and a read that would
    block WAITS in IO.select's readiness loop -- letting other threads run,
    and naming a pipe nothing in this process can ever write to as the
    deadlock it is. SIGPIPE is ignored from the first IO.pipe on, so a write
    nobody reads is Errno::EPIPE (sigignore(2)); not at startup, because the
    builtin output path does not look at a write's result.
  - IO.popen runs its child through Process.spawn, so the child is a
    grandchild (see the next section): #pid is its real pid and #close sets
    $?, but a child killed by a signal reports an exit status, and `popen("-")`
    (fork) is NotImplementedError.
  - A File opens no descriptor until one is asked for, so opening a device
    that cannot be opened (/dev/tty with no controlling terminal: ENXIO) is not
    refused at the open. A read of a file whose whole-file read is empty is
    asked of its descriptor, which is what makes /dev/zero read as zeros.
  - A File cannot be #reopen'ed onto a descriptor stream (it has no path);
    onto another File it takes that File's path, mode and position.
  - Standard input is read as it arrives (stdin_more), one read(2) at a time,
    into the buffer Kernel#gets and STDIN share.

## The old note on the descriptor, kept for what it measured

Updated 2026-09-23. A File carries a real descriptor: `#fileno` answers the
kernel's number, `IO.new(fd, path:)` and `IO.for_fd(fd)` attach to one, and
`#path` answers the name the caller gave it. The descriptor is opened LAZILY,
on the first call that needs one -- opening it eagerly costs one per File and
nothing here closes a File the program forgot about (measured: six hundred
opens with no close reached fd 602). ruby survives that because its GC
finalizes them and this interpreter has no finalizer to hang a close on.

What has NOT moved is the I/O itself. A File is still a path, a mode and a
buffer, and its reads and writes go through the whole-file `read_file` /
`write_file` externs. The descriptor is a second handle on the same file, and
the two would desync the moment a program wrote through one and read through
the other. So:

  - `IO.pipe` works, and its two IOs do move bytes -- but both ends are opened
    NON-BLOCKING and a read that finds nothing raises instead of waiting. That
    is not a performance choice. A thread body here runs to completion at
    Thread.new, so when a read would block there is no other thread left to
    write to it and the wait can never end: ruby/spec's core/io/copy_stream is
    that exact shape and it cost a 600-SECOND WALL BOUND on every sweep before
    the non-blocking ends went in. The consequences, both divergences:
      * `io.read` with no length on a pipe answers what is THERE rather than
        blocking until end of file, because nothing could arrive later.
      * a read with nothing at all raises IOError naming the deadlock, where
        ruby would block until another thread wrote.
  - `IO#stat` and `IO#pid` are still missing on a descriptor-born IO.
  - `advise`, `fcntl`, `ioctl` and `sysseek` all need the descriptor to be
    the thing that moves bytes. (`read_nonblock`, `write_nonblock`,
    `IO.select` and `IO#wait` work on a pipe's IOs since 2026-09-28, over
    poll(2); a File is answered as always ready, which a regular file is.)
  - The offsets differ from ruby: `IO.new(f.fileno)` here opens its own
    descriptor rather than sharing the File's file description, so a seek
    through one is invisible to the other. ruby shares it.

## A spawned child is a grandchild, reported through two files

Added 2026-09-28. The runtime's one way to start a process waits for it
(posix_spawn of `sh -c`, then waitpid), so `Process.spawn` has that shell start
the child in the BACKGROUND and write two files: the child's pid as soon as it
starts, and its exit status from the shell that waits for it. The pid is the
child's real one (Process.kill reaches it; ESRCH once it is reaped), and
wait / wait2 / waitpid / waitall / detach answer only pids spawn handed out,
ECHILD otherwise -- but they POLL a file every 5ms rather than call wait(2),
because the process is not this one's child in the kernel's sense. Divergences:

  - a child killed by a signal reports 128+signal as an EXIT status
    (`$?.signaled?` is false), because that is all the waiting shell sees;
  - `pgroup:` is recorded (so `Process.wait(0)` skips such a child) but no
    group is made; `rlimit_*`, `close_others` and `new_pgroup` are accepted
    and ignored;
  - IO.popen is written over this (the pipes it hands the child are blocking
    ones), so a popen'd child that dies of a signal is an exit status too.

## The old note, kept for the shape of the problem

Measured 2026-09-23. A File in mere-ruby is a path, a mode and a buffer (see
`file_open_obj`); reads and writes go through the whole-file `read_file` /
`write_file` externs. There is no open(2)/read(2)/write(2)/close(2) behind it,
so there is no descriptor to hand out, and `IO.new(fd)` cannot attach to one.

That single absence is what the following core/io rows are blocked on, and no
amount of surface work reaches them:

  - `IO#fileno` on a File (NotImplementedError; STDIN/STDOUT/STDERR have fds
    and answer correctly)
  - `IO#path`, whose spec builds `IO.new(file.fileno, path: ...)`
  - `IO#pid` and `IO#stat`, whose fixtures construct an IO from a descriptor
  - `IO#inspect`'s "contains the file descriptor number" example
  - `autoclose?`, `close_on_exec?`, `fcntl`, `ioctl`, `sysseek`, `advise`,
    `read_nonblock`, `write_nonblock`, `IO.for_fd`, `IO.sysopen`, `IO.select`

Closing it means adding the four syscalls as Mere externs -- see the three
walls in m_state.mere -- and reworking the File model to carry a descriptor.
It is an arc, not a row.

What was reachable without it has been done: `File#inspect` and `IO#inspect`
print what ruby prints rather than the object's ivars, `IO#pid` answers nil,
and STDERR#sync is true.

## A wrong argument shape is reported as a missing method

Measured 2026-09-23. The dispatcher's arms are guarded on the SHAPE of their
arguments, and a call matching none of them falls out of the chain and is
reported as `NoMethodError: undefined method`. "There is no such method" and
"those are the wrong arguments" are different facts and a program rescues them
differently.

Fixed where measured: Module#include/#prepend/#class_eval/#module_eval/
#class_exec/#module_exec, Object#instance_eval/#instance_exec, Class.new with
a non-Class superclass.

Still open, and each is its own contract rather than one cause -- the record
has sixteen rows of `raised NoMethodError, expected X` and X is a different
class in almost every one (ArgumentError, TypeError, LocalJumpError,
FrozenError, ThreadError, Errno::ECHILD, Date::Error):

  - `Object#define_singleton_method` with a bad name, with one argument and no
    block, and the two-argument (Proc body) form for an OBJECT receiver -- the
    class receiver has it. Refusal arms placed at the bottom of the object
    chain never run: `is_kernel_builtin` claims the name several arms earlier
    and try_self_call_x reports it undefined from there. Fixing it means
    moving the check above that arm, not adding one below it.
  - `Class#initialize` on an already-initialized class (TypeError).
  - `ObjectSpace.define_finalizer` with no block (ArgumentError).
  - core/basicobject, core/data, core/conditionvariable, library/date and the
    rest of those sixteen rows.

⚠ `include?` must NOT get one of these arms. A class that extends Enumerable
answers Enumerable#include? -- membership, not ancestry -- and an arm for the
name hijacked it: corpus/56_gem_surface's `Registry.include?(2)` came back
"wrong number of arguments (given 1, expected 1)", a message absurd on its
face. One name, two meanings, and only the receiver tells them apart.

## core/thread/list_spec counts a number that is different on every run

The row is DIFF with nothing failing on either side: mere-ruby prints
`pass=911 fail=0 err=0`, ruby printed `pass=536017` on one sweep and
`pass=493473` on the next. The shim counts EXPECTATIONS, as mspec does, and
the file's last example asserts once per thread per lap of

```ruby
begin
  Thread.list.each { |th| th.should.is_a?(Thread) }
end while spawner.alive?
```

so the count is however many laps the loop managed while another thread was
starting a hundred threads -- a number set by the scheduler's timing, not by
anything either interpreter answers. mere-ruby's scheduler runs the spawner
to completion in a few laps, so its count is small and the same every time;
ruby's changes run to run.

**Why it is still here.** There is nothing to make equal: the two outputs
cannot agree unless the laps do, and no interpreter controls that. Counting
examples instead of expectations would make the row MATCH, but it would do
so by changing what every other row compares, for one file.

**What fixing it would take.** Nothing in mere-ruby. The file is correct
on both sides (zero failures); read the row as unmeasurable.

## `Refinement#import_methods(Zlib)` imports nothing instead of refusing

```ruby
Module.new { refine(String) { import_methods Zlib } }
# ruby:      ArgumentError "Can't import method which is not defined with Ruby code: Zlib#adler32"
# mere-ruby: no error, and nothing imported
```

import_methods refuses a module whose instance methods are not Ruby code,
and it finds them by asking the module for them (`instance_methods(false)`
and `private_instance_methods(false)`) and looking for a body behind each
name. That is how `import_methods Kernel` raises. Zlib's module functions,
though, are answered by the Zlib receiver's own dispatcher and are not
PRIVATE INSTANCE METHODS of Zlib here -- `Zlib.private_instance_methods(false)`
is `[]` where ruby lists six -- so there is no name to refuse, and the module
looks like one with nothing in it. Fixing it is making Zlib's module
functions enumerable (the same gap as "Reflection cannot ENUMERATE a builtin
class's methods"), not a change to import_methods.

## library/etc/getgrgid_spec moves between MATCH, SLOW and DIFF with the same code

Every example passes on both sides (`pass=2011` each). The file's last example
has twenty threads call `Etc.getgrgid` a hundred times each, and one lookup
here costs about 0.1 s -- it goes to the machine's directory service -- so the
file's CPU time sits right at the harness's per-side budget. Measured on one
binary: SLOW, SLOW, MATCH in three runs; across sweeps it has also been DIFF
once, when a lookup failed inside a thread under load and the thread's report
went to the output.

**Why it is still here.** The verdict is set by the machine's load and its
directory service, not by an answer either interpreter gives. Raising the
harness's budget for one file would hide the next file that is slow for a
real reason.

**What fixing it would take.** A faster Etc.getgrgid (a cache is not
faithful: groups can change under a running process). Read this row as
"passes, and sometimes too slowly to be told".

## RbConfig::CONFIG has the facts, not the build (library/rbconfig_spec stays DIFF)

The keys that are facts about the ruby mere-ruby reports being are answered:
MAJOR / MINOR / TEENY / PATCHLEVEL, RUBY_PROGRAM_VERSION, RUBY_API_VERSION,
RUBY_BASE_NAME, and the cpu / os / vendor parts of RUBY_PLATFORM (host_*,
target_*), with `prefix` equal to RbConfig::TOPDIR. What is not answered is
CRuby's BUILD: its compiler, flags, library names and installation paths
(254 keys in 4.0.6; this has 26).

**Why it is still here.** There is no build of CRuby to describe. Copying a
reference installation's table would put one machine's paths and compiler
flags into every mere-ruby, and would be wrong on the next machine.
rbconfig_spec's first example asserts once per key, so its expectation count
follows the size of the table and the file cannot MATCH without copying all
254 -- a count, like core/thread/list_spec's, not a defect. The four examples
left read the installation's directories (rubylibdir exists, archdir holds
etc.bundle, sitelibdir is on $LOAD_PATH), which mere-ruby does not have.

`expand` now performs in-place make-variable expansion (including escaped
`$$`, suffix substitutions and cyclic references). `fire_update!` updates
transitive dependents using the separate `MAKEFILE_CONFIG` snapshot. The
empty `configure_args` records that mere-ruby has no Autoconf invocation;
it also makes Shellwords receive a String. These APIs do not supply a
CRuby extension ABI or compiler/linker flags.

**What fixing the remaining build integration takes.** An installation
layout and build metadata of mere-ruby's own.

**The build is answered where there is one (2026-11-16, stage 7′ / 8).** An
interpreter that finds `capi/include/ruby.h` beside its executable says its
own build in RbConfig -- the header directory, the executable's directory
and name, clang and the flags an extension for it is built with -- and
ruby's `mkmf.rb` works from that (capi/README.md, "Building an extension").
These are mere-ruby's facts, not a reference installation's table: 97
keys in all, where CRuby has 254, so rbconfig_spec's count is still not met, and a
build without the C API still has only the facts above. What is left a
stand-in is the installation layout (`prefix`, `libdir`, the site
directories), and `ENABLE_SHARED` and a libruby name are deliberately not
said.

**What the native stage needed from it (inventory, 2026-11-13; kept as the
record of where it started).** Facts for whoever takes extensions on (stage
7′ / 8); which of them mere-ruby can answer truthfully was that stage's
call, and the paragraph above is the answer.

- `require "mkmf"` and `create_makefile` read **5 `RbConfig::CONFIG` keys**
  mere-ruby does not have -- rubyhdrdir rubyarchhdrdir CC_WRAPPER topdir
  POSTLINK -- and **79 `MAKEFILE_CONFIG` keys**: the compiler and its flags
  (CC CXX CFLAGS CXXFLAGS CPPFLAGS LDFLAGS DLDFLAGS ARCH_FLAG optflags
  debugflags warnflags cflags cxxflags cppflags CCDLFLAGS DEFS EXTDLDFLAGS
  ADDITIONAL_DLDFLAGS GCC), the link (LDSHARED LDSHAREDXX LINK_SO TRY_LINK
  TRY_LINK_CXX LIBRUBY LIBRUBY_A LIBRUBYARG LIBRUBYARG_SHARED
  LIBRUBYARG_STATIC RUBY_SO_NAME LIBS DLDLIBS LIBPATHFLAG RPATHFLAG LIBARG
  libdirname AR LD), the rules (COMPILE_C COMPILE_CXX COMPILE_RULES
  RULE_SUBST ASSEMBLE_C ASSEMBLE_CXX OUTFLAG COUTFLAG CSRCFLAG CPPOUTFILE
  COMMON_MACROS COMMON_HEADERS COMMON_LIBS MAIN_DOES_NOTHING UNIVERSAL_INTS
  EXPORT_PREFIX CXX_EXT LIBEXT OBJEXT ASMEXT hdrdir), the install and clean
  commands (INSTALL INSTALL_PROG INSTALL_DATA CP RM RMALL RMDIRS MAKEDIRS
  NULLCMD CLEANFILES DISTCLEANFILES DISTCLEANDIRS cleanlibs
  RUBY_INSTALL_NAME), and build_os ENABLE_SHARED PATH_SEPARATOR
  BUILD_FILE_SEPARATOR MKMF_VERBOSE CC_WRAPPER. With those filled from a
  reference installation (a survey only), mkmf loads and writes a Makefile.
  Without them it stops at `mkmf.rb:6689` (`nil + ...`).
- What waits on it in CRuby's tests (CI, main `35f8f34c`): mkmf/* 17 files,
  148 RED; rubygems about 60 RED -- test_gem_commands_exec_command (28: its
  one native test fails the build, and MockGemUi's TermError is a SystemExit
  that ends the runner), test_gem_installer 7, test_gem_ext_builder 5,
  test_gem_ext_cargo_builder_unit 5, test_gem_ext_ext_conf_builder 5,
  test_gem_ext_cargo_builder 4, test_gem_dependency_installer 2, and one each
  in install, pristine, update, uninstaller, resolver_git_specification and
  test_require (dash_i_respects_default_library_extension_priority). The
  -ext-/* files (94, 811 RED) need CRuby's own test extensions built against
  a C API, which is that stage's other half.

## A Proc's instance variables are not carried by #dup / #clone

A Proc can hold instance variables now (they were refused as if it were
frozen), but its copies do not get them: core/proc/dup_spec and clone_spec
"copies instance variables" went from an error to a failure. The copy is
made in the Proc's own path, and the ivars ("prc:<id>@name") are keyed the
way the String/Array/Hash copies' are, so the fix is the same few lines as
the primitive dup arm, in the Proc's copy. "copies the finalizer" is the
Kernel#dup gap (ObjectSpace finalizers are not copied for any object).

## `json`: what the shipped C half does not reproduce

`require "json"` is json 2.18's own ruby (m_json_lib.mere, generated) over a
parser and a generator written in Mere (m_json.mere). CRuby's test/json runs
under unittest/run.sh; what is red there and why, as of this entry:

- **Not json's.** A String/Array/Hash SUBCLASS loses its own `to_s` /
  `inspect` (`class A < Array; def to_s; ...; end; end` answers "[]"), and a
  String-subclass Hash KEY becomes a plain String on insertion, so the
  generator never sees the subclass (5 generator tests). `super` from an
  Array subclass's `<<` does not reach Array#<< (1). A `prepend` on
  Tempfile's singleton class sends `super` from `new` into Delegator's
  method_missing, and tool/lib's leak checker installs exactly that, so every
  test that makes a Tempfile errors (7, json_common_interface). A local
  assigned inside a default argument (`o2 = (predicate = true; nil)`, tool/lib's
  assert_operator) is not a local of the method (1). A Time subclass cannot
  call Time's builtins with an implicit receiver (1). `Regexp.new` called
  implicitly inside `class Regexp` builds a plain object (json/add/regexp,
  1). `Rational.respond_to?(:new)` is true here, so `decimal_class: Rational`
  takes the `new` branch where ruby takes Kernel#Rational.
- **Not reproducible here.** BigDecimal is not implemented (see its entry),
  and Ractor runs sequentially (json's ractor tests are never reached).
- **Deliberately approximate.** The generator writes to an IO once, at the
  end (fbuffer flushes every time its buffer fills; the bytes are the same,
  the number of #write calls is not). A Hash key an on_load proc turned into
  an object with its own #hash/#eql? is not merged with an equal one
  (duplicate detection there is by identity). A Float that is NaN compares
  equal to another NaN when strict + as_json asks "did as_json return the
  same object".

## `42.upto(Float::INFINITY).size` never returns

The size of an Integer#upto / #downto enumerator with a Float::INFINITY
bound is computed by walking it, so it does not return (ruby answers
Float::INFINITY). CRuby's test_enumerator (test_size_for_downup_to) hangs
there and the rest of the file is never reached; unittest/run.sh fixes the
seed so the file stops at the same place every run.


ObjectSpace._id2ref uses checked native integer conversion and actual live
object, Proc, Binding and String handles (corpus 687/688). It respects private
methods, missing-method proxies, receiver-side undef markers and lookup
changes made by a custom respond_to? callback. Resolving one ID reads native
identity metadata instead of calling unrelated objects' object_id overrides.
The independently deliverable count/ID subset is #109. This integrated
stack also includes native value-store enumeration; the Enumerable callback
timeout recorded for #91 remains unresolved.

The broader enumeration/GC work remains tracked by PR #91; this independent
change preserves the base ObjectSpace enumeration implementation.

ObjectSpace.count_objects also counts live String slots (including empty
Strings) and retained Proc/Binding stores in T_DATA/TOTAL (corpus 674). The
String count comes from actual sweep survivors plus new handles; issued
handles for reclaimed slots do not count. This measurement does not require
additional collection or the broader enumeration implementation.

The ID converter also honors primitive singleton undef markers, including
query callbacks which change String/Array/Hash lookup. Error class names
come from the same native tag and preserve the primitive subclass name.

The independent stage 9 GC work records actual collection causes, weak-map
observations and process CPU profiling records. Unsupported compaction APIs
raise NotImplementedError and report respond_to? false. INTERNAL_CONSTANTS
reports only the String structs' real slot sizes (2026-11-23); stat_heap
exposes no nonexistent pools.
The GC-only subset in #112 has 41 explicit exclusions. This integrated
stack also includes 16 ObjectSpace exclusions, for 57 audited exclusions
on both interpreters, reported separately. The Enumerable P2 remains open.


## Stage 9 merge audit after the complete CI run (2026-11-19)

PR #91's prior complete CI 44316999605 attempt 2 is green, but comparison
with complete main CI 44239745755 attempt 3 covers all 758 files and finds
three lower MATCH rows: Enumerable 89 to 88, Optimization 88 to 87, zlib
96 to 95. None is an exclusion; the 57 actual symmetric exclusions remain
separately reported. A green measurement job does not waive these rows.

Merge current main 3b05689f, keeping its compiler 01f5ad73 and bracket seed
155. The only conflict was that seed; the actual 1024 limit and verification
remain unchanged. Fresh independent O2 builds of main and the integrated
GC source f6ed1792 reproduce the original cases sequentially after builds:

- Enumerable: reference 0.22 s, main 1.73 s, both PASS/three assertions;
  GC candidate reaches the original ten-second Timeout, two assertions.
  The outer measurement is 12.357 s / 239,840 KiB without a resource event.
  Issue #113 and its P2 remain open; do not hide real Arrays or change bounds.
- Optimization: the unused named block parameter produces a real extra Proc
  (T_DATA delta 1 versus reference 0). No-call/unused/used controls give
  reference 0/0/1, main 0/0/0, candidate 0/1/1. Main's used control reveals
  its incomplete counter. The true counts stay; issue #130 hands actual
  lazy block-parameter materialization to the VM/evaluator work. The same
  count path is relevant to #109. This test stays enabled, without a new
  exclusion or fabricated zero. unittest/block_parameter_probe.rb preserves
  the three controls in fresh processes.
- The original zlib gunzip memory-leak case passes on all three current
  builds: reference 1.125 s, main 6.515 s, candidate 6.551 s outer execution.
  This selected result does not replace the required complete file/CI row.

The original three files were also rerun under their normal supervisor;
their exact current totals are recorded below. The two genuine blockers
above are outside the original 159-row intake: that inventory remains
two main fixes, 12 honest implementation matches, 57 exclusions and 88
named handoffs. No collector, VM/ISeq, m_state, AST, C API, test or limit is
changed by this audit beyond importing the already merged compiler update.
The PR is not mergeable until these blockers and current hosted gates pass.

```text
ruby/test_enum.rb                                  90 tests  MATCH   88  RED    1  BOTH   1  EXTRA   0
ruby/test_optimization.rb                          89 tests  MATCH   87  RED    2  BOTH   0  EXTRA   0
zlib/test_zlib.rb                                  96 tests  MATCH   96  RED    0  BOTH   0  EXTRA   0
total: 275 tests, MATCH 271, RED 3, BOTH 1, EXTRA 0
```


## 2026-11-19: restore the strict GC merge-gate cases

The unchanged Optimization allocation case now passes with four assertions.
An empty method whose sole formal is its named block parameter, with no
defaults or observer/scheduler, avoids creating an unread Proc. Positional
formals retain the full binder: destructuring can execute to_ary and enable
TracePoint during binding, exposing the block through call/return Bindings. TracePoint, set_trace_func, defaults, threads/fibers, signals and
finalizers retain the full binder. Local-declaration markers are metadata,
not reads of the block. Real none/unused/used T_DATA deltas remain 0/0/1;
the used Proc is still present in ObjectSpace.

The unchanged Enumerable case now completes in 7.919 seconds with all three
assertions under its original ten-second child bound. Native Array length,
size and empty? reads avoid general dispatch only after proving the actual
plain Array entry, its visibility and absence of observers, overrides,
aliases, undef, prepends and refinements. A block with one ordinary positional
formal and one value binds that same value directly, after consuming the
source-Proc state; the surrounding frame, GC roots and flow handling stay.
No objects are filtered out of enumeration and no collection is forced.

The complete Enumerable file improves from 88 MATCH / 1 RED / 1 BOTH to
89 MATCH / 0 RED / 1 BOTH across 90 cases, without losing any previously
passing case. The original Module contract completes all 195 tests / 1,240
assertions with zero failures/errors/skips (22.935 seconds / 359,296 KiB
outer peak, unchanged 600-second / 2-GiB bounds). This local pass does not
erase the earlier Linux clone RSS failure; the new hosted job must pass it.

Corpus 725/726/727 cover actual Proc counts and binding observation, native
Array read dispatch, and one-value block identity/arity/defaults/closures/
bindings/keywords/flow. All three match Ruby with the hash index enabled or
disabled and with MRO caching disabled. Existing native Array singleton-undef
and private-call gaps produce identical failures on the preceding binary;
their separate diagnostics are retained, no new exclusion is added, and the
corresponding existing tests remain enabled. The native-undef gem work owns
that independent behavior; it is not claimed fixed by this read path.

Touched runtime functions: call_method, run_meth_result and bind_block_params,
plus emethod_args; new and-helpers bind_params_body, empty_block_binding_body
and native_array_query. The concurrently changed bind_params implementation
is left alone. No m_state, VM/ISeq, AST/Prism, C API, API inventory, collector
mark/sweep body or resource limit changes. The original 159-row intake and
its 12 honest matches, 57 symmetric exclusions and 88 handoffs (plus two main
fixes) retain their denominator. These extra merge-gate repairs are separate.

The paired comparison covers 12 complete files / 1,390 cases on checkpoint
b54452d8: MATCH 1,297 to 1,299, RED 90 to 88, BOTH 3 unchanged, no previously
passing case lost in any file. This includes Array, Proc, Iterator, Method,
Super, Refinement, Eval, Settracefunc and all 76 allocation comparisons;
those allocation cases remain enabled and retain their 76 existing REDs.

The final observer guard narrows the optimization to a sole named block
formal. Its O2 binary passes the actual original allocation test (four
assertions) and enumeration test (7.768 seconds, three assertions), the
to_ary-activated observer control, all 715 corpus programs in both hash-index
modes, all nine RSS controls and bracket depth 155/1024. The complete Module
contract is repeated on this final runtime: 195 tests / 1,240 assertions,
zero failures/errors/skips, outer 23.441 seconds / 365,632 KiB. The
12-file checkpoint observations are not relabeled as a final-runtime rerun.
The updated hosted CI, Linux Module memory gate and all-file comparison
against complete main remain required before merge. No bound is changed.

## Hash subclass missing hooks used by Rails options

Unknown calls on Hash subclass instances now reach their real inherited
Ruby method_missing, using the existing primitive hook path. Real Ruby
methods, native entries/aliases and refinements retain their precedence.
The unchanged ActiveSupport OrderedOptions setter/getter and stored value
match the reference in a saved-gem diagnostic. This does not establish a
Rails application pass; the original cold six-stage workload still needs
the Class/C API/SHA-2 composition and this change together.

This correction changes only hng_missing_hook. Native undef/private-alias
dispatch gaps already present on the parent remain unresolved; their
diagnostic failures are not converted into exclusions or passing tests.
Original Hash/Method/Super retain 444 MATCH / 2 RED / 8 BOTH (454 cases).
The complete 13-gem original suites have not been rerun on this head; the
parent observations and all resource/comparison gates remain in force.


## Compatible native features before shipped implementations

An activated gem's existing native extension can precede the shipped stdlib
without being selected: the ordered search handled real Ruby files, then
chose the shipped source before asking the native resolver. This mixed the
actual JSON 3.1 facade with an older shipped generator during Rails loading
(#127). Select a compatible native feature in the same load-path prefix when
no physical Ruby file wins. Preserve explicit .rb searches, the native ABI
probe and the shipped fallback after that prefix. resolve_feature_path and
actual require report/use the same native file and its loaded identity.

Only main.mere's resolve_feature, load_path_pick_shipped and do_require0
change, with new mutually recursive shipped_native_path. No additional
top-level Mere values, C API implementation/header, collector, VM/ISeq, AST,
gemtest, API inventory, original test or resource-limit changes.

Corpus 722 (originally 721) independently compiles the same tiny C fixture for each runtime
using that runtime's headers. It covers a real Ruby file before the native
choice, explicit .rb lookup, native feature resolution/loading, its actual
constant, canonical feature identity and one-time execution. The parent
fails at the missing native constant; normal O2 head matches Ruby 4.0.9 with
indexing ON/OFF. Original require/autoload/Marshal retain the exact paired
parent result: 311 cases, 308 MATCH / 0 RED / 3 BOTH. All nine RSS checks
pass; bracket depth remains 933/1024 with the parent's pinned compiler.

The full corpus is 733/733 in both modes. The unchanged C API contract
groups agree normally and under collection stress (loader: reference 48,
Mere 49); all six fault controls fail as required. The ordinary unchanged
JSON 3.1 probe now matches on validation-only composition 61d01f6d.

A new cold original-CLI replay on that composition installs all 68 gems
(232.699 s / 954,624 KiB), then passes the JSON boundary and stops in the
next ActiveModel Module#included native-super call (#129), migration exit 1
in 4.097 s / 318,224 KiB. Reference passes all six stages; candidate boot,
tests and HTTP remain NOT_RUN, without a resource event. The separate
native_candidate.json in #117 preserves the exact run. No JSON attributes,
Rails/gem sources or original inputs/limits are patched. This own branch
is stacked on the Hash candidate; production integration must wait for the
parent series and required hosted gates.

The native feature witness was renumbered from 721 to 722 after the
concurrent parent published its distinct IO witness 721. Its Ruby/C source
is byte-identical; no observation or historical source record is rewritten.

### PR90: Pathname core and physical library extensions

Separating the unchanged shipped Pathname core from pathname.rb's extension
body restores the two original Bundler binstub cases (13 to15 MATCH). Real
pathname.rb files still win ordinary load-path lookup. The core is initialized
when their class body needs it, and factory-first loading preserves the real
core/library phases. Corpus746/747, the710-file corpus and five complete
original test files retain the completed main's passing cases under unchanged
bounds. The five-gem baseline remains48 MATCH/14 RED with both sides' actual
library audits complete. The previous hosted30K-method Timeout remains an
observation requiring a fresh hosted result; the same original file passes
locally on both actual CI binaries and the candidate within60 seconds.


The final Pathname core entry uses an internal identity anchored in the
runtime's stdlib directory. A user's same-named ordinary Ruby file remains
selectable, while the core body keeps its actual implementation(corpus748).
The integrated714-file corpus and original bounded focused/gem measurements
pass. The intermediate head's separate Linux Module clone RSS2.0991655787x
failure remains evidence; fresh final-head hosted gates and every-file
nonregression are still required, with original assertions and limits intact.

## Rails command registration and Ruby subclasses definitions

Ordinary Ruby subclasses definitions on modules/classes now take precedence
over native Class enumeration. Native aliases/retained Methods and super
retain their actual entry; Ruby lookup and reported ownership stop at the
native Class boundary. The actual unchanged Rails RakeCommand registers
and is found in an independent saved-gem diagnostic. This does not establish
successful migration, full boot, app tests or HTTP. A fresh locked cold
replay on a validation-only composition installs all 68 dependencies and
passes command registration, then fails migration on the actual
ActiveSupport OrderedOptions setter (#123). Boot/tests/HTTP remain NOT_RUN.
Hash missing hooks remain outside this Class-only correction.

Redefining a generic Ruby method after aliasing it away and back can retain
its old alias source name for super (#124). That smaller non-Class-native
case already fails on unchanged main and the gem candidate. The separate
Class replacement witnesses isolate mutations in fresh processes; no
existing test is omitted and no generic metadata repair is claimed here.

The subclasses native boundary is also used by defined?(super) and bound/
unbound Method#super_method. Saved native Methods remain callable after
the receiver undefines the source name. The focused original files retain
525 MATCH / 1 RED / 1 BOTH. Hosted Linux has a separate unresolved
TestModule#test_module_clone_memory_leak RSS failure (2.181378x); its
2x limit remains unchanged and it is not classified as known noise.


The Rails issue #129 candidate restores Module's real private notification
entries when Ruby overrides delegate with super. All seven hooks, their method
metadata and native-owner/undef boundaries have focused reference comparisons;
the existing five core test files retain 525/527 MATCH without a per-file drop.
This branch is based on the Class dispatch candidate and does not include the
C API, SHA-2, Hash or native-require candidates needed for the separate Rails
integration replay. Rails application success remains unconfirmed here.

The notification candidate completes 707/707 corpus programs in both hash-index
modes. Saved native invocation remains distinct from a generic metadata gap:
a saved Method/UnboundMethod may report a later Ruby replacement's arity and
parameters. The Array#length control already fails on the parent; the analogous
Module hook control also fails on unchanged main. This separate snapshot gap
is not claimed fixed by the notification correction.


The fresh-home Rails replay with the independent runtime candidates now passes
this notification failure. Validation-only source b9056808 installs all 68
locked dependency gems in 210.753 seconds / 862,800 KiB. Migration proceeds
to unchanged ActionController source and exits 1 on an absolute-root dotted
extend argument (issue #134; 3.999 seconds / 318,752 KiB, no resource event).
Reference passes all six stages; mere boot/tests/HTTP remain NOT_RUN. The
record is retained separately in intake #117 as module_candidate.json, with
the same locks and 600-second / 2-GiB bounds. This is not an application pass.
The independent saved-native metadata limitation is issue #133, distinct
from issue #124's alias-origin reproduction.


### Notification Method review corrections

The two review reproductions exposed native-entry provenance and
visibility-only super boundaries. A native Method selected below a Module
prepend now records the proven native entry directly instead of asking
has_meth on its owner again; bound/unbound super methods and bindings retain
that entry and UnboundMethod records its selected owner explicitly. The
Method-specific query resumes above the actual body represented by a
visibility-only entry, while retaining an intervening visibility entry as
an observable Method owner. Native dispatch/defined-super traversal keeps
its existing semantics.

Corpus 724 covers published native methods, a wrapper before the visibility
owner, bound/unbound super below a Module prepend, and retained native calls
after undef. The reference outputs match with normal caches, hash indexing
disabled and MRO caching disabled. The five original core files again retain
525 MATCH, 1 RED and 1 BOTH across 527 cases, per-file unchanged.

The separate generic metadata gap #133 also reproduces when capturing a
native Method before prepending a wrapper: parameters and source_location
can follow that wrapper. This occurs on unchanged main as well. Native
invocation and selected owner are fixed here; captured-method metadata after
lookup mutations is not claimed fixed. The recorded b9056808 Rails replay
uses the preceding notification implementation c4477641 and remains tied to
that exact source; it is not relabeled as this reviewed implementation.


Final review candidate validation: all **708/708 corpus programs** match Ruby
with the hash index ON/OFF, including both notification witnesses. The five
original core files again retain 525 MATCH / 527 cases with no per-file drop;
all nine RSS checks pass and generated C needs 155/1024 bracket levels. Both
review reproductions also match with MRO caching disabled, including when
both the hash index and MRO cache are disabled together. The review correction
changes only the Method/UnboundMethod super arms of invoke_val_c0 and the two
new and-helpers module_notification_method_after/module_notification_method_mark.
Full hosted CI and its per-file comparison remain required before merge.

## Rails dependency checksums and the next command boundary (2026-11-19)

SHA-2 can use the real internal OpenSSL provider when already loaded, as
RubyGems package security does. Digest-only and portable targets retain the
original algorithms. This does not make large standalone interpreted
hashes fast. The public algorithms and their real results are unchanged;
no checksums are skipped or supplied from the dependency manifest.

The own C API + SHA-2 candidate installs all 68 pinned Rails dependencies
inside the existing 600-second / 2-GiB budget. Main still needs the separate
mkmf/build metadata integration. The candidate's next failure precedes DB
migration: Rails::Command's Ruby subclasses registry is bypassed by the
native Class#subclasses path. The small module/inherited reproduction also
fails on unmodified main. Rails boot, SQLite execution, application tests
and HTTP remain unconfirmed on mere-ruby; the reference app remains healthy.


The SHA-2 provider connection splits updates into 1-MiB byte slices, so
large standard Digest inputs do not inherit the private provider wire
request limit. Actual 64-MiB-plus binary inputs match the reference for
SHA256/384/512 through direct, buffered incremental and file entry points.
The 64-MiB provider wire bound itself remains unchanged. This does not
remove the existing buffered Digest implementation's memory cost.

## Rails application installation and execution (2026-11-19)

`railstest/` fixes a Rails 8.1.4.1 application, 69 source archives and
Ruby 4.0.9 as the reference. The reference passes migration, boot, six
application tests / 31 assertions and real localhost HTTP served by Puma.
This is an application measurement, not Rails' own framework suite.

Current main 12ca1df2 installs Bundler but stops installing bigdecimal 4.1.3:
loading mkmf raises NoMethodError because RbConfig's rubyhdrdir is absent.
The standalone `railstest/probes/mkmf.rb` reproduces that boundary without
Rails. [Issue #116](https://github.com/284km/mere-ruby/issues/116) records the
reproduction and its relationship to the actual build metadata/mkmf work
in #95. No CRuby headers or compiled gems are substituted. Mere application
stages remain NOT_RUN, and all 600-second / 2-GiB process-family bounds stay.

After dependency installation works, rerun the frozen application stages
before claiming boot, SQLite, HTTP or test compatibility. Original Rails
component suites and broader application workloads still need measurement.
See [railstest/README.md](railstest/README.md) and its separate latest record.


An independent direct-load diagnostic of the locked Rails fixture also
stops at ActiveSupport::OrderedOptions' dynamic setter: Hash subclass
instances bypass a Ruby method_missing for unknown names, although their
class and reported hook owner are correct. This reduces without Rails on
main (#123) and belongs to the gem session's primitive missing-hook work.
It is separate from command-registry issue #121. Saved gems are reused
only in this diagnostic; the original cold CLI stages remain unchanged.


## Native-build children and the declared reference fallback

The validation-only Class/Hash/gem composition a9c8a2ff has a separate cold
record in load_path_candidate.json. Reference passes all six stages, but
Mere dependency installation stops at bigdecimal (33.243 s / 620,816 KiB,
exit 5, no resource event): RubyGems' unchanged native builder passes its
reference source directory through -I, so monitor.rb asks for monitor.so.
The four application stages remain NOT_RUN. This failed run is preserved;
the Hash hook is not reached in it.

The intake bootstrap now moves only its explicitly declared reference
fallback behind the interpreter's own libraries, including when inherited
through a child's -I. RUBYOPT defers automatic RubyGems startup until the
bootstrap restores that order, then requires unchanged RubyGems on both
interpreters. Otherwise RubyGems can load monitor before any -r bootstrap.
The reference's own stdlib order and all other explicit source directories
remain unchanged. No require implementation, RubyGems/Rails/gem source,
RbConfig value or API inventory changes. This
is the intake counterpart of #90's mspec/corpus fallback-ordering repair;
it does not change that PR or globally suppress physical library overrides.

A real child-CLI control first fails on a foreign monitor wrapper, then
loads the runtime's monitor after the bootstrap. Another explicit source
still wins over the fallback, and reference-own path order is identical.
The original archives/app/limits and historical JSON files are unchanged.
The workload must be replayed cold with this bootstrap before claiming
any later stage passes.


## Hash candidate reaches the locked JSON generator

hash_candidate.json is the fresh original-CLI replay on validation-only
source 0b76e819, with C API #95, bounded SHA-2 #120, reviewed Class #125,
Hash #126 and the intake child-startup correction. The runtime binary is
unchanged from a9c8a2ff; only the measured startup inputs changed. Its full
735-file corpus matches with indexing ON and OFF. The same frozen archives,
fresh gem homes/native builds and 600-second / 2-GiB bounds remain.

Reference passes all six stages, including six tests / 31 assertions and
real Puma HTTP. Mere installs all 68 dependencies in 201.059 seconds /
948,608 KiB, then the original migration CLI passes the Hash configuration
and fails on JSON::Ext::Generator::State.default_sort_keys_proc= (2.273 s /
268,896 KiB, exit 1, no resource event). Boot/tests/HTTP remain NOT_RUN.
The earlier main, C API, provider, Class and load-path records are unchanged.

The actual JSON 3.1.0 Ruby facade loads, but shipped parser/generator source
is selected despite the activated gem's independently built native files
earlier on the load path. probes/json_generator.rb is a gem-only ordinary
require reproduction. Issue #127 tracks native feature selection; no JSON
attribute, source patch or forced older gem conceals it. Explicitly loading
the own native libraries after the failed facade is a separate diagnostic
whose sorting/parsing output matches; it is not used by the original run.
Full Rails component suites remain unmeasured, and no Rails app pass is claimed.


## Native-selection candidate reaches Module's included super

native_candidate.json preserves the next fresh original-CLI paired run on
validation-only source 61d01f6d, including native selection #128. Each runtime
again installs from the same lock into an empty home and builds its own
extensions. All six reference stages pass, including six tests / 31 assertions
and real Puma HTTP. Mere installs all 68 dependencies in 232.699 seconds /
954,624 KiB and passes the previous registry, Hash and JSON boundaries.

Migration then exits 1 in 4.097 seconds / 318,224 KiB at ActiveModel's
respond_to_without_attributes? on its AttributeMethods module. Boot/tests/
HTTP remain NOT_RUN; there is no resource event. The original app, lock and
600-second / 2-GiB bounds are unchanged, and earlier records are retained.

An independent TracePoint diagnostic identifies the original missing call
as included. probes/module_native_hook.rb reduces it without gems: a Ruby
included override's super misses Module's native default and calls an
unrelated instance method_missing on the module itself. Reference returns
the real nil result. The same failure occurs on the Hash parent, so it is
not claimed as introduced by the native-file correction. Issue #129 hands
this ordinary native-super/notification boundary to the generic dispatch
work. No Rails alias or notification return is fabricated to conceal it.

The preceding JSON probe now matches using normal require, with no native
preload workaround. Original require/autoload/Marshal counts and all 733
native-branch corpus files match their stated comparisons; existing C API
contracts hold normally/under stress and all six fault controls fail. These
do not establish a Rails application or framework-suite pass.


## Module notification candidate reaches ActionController syntax

module_candidate.json preserves the fresh paired replay on validation-only
source b9056808, including notification correction #132 and the synchronized
native-selection parent. Both sides use the original 69 locked source
archives, initially empty homes and independently built native extensions.
All six reference stages pass, including six tests / 31 assertions and real
Puma HTTP. Mere installs all 68 dependencies in 210.753 seconds / 862,800 KiB.

The original migration CLI passes the preceding Module included failure and
then exits 1 in 3.999 seconds / 318,752 KiB at unchanged ActionController
source: extend ::AbstractController::Railties::RoutesHelpers.with(app.routes).
The parser reports expected end of statement. Boot/tests/HTTP remain NOT_RUN;
there is no resource event. Earlier records, app sources, lock and 600-second /
2-GiB bounds are unchanged; all 18 new stdout/stderr hashes were verified.

probes/absolute_extend.rb reduces the absolute-root factory argument without
gems and checks lexical anchoring. Even the single original extend statement
fails syntax checking on unchanged main and this composition, while Ruby
accepts it. The bare absolute constant, adjacent keyword command and property
assignment controls parse on both. Issue #134 records parse_stmt_id's special
extend branch consuming only the scoped constant and leaving the dotted
call unparsed. No Rails source patch or changed grammar input conceals it.

The independent #132 notification branch completes 707/707 corpus programs
with indexing ON/OFF and preserves all five core files (525 MATCH / 527 cases).
The synchronized #128 branch separately completes 734/734 programs. Neither
is a full-corpus claim for this combined b9056808 composition. A separate
pre-existing saved native Method metadata gap is tracked in issue #133; its
Array#length control fails on the parent and is not an actual Rails blocker.
Rails application and framework-suite success remain unestablished.

## Rails loading: remaining evaluator boundaries (2026-11-20)

Rooted extend/include factory expressions, real class/module singleton
extend overrides, autoloaded scoped class namespaces and autoload's main
require receiver have small matching witnesses in corpus 729-732. The
original Module/Syntax/Parse/Forwardable/Method/Super/Autoload/Require files
retain main's per-file MATCH counts (722 cases, 717 MATCH / 1 RED / 4 BOTH).

A validation-only composition still stops migration at a Module subclass's
block-bearing define_method. Boot, the application's tests and HTTP are
not reached. The selected original ActiveSupport OrderedOptions, Concern
and Inflector files discover all 521 cases: 513 MATCH / 8 RED. Remaining
failures include Hash subclass default reads and Enumerable iteration,
String-subclass gsub! super, and Unicode lookbehind. This is not the whole
Rails test suite. No original test or exclusion was changed to obtain it.

Scoped class namespace identity does not repair the existing module_eval
lexical-nesting bug: unittest/scoped_class_lexical_probe.rb returns :missing
on reference Ruby and :found on both preceding main and this candidate.
It is an explicit failing diagnostic, not a passing corpus case.


## Module subclass factories and native mixin super (2026-11-20)

Corpus 733/734 now matches real Module-subclass define_method closures,
named visibility, frozen receivers, Ruby overrides, native mixin super
returns and singleton missing hooks with blocks. The actual ActiveModel
factory and Concern boundaries advance in an own Rails composition.
The next unchanged migration failure is credentials-path construction in
Pathname#initialize. Boot, application tests and HTTP remain NOT_RUN;
selected ActiveSupport Hash/default/Enumerable, String gsub! super and
Unicode-lookbehind failures remain unclaimed. No runtime or test resource
bound, original test, or exclusion changes were made for these fixes.
The rooted-loading review also fixes the shadowed three-segment namespace
regression: corpus738 verifies the lexical first constant, remaining namespace
walk, explicit root and autoload on both definition paths. The separate
module_eval lexical-nesting diagnostic above remains a known failure.

Module review corrections retain original missing dispatch for non-native
Regexp/notification names and send method_added to the actual Module-subclass
receiver, including native tracing and undef. Corpus739/740 covers these
boundaries; no original test was excluded for them. The separate native
alias predicate diagnostic in unittest/native_alias_method_predicate_probe.rb
prints true on Ruby and false on both main and this candidate; it remains
unresolved and is not a passing corpus case.


## Rails Hash options and lexical mixins: measured boundary (2026-11-20)

Corpus735-737 verifies real Hash default reads through Ruby overrides/native
super/aliases, real Hash subclass each for count/entries, and lexical/runtime
mixin arguments with autoload, inherited constants, privacy and const_missing.
The full718-file corpus and complete original twelve-file1,302-case comparison
retain every main PASS under unchanged resource bounds. A full-corpus regression
in525 was fixed, not excluded. The captured constructor default-block behavior
is a separate existing prerequisite; the isolated default-read witness uses
Hash#default_proc= to set the real Proc.

An own Rails composition reaches actual migration, where a prepended Range#===
calling super compares the Range object for equality and rejects precision6.
Boot, application tests and HTTP remain NOT_RUN. Earlier selected original
ActiveSupport measurements remain537 MATCH/4 RED out of541; no framework-wide
or cold application pass is claimed from these runtime fixes.


## Range native super and the next measured Rails boundary (2026-11-20)

Corpus741 repairs Range#=== through prepended super and saved native aliases
using real bounds and comparator calls. Complete original Range/Super/Method/
Module files retain main's409 MATCH/1 RED out of410, and the719-file corpus
matches in both index settings. The own Rails composition now passes migration;
boot's locked-source check then catches Bundler#full_gem_path outside the actual
own gem home. Application tests and HTTP remain NOT_RUN; cold installation is
not reclassified as passing.

The same selected four original ActiveSupport files now give539/541 MATCH;
the two titleize failures remain explicit work. A separate existing direct
Range primitive/object comparison gap remains reproducible without super:
unittest/range_primitive_object_comparison_probe.rb returns[:direct, false,
false] on reference Ruby and an ArgumentError on main and this candidate.
It is a failing diagnostic, not a passing corpus case or exclusion.

The follow-up scoped-namespace review fixes Object::Branch::Child, inherited
namespace constants and intermediate const_missing results as real scope
lookups (corpus742). Both definition paths retain the lexical first constant,
privacy and autoload behavior. The712-file corpus and original nine-file784-case
comparison pass without losing a main PASS. The separate module_eval lexical
negative remains an explicit failing diagnostic; this change does not claim it.


## Constant path heads in qualified reopening

`module A::B` searches the scopes actually present in Module.nesting.
An A namespace prefix absent from that nesting no longer shadows the top
level or a real enclosing lexical scope. Qualified reads, method reads and
class definitions use the same constrained lookup; corpus760 includes both
review reproductions and true nested shadowing controls731/738. Final full
corpus721 and original402 MATCH across404 cases are retained. The separate
module_eval lexical-nesting diagnostic remains unresolved; this repair does
not claim a full Rails pass or change any original test, exclusion or bound.

Native-check stdlib fallbacks are explicit: the C extension runners set
MERE_RUBY_STDLIB_FALLBACK to the actual reference library directory. A
RubyGems extension child can repeat it through -I; native-backed shipped
features still use this runtime's implementation there. Other user paths
and pure Ruby source retain ordinary ordering. Corpus525 covers a native
wrapper, and unchanged mkmf contracts plus seven real native gem installs
pass. The C API spec gate retains its existing unsupported cases and bounds;
2277 candidate cases versus2584 reference is not a claim of complete C API.

Declared reference fallback directories are now deferred for both shipped
and unshipped feature lookup. This covers Psych/YAML wrappers whose native
core names do not appear in the earlier native-feature filter. Ordinary
user source paths retain precedence, and no inactive path is added to the
search. The real YAML child reproduction and all 11 library controls pass.
The earlier native-name-only behavior is superseded; native Method dispatch
and other independent compatibility gaps are not claimed solved by this
ordering repair.


The Hash native-read review fixes repeated observable #hash calls using one
real local search code. Corpus735 retains value/call-count controls for saved
aliases, super, collisions, changed codes, reentrant reads, empty and identity
hashes. Both the native custom-key entry and Ruby override precedence are
covered. The719-file corpus and original twelve-file1,302-case comparison
retain every main PASS under unchanged limits. This does not claim to fix all
other Hash operations' hash-call ordering or the remaining Rails boundaries.


The Range super follow-up now distinguishes a prepended/subclass wrapper from
a replacement defined on Range itself. It uses the real remaining ancestor
position, including the native entry before lower Ruby definitions, and retains
main's per-file PASS identities in five complete original files (530 MATCH/
1 RED/1 BOTH out of532) plus the720-file corpus. Native Kernel Method binding
on a Range and primitive undef bypass remain explicitly failing standalone
probes above; neither was repaired by changing a value or hiding a test.

## The original Rails native-install blocker is resolved on integrated main

The fresh cold replay in railstest/main_native_install.json uses main 2e2ab568,
normal O2 and its pinned compiler 01f5ad73. The merged #95 build/header metadata
and #120 SHA-2 provider are sufficient for Bundler and all 68 frozen dependencies
to install, including bigdecimal 4.1.3, in 253.379 seconds / 914,976 KiB. The same 69
source archives, empty per-interpreter gem homes, independently built native
extensions and 600-second/2-GiB bounds remain. The mkmf probe also succeeds
using this runtime's own actual headers. Issue #116's first-build boundary
is resolved; the old main 12ca failure remains a historical measurement.

Reference passes all six stages, six application tests / 31 assertions and
Puma HTTP. Mere's next migration command fails at the separate registry issue
#121 (perform on nil), exit 1 in 2.062 seconds / 199,616 KiB without a limit event.
Boot, tests and HTTP remain NOT_RUN; the complete measurement is RED. No
runtime function, lock, fixture, original test, exclusion or bound changes.


## GC compiler integration after PR145

Compiler408b03d9 is now selected with main while retaining the published
VM correction and all truthful GC/ObjectSpace behavior. The159-row intake
stays14 MATCH/57 reasoned exclusions/88 handoffs. A fresh comparison keeps
all76 allocation cases enabled; its57 exclusion identities and reasons match
on reference and Mere. The existing weak-reference count, VM allocation
and native attribution gaps remain explicit. No collector value, exclusion,
original test or limit was changed to obtain the new730-file corpus result.

## Native loading after the main compiler update

The PR145 compiler408b03d9 setting is retained when integrating main; the
native/shipped fallback ordering and child-launcher implementation are
unchanged. All726 corpus programs, actual mkmf builds and seven native gems
retain their passing controls. Full hosted per-file acceptance remains a
merge requirement; this configuration integration does not establish a
complete Rails pass or change any accepted snapshot or resource bound.


## Stage9 after the native-loading merge

The PR90 native-loading repair is integrated without changing the collector
or GC exclusion ledger. Native builds and child library loading are checked
with the GC changes together. All738 corpus programs and the selected
original166-case comparison retain their measured results; all57 exclusions
remain explicit and identical across runtimes. The existing87 RED in that
comparison, including all76 allocation cases, stay visible. This integration
does not claim a complete Rails pass or a fix for native memory attribution.

The synchronized native-selection branch retains declared reference stdlib
fallbacks through repeated child -I arguments, including actual YAML/Psych
native prerequisites, and preserves unrelated user paths. Its new normal O2
receipt is751/751 corpus programs in both hash modes; original require,
autoload and Marshal retain308 MATCH/0 RED/3 BOTH across311 cases.
The real mkmf context/child,14 contracts, stress and negative controls pass.
These checks do not establish a Rails application/framework-suite pass or
complete C API compatibility; earlier original Rails failures remain recorded.

Class/Module case equality now honors a real Ruby singleton === before the
native Module entry, including inherited/private hooks and when splats. Actual
Module/Kernel ancestor positions preserve native super semantics. Corpus743,
the721-file corpus and eight original CRuby files retain main's passing cases.
This resolves the observed ActiveSupport TimeWithZone cast errors in the warm
app diagnostic; three original app errors remain (retry and unknown <=>), and
the original direct-start Bundler selection, cold installation, HTTP and the
whole Rails suite remain unverified. Existing native Method owner/undef probes
above are separate gaps and are not claimed by this dispatch repair.


Native comparator alias metadata: after rebinding Kernel#=== as Module's
entry, saving that rebound entry under another name still reaches an
unsupported primitive comparator. The previous main and the #141 parent
already fail this way; the class-case review fix does not claim it solved.
`unittest/module_kernel_comparator_alias_probe.rb` preserves the original
comparison against Ruby 4.0.9. This dispatch diagnostic is separate from the related native
Method metadata work in [#133](https://github.com/284km/mere-ruby/issues/133).
No upstream assertion or existing corpus program is skipped or excluded.

Saved native Module comparator calls after a prepend now retain their real
native owner. Corpus 749 and unittest/module_saved_comparator_method_probe.rb
cover the matching and nonmatching calls; both agree with Ruby 4.0.9.

A separate Method#super_method reflection gap remains when a class receiver's
=== comes from prepends on Module. With two forwarding comparators, Ruby
walks SecondComparator, FirstComparator, Module and Kernel. The #141 baseline
71e95b9a and the current implementation return SecondComparator and then nil.
This receiver-chain lookup predates the native comparator call repairs.

PR #132 now targets main and includes the unmerged Class registry correction,
so its integration no longer depends on merging into a closed parent branch.
The actual RakeCommand registry matches Ruby in a saved-own-gems diagnostic;
the fresh app's unchanged migration CLI advances to the separate Hash setter
issue #123. This is not a new cold-install or Rails application/framework pass.
The independent alias-origin and saved-native-metadata issues #124/#133 remain.
Normal O2 validation covers 723 corpus programs in both hash modes and all 527
original Class/Module/Method/Super/Refinement cases with 525 MATCH / 1 existing
RED / 1 BOTH, no per-file MATCH loss against completed main d9826ac9. Class's
native fixture is built separately against each interpreter's real headers.
No original test, exclusion, resource bound or API inventory changes.


## Class visibility entries in Method traversal (2026-11-22)

The PR 132 Class visibility review is corrected in f3d22a1a. Both
Method and UnboundMethod resume above the body represented by a visibility
entry; prepends retain the intervening singleton owner. Selected Ruby/native
bodies remain callable with and without blocks, including binding, copies,
yields and to_proc. All 72 focused comparisons, the original 527-case core
comparison and all 748 corpus programs retain their passing cases. No
original test, snapshot, exclusion, API policy or resource bound is changed.

Separate reflection controls already differ on integrated parent 161b40d0:
unbinding a private inherited native subclasses Method reports the singleton
owner rather than Class; a redundant public declaration creates a singleton
owner rather than retaining a Class prepend's owner. These controls and the
independent saved-metadata/alias issues 124/133 remain outside this traversal
and selected-body correction. The receipt preserves their reference/parent
outputs. Fresh hosted CI and latest-main per-file acceptance remain required.

## Selected native Class Method behind a prepend

Class.prepend no longer makes a native subclasses super_method call the
wrapper again. Bound/unbound selection and unbind retain the already-proven
native owner; corpus724 checks copies and rebinding too. All723 corpus
programs and original525 MATCH counts are retained at unchanged bounds.
The separate issue133 about captured native metadata after later lookup
mutations remains unresolved; this repair claims invocation and owner only.

## Lexer review: comments and receiver class calls

A backslash at the end of a comment no longer changes the following regexp
or character literal into continuation syntax. Only actual code continuations
are recorded, separately for nested lexer invocations. Whitespace before a
method named class, after `.` or `::`, keeps heredoc arguments rather than
opening a singleton class. Corpus761/762 covers these review regressions.
The full721-file corpus and original Parse102/Syntax167/Literal31 MATCH
counts are retained. The pre-existing invalid-symbol Syntax leak Timeout
and reference skips remain; these repairs do not establish a full Rails pass.

## A child does not inherit a trapped SIG_IGN (Mere's spawn)

After `Signal.trap("INT", "IGNORE")`, a child started with spawn, system,
IO.popen or exec answers `trap("INT", "DEFAULT")` with "DEFAULT"; ruby's
child answers "IGNORE" (an ignored disposition survives exec(2)). Mere's
posix_spawn path (codegen_c) sets SIGPIPE, SIGINT, SIGQUIT, SIGTERM and SIGHUP
to the default in every child (POSIX_SPAWN_SETSIGDEF), which undoes the
user's ignore along with the runtime's own handlers (a handler is reset at
exec anyway). The fix is Mere's: default only what the runtime itself set to
SIG_IGN, or take the set from the caller. A process STARTED with the signal
ignored keeps it (signal_inherited_ign, corpus/778).

## ruby/spec optional/capi: what is left (2026-11-22, 2,394 of 2,592)

- **A pointer C keeps across a call** (string_spec, 2): `ptr =
  RSTRING_PTR(s); rb_yield(s); ptr[2] = ...` expects ptr to see what Ruby
  wrote during the yield. Here the bytes are a copy fetched when C asks; to
  follow, every String a C call watches would be fetched again after every
  up-call. Not done for two examples.
- **A Regexp's encoding changed in place** (encoding_spec, 3:
  rb_enc_associate / _index / rb_enc_copy on a Regexp). A Regexp is a value
  without identity here; a re-encoded copy would only look right. A named
  NotImplementedError.
- **respond_to? of an rb_f_notimplement method** (object_spec, 2): ruby
  answers false; here the method is an ordinary one. bo_notimpl covers the
  interpreter's own (GC's compaction); methods C defines would need it in
  the general lookup.
- **rb_block_lambda on a `&proc`** (kernel_spec, 1) should hand that Proc
  back unchanged; here every block becomes a lambda copy. The interpreter
  knows a block came from `&` (blk_amp_src) but not at the C boundary yet.
- **rb_set_end_proc's output** (kernel_spec, 1): the C function runs at exit
  but what it writes is not where the spec reads it.
- **digest_spec** (17): needs Fiddle (`require 'fiddle'` fails, and the spec
  returns early). Fiddle is a native gem over libffi.
- **debug_spec, tracepoint_spec** (54): the debug inspector and TracePoint
  from C are the VM's own structures (capi/unsupported.c).
- **class_spec, 3**: rb_define_class* with a name that is no constant's
  (`_INVALID_CLASS`); #157's define_class answers them.
