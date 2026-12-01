seed = ARGV.find { |arg| arg.start_with?('--seed=') }
srand(seed ? Integer(seed.split('=', 2).last) : 1)
p('abc'.gsub(/b/) { break 9 })
[:sub, :gsub, :sub!, :gsub!].each do |method|
  source = +'abc'
  result = source.public_send(method, /b/) { break 9 }
  p [method, result, source]
  source = +'abc'
  result = source.public_send(method, /./) { |match| break [:stop] if match == 'b'; match.upcase }
  p [method, result, source]
  source = +'abc'
  result = source.public_send(method, /b/) { next 9 }
  p [method, result, source]
  source = +'abc'
  result = source.public_send(method, /b/) { break }
  p [method, result, source]
end

[:sub, :gsub, :sub!, :gsub!].each do |method|
  source = +'abc'
  p [:lambda, method, source.public_send(method, /b/, &->(match) { break 9 }), source]
  source = +'abc'
  begin
    source.public_send(method, /b/) { raise 'replacement failed' }
  rescue => error
    p [:raise, method, error.class.name, error.message, source]
  end
end
p [:throw, catch(:finished) { 'abc'.gsub(/./) { throw :finished, :thrown } }]
result = 'abc'.gsub(/./) { /z/ =~ 'z'; break 9 }
p [:backref_after_break, result, $&]
result = 'abc'.gsub(/./) { /z/ =~ 'z'; 'x' }
p [:backref_after_completion, result, $&]
result = 'abc'.gsub(/./) { break [+'retained', {:value => +'alive'}] }
GC.start
p [:retained_break_value, result]
[:sub!, :gsub!].each do |method|
  begin
    'abc'.freeze.public_send(method, /b/) { break 9 }
  rescue => error
    p [:already_frozen, method, error.class.name]
  end
end
object = Object.new
def object.to_s = raise('break value converted')
begin
  result = 'abc'.gsub(/b/) { break object }
  p [:break_object, result.equal?(object)]
rescue => error
  p [:break_object, error.class.name, error.message]
end
def return_from_gsub
  'abc'.gsub(/./) { |match| return :returned if match == 'b'; match.upcase }
  :continued
end
p return_from_gsub
[:freeze, :modify].each do |operation|
  source = +'abc'
  begin
    result = source.gsub!(/b/) do
      operation == :freeze ? source.freeze : source.replace('changed')
      break :stopped
    end
    p [operation, result, source]
  rescue => error
    p [operation, error.class.name, error.message, source]
  end
end
