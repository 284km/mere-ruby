# What every program on RV64 passes through, run on the emulator by
# tools/rv64_smoke.sh (CI's rv64-build job). The lines marked `# =>` are the
# expected output, in order; stderr must stay empty and the exit status 0.
#
# Startup and the exit (the CPU clock is read at both, and NKF is cleaned up
# after at_exit) reach every program, so a refused extern there ends all of
# them; GC.start makes one collection, which reads the CPU clock again; a
# module body (Etc's, at require) is a catch that loses a refusal's name.
puts 1 + 2
# => 3
GC.start
p GC.count > 0
# => true
require "etc"
p Math.cbrt(27.0)
# => 3.0
p File.stat(__FILE__).size > 0
# => true
p Process.clock_gettime(Process::CLOCK_MONOTONIC).is_a?(Float)
# => true
# There is no process CPU clock here: ruby's answers where gc.c finds none.
GC::Profiler.enable
GC.start
p GC::Profiler.raw_data.last[:GC_TIME]
# => 0.0
begin
  Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID)
rescue Errno::EINVAL => e
  p e.class
end
# => Errno::EINVAL
# ...nor a thread CPU clock: no other clock stands in for it
begin
  Process.clock_gettime(Process::CLOCK_THREAD_CPUTIME_ID)
rescue Errno::EINVAL => e
  p e.class
end
# => Errno::EINVAL
# A child's standard three are blocking, as ruby makes them before exec. The
# emulator's host can set O_NONBLOCK but can neither clear nor read it, so only
# a descriptor this process opened and never made non-blocking is known to be
# clear: a spawn handing the child anything else -- an IO.pipe end (which this
# process made non-blocking) or its own inherited stdio (whose flag the parent
# may have set) -- is refused, since the child would otherwise stop at the
# first full pipe. A backtick runs while it takes the one-call path, and is
# refused once a descriptor above 2 is held (it then spawns, handing the child
# this process's inherited stdin and stderr).
p `echo plain`
# => "plain\n"
null_in = File.open(File::NULL)
null_out = File.open(File::NULL, "w")
p system("true", in: null_in, out: null_out, err: null_out)
# => true
# ...once: the child shares those descriptions from then on and could have
# made them non-blocking
begin
  system("true", in: null_in, out: null_out, err: null_out)
  p :spawned_with_a_descriptor_a_child_held
rescue NotImplementedError => e
  p e.class
end
# => NotImplementedError
# O_NONBLOCK belongs to the open file description that a dup shares: a dup of
# a blocking descriptor is clear, and stops being so when the flag is set
# through the original
require "io/nonblock"
original = IO.for_fd(IO.sysopen(File::NULL, "w"), "w")
alias_out = original.dup
p system("true", in: File.open(File::NULL), out: alias_out, err: File.open(File::NULL, "w"))
# => true
original = IO.for_fd(IO.sysopen(File::NULL, "w"), "w")
alias_out = original.dup
original.nonblock = true
begin
  system("true", in: File.open(File::NULL), out: alias_out, err: File.open(File::NULL, "w"))
  p :spawned_with_an_alias_made_non_blocking
rescue NotImplementedError => e
  p e.class
end
# => NotImplementedError
r, w = IO.pipe
begin
  Process.wait(spawn("true", in: null_in, out: w, err: null_out))
  p :spawned_with_a_nonblocking_stdout
rescue NotImplementedError => e
  p e.class
end
# => NotImplementedError
begin
  system("true")
  p :spawned_with_inherited_stdio
rescue NotImplementedError => e
  p e.class
end
# => NotImplementedError
begin
  `echo held`
  p :backtick_with_a_descriptor_held
rescue NotImplementedError => e
  p e.class
end
# => NotImplementedError
