seed = ARGV.find { |arg| arg.start_with?('--seed=') }
srand(seed ? Integer(seed.split('=', 2).last) : 1)
class JoinStringHash < Hash
  def to_str = 'STR'
end
class JoinArrayHash < Hash
  def to_ary = ['x', 'y']
end
class JoinBothHash < Hash
  def to_str = 'STR'
  def to_ary = raise('to_ary after String conversion')
end
class JoinNilHash < Hash
  def to_str = nil
  def to_ary = ['x', 'y']
end
class JoinWrongStringHash < Hash
  def to_str = 1
  def to_ary = ['ignored']
end
class JoinWrongArrayHash < Hash
  def to_ary = 1
end
class JoinRecursiveHash < Hash
  def to_ary = [self]
end
[JoinStringHash, JoinArrayHash, JoinBothHash, JoinNilHash,
 JoinWrongStringHash, JoinWrongArrayHash, JoinRecursiveHash].each do |klass|
  begin
    p [klass.name, ['before', klass.new, 'after'].join('-')]
  rescue => error
    p [klass.name, error.class.name, error.message]
  end
end
class JoinCountingHash < Hash
  attr_reader :calls
  def initialize = @calls = []
  def to_str
    @calls << :to_str
    nil
  end
  def to_ary
    @calls << :to_ary
    ['a', 'b']
  end
end
value = JoinCountingHash.new
p [[value].join('|'), value.calls]

class JoinPrivateHash < Hash
  private
  def to_str = 'private'
end
class JoinRefusingHash < Hash
  def respond_to?(*args) = false
  def to_str = 'ignored'
end
class JoinMissingHash < Hash
  def respond_to_missing?(name, include_private = false) = name == :to_str || super
  def method_missing(name, *args)
    return 'missing' if name == :to_str
    super
  end
end
[JoinPrivateHash.new, JoinRefusingHash.new, JoinMissingHash.new].each { |h| p [h.class.name, [h].join] }
h = {}
def h.to_ary = ['singleton', 'array']
p [h].join(':')
p [[:a, JoinStringHash.new], JoinArrayHash.new].join('-')
p [JoinStringHash.new, 'é'].join.encoding

class JoinAliasHash < Hash
  alias to_ary to_a
end
p [JoinAliasHash[a: 1]].join('-')
p [{}].join
class Hash
  def to_str = 'global-string'
end
p [{}].join
class Hash
  remove_method :to_str
end
p [{}].join
class JoinChangingHash < Hash
  def to_s
    Hash.class_eval { def to_str = 'after-callback' }
    'first'
  end
end
p [JoinChangingHash.new, {}].join('|')
class Hash
  remove_method :to_str
end
p [{}].join

class JoinAllClaimsHash < Hash
  def respond_to?(*args) = true
end
class JoinOnlyMissingHash < Hash
  def method_missing(name, *args)
    return 'only-missing' if name == :to_str
    super
  end
end
class JoinDecliningMissingHash < Hash
  def method_missing(name, *args) = super
end
[JoinAllClaimsHash.new, JoinOnlyMissingHash.new, JoinDecliningMissingHash.new].each { |h| p [h.class.name, [h].join] }
class JoinWrongBooleanHash < Hash
  def to_str = false
end
bad = {}
def bad.to_str = 1
bad_subclass = JoinWrongBooleanHash.new
def bad_subclass.to_ary = 1
bad_array = {}
def bad_array.to_ary = 1
[bad, bad_subclass, bad_array].each do |h|
  begin
    p [h].join
  rescue => e
    p [e.class.name, e.message]
  end
end
class JoinWrongReturnedSubclass < Hash
  def to_str = JoinStringHash.new
end
begin
  [JoinWrongReturnedSubclass.new].join
rescue => e
  p [e.class.name, e.message]
end
