# Reading again and collecting must not invalidate bytes returned by a prior read.
require 'tmpdir'
def pipe_bytes1027(bytes)
  reader, writer = IO.pipe
  writer.write(bytes)
  writer.close
  File.binread("/dev/fd/#{reader.fileno}")
ensure
  reader&.close
  writer&.close unless writer&.closed?
end
Dir.mktmpdir do |dir|
  path = File.join(dir, 'payload')
  expected = (0..255).to_a.pack('C*') * 8
  File.binwrite(path, expected * 40)
  full = pipe_bytes1027(expected)
  limited = File.binread(path, 65537, 3)
  zero = File.binread('/dev/zero', 65537)
  6.times do |index|
    pipe_bytes1027(('a'.ord + index).chr * 2048)
    File.binread(path, 65537, index)
    File.read('/dev/zero', 65537)
    GC.start
  end
  p [full == expected, full.encoding]
  p [limited == (expected * 40).byteslice(3, 65537), limited.encoding]
  p [zero == "\0" * 65537, zero.encoding]
end
