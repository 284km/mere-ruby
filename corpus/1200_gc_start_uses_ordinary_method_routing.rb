# The small native GC entry must retain ordinary Ruby method routing.
module EarlyGCRefinement1200
  refine GC.singleton_class do
    def start
      :early_refined
    end
  end
end
module EarlyGCRefinementCaller1200
  using EarlyGCRefinement1200
  def self.call
    GC.start
  end
end
p EarlyGCRefinementCaller1200.call
events = []
trace = TracePoint.new(:c_call, :c_return) do |event|
  events << event.event if event.method_id == :start && event.self.equal?(GC)
end
trace.enable { GC.start }
p [:trace, events]
class << GC
  alias_method :saved_start1200, :start
  def start(*args, **kwargs, &block)
    [:override, args, kwargs, block.call]
  end
end
p GC.start(7, requested: true) { :block }
class << GC
  private :start
end
begin
  GC.start
rescue NoMethodError
  p :private_rejected
end
p [:private_send, GC.send(:start, 9, requested: false) { :sent }]
class << GC
  public :start
  undef_method :start
end
begin
  GC.start
rescue NoMethodError
  p :undef_rejected
end
class << GC
  alias_method :start, :saved_start1200
  remove_method :saved_start1200
end
p [:native_alias_restored, GC.start]
GC.singleton_class.prepend(Module.new do
  def start
    :prepended
  end
end)
p GC.start
module GCRefinement1200
  refine GC.singleton_class do
    def start
      :refined
    end
  end
end
using GCRefinement1200
p GC.start
