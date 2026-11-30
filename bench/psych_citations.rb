# frozen_string_literal: true
# Rails activerecord/test/fixtures/citations.yml, unchanged at commit
# 3f290b759c8e2ffe7c257951b1255740751355e4 (65,536 rows).
# Prepare outside a measured process, using the clean reference Ruby:
#   ruby bench/psych_citations.rb prepare /tmp/citations.yml 65536 --seed=1
# Then measure each engine with MERE_RUBY_GC_TIGHT=1 and the same --seed:
#   mere-ruby bench/psych_citations.rb unsafe_load /tmp/citations.yml 65536 --seed=1
# unsafe_load_seconds excludes validation; process instructions/RSS include it.
require 'psych'
mode = ARGV.fetch(0)
input = ARGV.fetch(1)
count = Integer(ARGV.fetch(2, '65536'))
seed = ARGV.find { |arg| arg.start_with?('--seed=') }
srand(seed ? Integer(seed.split('=', 2).last) : 1)
raise ArgumentError, 'row count must be positive' unless count > 0
if mode == 'prepare'
  require 'erb'
  template = File.binread(File.join(__dir__, 'fixtures/citations.yml.erb'))
  raise 'fixture template changed' unless template.scan('65536.times').size == 1
  template = template.sub('65536.times', "#{count}.times") if count != 65536
  File.binwrite(input, ERB.new(template).result)
  exit
end
source = File.binread(input)
def check_citation_rows(value, count)
  raise 'row count changed' unless value.size == count
  id_sum = book_sum = 0
  value.each_value { |row| id_sum += row['id']; book_sum += row['book2_id'] }
  raise 'id checksum changed' unless id_sum == count * (count - 1) / 2
  raise 'book checksum changed' unless book_sum == count * (count - 1) * (2 * count - 1) / 6
  [id_sum, book_sum]
end
started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
STDERR.puts 'PSYCH_DIAGNOSTIC_BEGIN' if ENV['PSYCH_DIAGNOSTIC_SAMPLE']
if mode == 'parse'
  tree = Psych.parse(source)
  raise 'mapping rows changed' unless tree.children.first.children.size == count * 2
  p [mode, count]
elsif mode == 'split'
  tree = Psych.parse(source)
  parsed = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  value = tree.to_ruby
  visited = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  raise 'row count changed' unless value.size == count
  raise 'first row changed' unless value['fixture_no_0'] == {'id' => 0, 'book2_id' => 0}
  last = count - 1
  raise 'last row changed' unless value["fixture_no_#{last}"] == {'id' => last, 'book2_id' => last * last}
  checksum = check_citation_rows(value, count)
  STDERR.puts "parse_seconds=#{parsed - started} visit_seconds=#{visited - parsed}"
  p [mode, count, value['fixture_no_0'], value["fixture_no_#{last}"], checksum]
elsif mode == 'unsafe_load'
  value = Psych.unsafe_load(source)
  loaded = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  raise 'row count changed' unless value.size == count
  raise 'first row changed' unless value['fixture_no_0'] == {'id' => 0, 'book2_id' => 0}
  last = count - 1
  raise 'last row changed' unless value["fixture_no_#{last}"] == {'id' => last, 'book2_id' => last * last}
  checksum = check_citation_rows(value, count)
  STDERR.puts "unsafe_load_seconds=#{loaded - started}"
  p [mode, count, value['fixture_no_0'], value["fixture_no_#{last}"], checksum]
elsif mode == 'build'
  value = {}
  count.times { |i| value["fixture_no_#{i}"] = {'id' => i, 'book2_id' => i * i} }
  p [mode, count, value['fixture_no_0'], value["fixture_no_#{count - 1}"]]
elsif mode == 'scalar'
  scanner = Psych::ScalarScanner.new(Psych::ClassLoader.new)
  sum = 0
  count.times do |i|
    raise 'key scalar changed' unless scanner.tokenize("fixture_no_#{i}") == "fixture_no_#{i}"
    sum += scanner.tokenize(i.to_s)
    sum += scanner.tokenize((i*i).to_s)
  end
  p [mode, count, sum]
else
  raise ArgumentError, mode
end
STDERR.puts "elapsed_seconds=#{Process.clock_gettime(Process::CLOCK_MONOTONIC) - started}"
