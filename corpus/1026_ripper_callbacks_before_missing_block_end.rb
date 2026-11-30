# Missing block terminators still expose the accepted call prefix to Ripper.
require "ripper"
class PrefixCommands1026 < Ripper::SexpBuilder
  attr_reader :commands, :before_error
  def initialize(source)
    super(source)
    @commands = []
    @before_error = nil
  end
  def on_command(name, arguments)
    @commands << name[1]
    super
  end
  def on_fcall(name)
    @commands << [:fcall, name[1]]
    super
  end
  def on_command_call(receiver, operator, name, arguments)
    @commands << name[1]
    super
  end
  def on_parse_error(message)
    @before_error ||= @commands.dup
    super
  end
end
class OpaqueCommands1026 < PrefixCommands1026
  def on_command(name, arguments)
    super
    Object.new
  end
end
sources1026 = [
  "render layout: 'messages/layout' do\n",
  "before 1; render layout: 'x' do |value|\n",
  "_buf.safe_append=(render layout: 'messages/layout' do );",
  "render layout: 'x' do\n inner 1\n",
  "outer 1 do\n inner 2 do\n",
  "target.render layout: 'x' do\n",
  "render(layout: 'x') do\n",
  "render layout: 'x' do; end",
  "before 1; render layout: 'x' do; end; after 2",
  "x = ) ; after 2"
]
[PrefixCommands1026, OpaqueCommands1026].each do |type|
  sources1026.each_with_index do |source, index|
    parser = type.new(source)
    parser.parse
    p [type.name, index, parser.error?, parser.before_error || parser.commands]
  end
end
