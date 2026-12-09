# An ensure may collect while a return, break or throw carries a value.
# Clearing a consumed flow must preserve values still travelling to a caller.
class Payload1166
  attr_reader :text
  def initialize(text) = (@text = text)
end

def collect_while_unwinding1166
  yield
ensure
  GC.start
end

def returning1166
  collect_while_unwinding1166 do
    return [Payload1166.new('return'), 'payload' * 50]
  end
end

def throwing1166
  catch(:done1166) do
    collect_while_unwinding1166 do
      throw :done1166, [Payload1166.new('throw'), 'payload' * 50]
    end
  end
end

def breaking1166
  collect_while_unwinding1166 do
    break [Payload1166.new('break'), 'payload' * 50]
  end
end

[:returning1166, :throwing1166, :breaking1166].each do |name|
  value = send(name)
  GC.start
  p [value[0].text, value[1].size]
end
