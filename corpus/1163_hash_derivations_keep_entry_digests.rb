seed = ARGV.find { |arg| arg.start_with?('--seed=') }
srand(seed ? Integer(seed.split('=', 2).last) : 1)
# Ruby AR tables retain only an eight-bit hint. A changed key can hit by
# chance even with srand fixed; promote to ST before mutations, as in 1139.
# Deleting the padding keeps ST storage without affecting printed entries.
def stable_hash1163(hash)
  pads = 9.times.map { |i| "__entry_digest_pad_#{i}".to_sym }
  pads.each { |key| hash[key] = 0 }
  pads.each { |key| hash.delete(key) }
  hash
end
def mutable_hash
  key = [:before]
  hash = stable_hash1163({key => 1, :remove => nil})
  key[0] = :after
  [key, hash]
end
def show_hash(label, key, hash)
  p [label, hash.to_a, hash[key], hash.key?(key), hash.size]
end
[:delete_if, :reject!, :select!, :keep_if].each do |method|
  key, hash = mutable_hash
  if method == :delete_if || method == :reject!
    hash.public_send(method) { |k, v| k == :remove }
  else
    hash.public_send(method) { |k, v| k != :remove }
  end
  show_hash(method, key, hash)
end
key, hash = mutable_hash
hash.compact!
show_hash(:compact!, key, hash)
key, hash = mutable_hash
show_hash(:merge, key, hash.merge(:fresh => 2))
show_hash(:merge_empty, key, hash.merge({}))
key, hash = mutable_hash
hash.merge!(:fresh => 2)
show_hash(:merge_bang_receiver, key, hash)
key, hash = mutable_hash
show_hash(:merge_bang_source, key, {}.merge!(hash))
key, hash = mutable_hash
p [:values_at, hash.values_at(key, :remove, :absent)]
key, hash = mutable_hash
hash.transform_values! { |v| v.nil? ? 0 : v + 10 }
show_hash(:transform_values!, key, hash)
key, hash = mutable_hash
show_hash(:select, key, hash.select { |k, v| k != :remove })
key, hash = mutable_hash
show_hash(:select_all, key, hash.select { true })

key = [:before]
hash = stable_hash1163({key => :old})
key[0] = :middle
hash[key] = :new
key[0] = :after
hash.delete_if { false }
show_hash(:historical_entries, key, hash)

key = [:before]
hash = {}.compare_by_identity
hash[key] = 1
key[0] = :after
hash.delete_if { false }
show_hash(:identity_control, key, hash)

[:reject, :filter, :compact, :transform_values].each do |method|
  key, hash = mutable_hash
  result = case method
           when :reject then hash.reject { |k, v| k == :remove }
           when :filter then hash.filter { |k, v| k != :remove }
           when :compact then hash.compact
           else hash.transform_values { |v| v.nil? ? 0 : v + 10 }
           end
  show_hash(method, key, result)
end

# Identical key objects and values still identify different stored entries.
# Selection must follow the original position, not search for the first key.
key = [:before]
hash = stable_hash1163({key => :same})
key[0] = :middle
hash[key] = :same
[1, 2].each do |which|
  position = 0
  result = hash.select { position += 1; position == which }
  show_hash([:historical_selection, which], key, result)
end

key = [:before]
hash = stable_hash1163({key => 1, :tail => 2})
result = hash.select do |k, value|
  key[0] = :after
  GC.start
  true
end
show_hash(:key_changed_inside_select, key, result)
key, hash = mutable_hash
hash.transform_values! { |v| GC.start; v }
show_hash(:collected_transform, key, hash)

# An incoming mutable key gets a new stored digest when it is inserted.
key = [:before]
hash = stable_hash1163({:tail => 0})
hash.merge!({key => :inserted})
key[0] = :after
show_hash(:mutation_after_update, key, hash)
key, hash = mutable_hash
calls = 0
result = hash.merge({key => 3}) { |k, old, new_value| calls += 1; :conflict }
show_hash(:block_merge_stale_receiver, key, result)
p [:merge_conflict_calls, calls]

key, hash = mutable_hash
begin
  hash.merge!(hash)
rescue => error
  p [:update_self, error.class.name, error.message]
end

class HistoricalDefaultHash < Hash
  def [](key) = raise('values_at called [] override')
  def default(key) = [:missing, key]
end
key = [:before]
hash = stable_hash1163(HistoricalDefaultHash.new)
hash[key] = 1
key[0] = :after
p [:default_override, hash.values_at(key, :absent)]
p [:retained_values_at, Hash.instance_method(:values_at).bind(hash).call(key)]

class HistoricalStringKey < String; end
key = HistoricalStringKey.new('before')
hash = stable_hash1163({key => :value})
p [:string_key_identity, hash.keys.first.equal?(key)]
key.replace('after')
result = hash.select { true }
key.freeze
result[:second] = 2
p [:frozen_string_key, result[key], result.to_a]

# Immutable keys in a hash with mutable-key metadata have no mutable bucket.
mixed = {[:mutable] => :array, 'SOEXT' => :extension, :symbol => :value}
p [:mixed_values_at, mixed.values_at('SOEXT', :symbol, [:mutable], 'absent')]
require 'rbconfig'
p [:rbconfig_suffix, RbConfig::CONFIG.values_at('SOEXT', 'DLEXT')]

# Keep genuine singleton source coverage without process-random AR misses:
# restore the original key before querying its original saved digest.
[:select, :reject, :compact, :transform_values, :merge].each do |method|
  key = [:before]
  source = {key => 1}
  key[0] = :after
  result = case method
           when :select then source.select { GC.start; true }
           when :reject then source.reject { GC.start; false }
           when :compact then source.compact
           when :transform_values then source.transform_values { |value| GC.start; value + 1 }
           else source.merge({})
           end
  key[0] = :before
  p [:small_restored_key, method, result[key], result.key?(key), result.size]
end

# Removing the last mutable entry still leaves a useful ordinary index.
source = {[:drop] => nil}
64.times { |i| source[i] = i }
[:select, :compact].each do |method|
  result = method == :select ? source.select { |key, value| !value.nil? } : source.compact
  sum = 0
  200.times { sum += result[63] }
  p [:immutable_result, method, result.size, sum]
end

[:delete_if, :reject!, :select!, :keep_if, :compact!, :transform_values!].each do |method|
  key = [:before]
  source = {key => 1}
  key[0] = :after
  case method
  when :delete_if, :reject! then source.public_send(method) { GC.start; false }
  when :select!, :keep_if then source.public_send(method) { GC.start; true }
  when :compact! then source.compact!
  else source.transform_values! { |value| GC.start; value + 1 }
  end
  key[0] = :before
  p [:small_mutator_restored, method, source[key], source.key?(key), source.size]
end
