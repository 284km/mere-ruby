# frozen_string_literal: true
# Compare paired runs with MERE_RUBY_GC_TIGHT=1 and the same --seed.
count = Integer(ARGV.fetch(0, '20'))
size = Integer(ARGV.fetch(1, '50000'))
seed = ARGV.find { |arg| arg.start_with?('--seed=') }
srand(seed ? Integer(seed.split('=', 2).last) : 1)
source = "\u20ac" * size
expected = '?' * size
count.times do
  converted = source.encode('US-ASCII', undef: :replace)
  raise 'replacement changed' unless converted == expected && converted.encoding == Encoding::US_ASCII
end
GC.start
p [count, size, source.bytesize]
