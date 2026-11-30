# Named visibility inside a conditional takes the statement dispatch path.
# Native aliases are stored outside the Ruby-defined method table.
def observe1165(label)
  print label, ': '
  p yield
rescue StandardError => error
  p [error.class.name, error.respond_to?(:name) ? error.name : nil]
end

class NativeAlias1165
  if RUBY_ENGINE != 'jruby'
    alias_method :block_given!, :block_given?
    private :block_given!
    alias_method :raise!, :raise
    private :raise!
    alias_method :class!, :class
    protected :class!
    public :class!
  end
  def block_test = block_given!
  def raise_test = raise!(ArgumentError, 'native alias')
end
observe1165(:conditional_aliases) do
  item = NativeAlias1165.new
  [item.block_test, item.block_test {}, item.class! == NativeAlias1165,
   NativeAlias1165.private_instance_methods(false).include?(:block_given!)]
end
observe1165(:private_call) { NativeAlias1165.new.block_given! }
observe1165(:raise_alias) { NativeAlias1165.new.raise_test }

class NativeAliasChild1165 < NativeAlias1165
  if true
    public(:block_given!)
    protected(:class!)
  end
end
observe1165(:inherited_aliases) do
  [NativeAliasChild1165.new.block_given!,
   NativeAliasChild1165.public_instance_methods(false).include?(:block_given!),
   NativeAliasChild1165.protected_instance_methods(false).include?(:class!)]
end

module AliasModule1165
  alias_method :string!, :to_s
end
class IncludedAlias1165
  include AliasModule1165
  if true
    private :string!
  end
end
observe1165(:included_alias) { IncludedAlias1165.private_instance_methods(false).include?(:string!) }

class ClassAlias1165
  class << self
    alias_method :new!, :new
  end
  private_class_method :new!
  public_class_method :new!
end
observe1165(:singleton_alias) { ClassAlias1165.new!.class == ClassAlias1165 }

class UndefAlias1165 < NativeAlias1165
  undef_method :block_given!
end
observe1165(:undefined_alias) { UndefAlias1165.send(:public, :block_given!) }
class RemovedAlias1165
  alias_method :removed!, :class
  remove_method :removed!
end
observe1165(:removed_alias) { RemovedAlias1165.send(:private, :removed!) }
class UnrelatedAlias1165; end
observe1165(:unrelated_alias) { UnrelatedAlias1165.send(:private, :class!) }

class OverrideVisibility1165
  def self.private(*names) = [:override, names]
end
observe1165(:visibility_override) do
  OverrideVisibility1165.class_eval do
    if true
      private :does_not_exist
    end
  end
end

require 'ostruct'
observe1165(:ostruct_load) do
  item = OpenStruct.new(answer: 42)
  [item.answer, item.to_h, item.respond_to?(:block_given!, true)]
end
