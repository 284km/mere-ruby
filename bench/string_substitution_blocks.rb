# frozen_string_literal: true
mode = ARGV.fetch(0, 'normal')
count = Integer(ARGV.fetch(1, '10000'))
seed = ARGV.find { |arg| arg.start_with?('--seed=') }
srand(seed ? Integer(seed.split('=', 2).last) : 1)
if mode == 'normal'
  count.times { raise 'replacement changed' unless 'abc'.gsub(/b/) { 9 } == 'a9c' }
elsif mode == 'break'
  count.times { raise 'break value changed' unless 'abc'.gsub(/b/) { break 9 } == 9 }
elsif mode == 'large'
  source = 'ab' * 20000
  expected = 'cb' * 20000
  count.times do
    raise 'large replacement changed' unless source.gsub(/a/) { 'c' } == expected
  end
  raise 'receiver changed' unless source == 'ab' * 20000
else
  raise ArgumentError, mode
end
GC.start
p [mode, count]
