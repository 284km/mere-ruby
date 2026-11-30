seed = ARGV.find { |arg| arg.start_with?('--seed=') }
srand(seed ? Integer(seed.split('=', 2).last) : 1)
[:missing, :nil, :hash, :proc, :receiver].each do |kind|
  [false, true].each do |explicit|
    calls = []
    options = {:undef => :replace}
    options[:replace] = '*' if explicit
    fallback = case kind
               when :nil then nil
               when :hash then Hash.new { |h, key| calls << key; 'H' }
               when :proc then ->(key) { calls << key; 'P' }
               when :receiver
                 Object.new.tap do |value|
                   value.define_singleton_method(:[]) { |key| calls << key; 'O' }
                 end
               end
    options[:fallback] = fallback unless kind == :missing
    result = "a\u20acb".encode('US-ASCII', **options)
    p [kind, explicit, result, calls]
  end
end
calls = []
result = "a\u20acb".encode('US-ASCII', fallback: ->(key) { calls << key; 'P' })
p [:fallback_without_replace, result, calls]

unused = ->(key) { raise 'fallback called in replacement mode' }
p [:unused_fallback, "\u20ac".encode('US-ASCII', undef: :replace, fallback: unused)]
['US-ASCII', 'ISO-8859-1'].each do |target|
  source = +"a\u20acb\u96eac"
  converted = source.encode(target, undef: :replace)
  p [target, converted, converted.encoding.name, source]
  p [target, source.encode!(target, undef: :replace, replace: '*'), source.encoding.name]
end
p [:binary, "a\xffb".b.encode('UTF-8', undef: :replace)]
p [:newline, "a\nb".encode('US-ASCII', crlf_newline: true)]
begin
  "\u20ac".encode('US-ASCII')
rescue Encoding::UndefinedConversionError => error
  p [:undefined, error.class.name, error.error_char]
end
source = "\u20ac" * 1000
32.times do
  raise 'replacement changed' unless source.encode('US-ASCII', undef: :replace) == '?' * 1000
end
GC.start
p [:repeated, source.bytesize]
