require 'psych'

class ScannerLookaheadEvents < Psych::Handler
  attr_reader :events

  def initialize
    @events = []
  end

  def event_location(*location)
    @location = location
  end

  Psych::Handler::EVENTS.each do |event|
    define_method(event) { |*args| @events << [event, args, @location] }
  end
end

sources = [
  ['spaces', "first: 1\nsecond: 2\n"],
  ['comments', "# heading\na: 1 # comment\nb:\t[2, 3] # end\n"],
  ['crlf', "---\r\na: 1\r\nb: 2\r\n...\r\n"],
  ['properties', "a: &row\n  b: 1\nc: *row\n"],
  ['tagged_mapping', "--- &row !!map\na: 1\nb: 2\n"],
  ['tagged_sequence', "a: &rows !!seq\n- 1\n- 2\nb: *rows\n"],
  ['explicit_keys', "? [one, two]\n: three\n? {four: five}\n: six\n"],
  ['flow_keys', "[{one: two}: three, [four, five]: six]\n"],
  ['quoted', "a: 'one''two'\nb: \"three\\nfour\"\n"],
  ['unicode', "# 雪\n鍵: [雪, {値: ☃}]\n"],
  ['window', '#' + 'x' * 65529 + "\n鍵: [雪, {値: 3}] # 終\n"],
  ['documents', "---\na: 1\n...\n# gap\n---\nb: 2\n"]
]

handler = ScannerLookaheadEvents.new
parser = Psych::Parser.new(handler)
sources.each do |label, source|
  handler.events.clear
  parser.parse(source)
  p [label, handler.events]
end

["\tbad", "a:\n \tbad"].each do |source|
  begin
    parser.parse(source)
  rescue Psych::SyntaxError => error
    p [:indentation_error, error.class, error.line, error.column]
  end
end

yaml = (0...128).map { |i| "fixture_no_#{i}:\n  id: #{i}\n  book2_id: #{i * i}\n" }.join
value = Psych.unsafe_load(yaml)
p [:citations, value.size, value['fixture_no_0'], value['fixture_no_127']]
