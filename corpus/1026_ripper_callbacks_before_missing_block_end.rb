# Missing block terminators still expose the accepted call prefix to Ripper.
require "ripper"
class PrefixCommands1026 < Ripper::SexpBuilder
  attr_reader :commands, :before_error, :header_errors
  def initialize(source)
    super(source)
    @commands = []
    @header_errors = []
    @before_error = nil
  end
  def on_command(name, arguments)
    @commands << name[1]
    @header_errors << error?
    super
  end
  def on_fcall(name)
    @commands << [:fcall, name[1]]
    @header_errors << error?
    super
  end
  def on_command_call(receiver, operator, name, arguments)
    @commands << name[1]
    @header_errors << error?
    super
  end
  def on_call(receiver, operator, name)
    @commands << [:call, name[1]]
    @header_errors << error?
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
  "render do\n",
  "target.render do\n",
  "target.render() do\n",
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
    p [type.name, index, parser.error?, parser.before_error || parser.commands, parser.header_errors]
  end
end

# A callback cannot re-enter its active parser, and rescuing that error does
# not clear the outer parser's active state before a second attempted entry.
class ReenterPrefix1026 < Ripper::SexpBuilder
  attr_reader :reentries
  def initialize(source)
    super(source)
    @reentries = []
    @testing_reentry = false
  end
  def on_command(*arguments)
    return super if @testing_reentry
    @testing_reentry = true
    begin
      2.times do
        begin
          parse
          @reentries << :entered
        rescue ArgumentError => error
          @reentries << error.message
        end
      end
    ensure
      @testing_reentry = false
    end
    super
  end
end
["render 1 do\n", "render 1"].each do |source|
  parser = ReenterPrefix1026.new(source)
  parser.parse
  p parser.reentries
end

# Prism2 removed MissingNode from its Ruby node classes. An incomplete call
# header with no missing child must still work with that public class absent.
require "prism"
missing1026 = Prism.const_get(:MissingNode) if Prism.const_defined?(:MissingNode, false)
begin
  Prism.send(:remove_const, :MissingNode) if missing1026
  parser = PrefixCommands1026.new("render layout: 'messages/layout' do\n")
  parser.parse
  p [:without_missing_class, parser.error?, parser.before_error, parser.header_errors]
ensure
  Prism.const_set(:MissingNode, missing1026) if missing1026
end

# Ripper rejects a command-with-block argument before a later render.
# Parenthesizing the inner arguments makes the later callback accepted.
["outer 1 do; wrapper(inner 1 do; end) do\nend; render 'phantom'",
 "outer 1 do; wrapper(inner(1) do; end) do\nend; render 'phantom'"].each do |source|
  parser = PrefixCommands1026.new(source)
  parser.parse
  p [:rejected_argument_suffix, parser.commands.select { |name| name == "render" }]
end
