# frozen_string_literal: true
mode = ARGV.fetch(0, 'symbol_filter')
count = Integer(ARGV.fetch(1, '10000'))
seed = ARGV.find { |arg| arg.start_with?('--seed=') }
srand(seed ? Integer(seed.split('=', 2).last) : 1)
sum = 0
if mode.start_with?('immutable_')
  source = {[:drop] => nil}
  size = mode.end_with?('16k') ? 16000 : 4000
  size.times { |i| source[i] = i }
  result = mode.include?('compact') ? source.compact : source.select { |key, value| !value.nil? }
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  count.times { sum += result[size - 1] }
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  raise 'derived entries changed' unless result.size == size && sum == (size - 1) * count
  STDERR.puts "lookup_seconds=#{elapsed}" if ENV['HASH_ENTRY_LOOKUP_TIME']
elsif mode == 'large_filter'
  source = {}
  2000.times { |i| source[[i]] = i }
  count.times do
    result = source.select { |key, value| value.even? }
    raise 'large filter changed' unless result.size == 1000 && result[[1998]] == 1998
    sum += result.size
  end
else
  count.times do |i|
    key = mode.start_with?('symbol_') ? :key : [i]
    source = {key => i, :drop => nil}
    result = case mode
             when 'symbol_filter', 'mutable_filter'
               source.select { |k, value| !value.nil? }
             when 'mutable_keep'
               source.keep_if { |k, value| !value.nil? }
             when 'mutable_tv'
               source.transform_values! { |value| value.nil? ? 0 : value }
             when 'symbol_merge', 'mutable_merge'
               source.merge(:extra => i)
             when 'mutable_update'
               source.merge!({[i + 1] => i})
             else
               raise ArgumentError, mode
             end
    raise 'transformation changed' unless result[key] == i
    sum += result[key]
  end
end
GC.start
p [mode, count, sum]
