# Common named-visibility control; native alias cases are semantic changes.
count = (ARGV[0] || 2000).to_i
srand(1)
class VisibilityBench1165
  def visible1165 = 1
end
count.times do
  VisibilityBench1165.send(:private, :visible1165)
  VisibilityBench1165.send(:public, :visible1165)
end
p [count, VisibilityBench1165.new.visible1165]
