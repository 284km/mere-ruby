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
# A child's standard three are blocking, as ruby makes them before exec. The
# emulator's host can set O_NONBLOCK but not clear it, so a spawn that hands
# the child a descriptor this process made non-blocking (an IO.pipe end) is
# refused -- the child would otherwise stop at the first full pipe -- while
# one that redirects no such descriptor runs.
p system("true")
# => true
r, w = IO.pipe
begin
  Process.wait(spawn("true", out: w))
  p :spawned_with_a_nonblocking_stdout
rescue NotImplementedError => e
  p e.class
end
# => NotImplementedError
