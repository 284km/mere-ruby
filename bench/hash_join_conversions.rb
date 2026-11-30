# Compare a whole join call, including native dispatch and inspection.
mode = ARGV.fetch(0, 'plain')
count = Integer(ARGV.fetch(1, '10000'))
srand(Integer(ARGV.find { |s| s.start_with?('--seed=') }.to_s.split('=', 2)[1] || '1'))
class JoinBenchHash < Hash
  def to_str = 'x'
  def to_s = 'x'
end
if mode == 'plain_alias'
  class JoinOtherAliasHash < Hash
    alias to_ary to_a
  end
end
value = case mode
when 'plain', 'plain_alias' then {a: 1}
when 'subclass' then JoinBenchHash[a: 1]
when 'string' then 'x'
else raise ArgumentError, mode
end
array = [value]
sum = 0
count.times { sum += array.join.bytesize }
GC.start
p [mode, count, sum]
