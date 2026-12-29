require "openssl"
require "zlib"

# A pack of git's, read whole in memory (https://git-scm.com/docs/pack-format): its objects, each by the digest of its own content, which
# is how a commit names its tree, and a tree its files. It is a stranger's, so what it may cost is counted as it grows: how many objects,
# how large each one, and all of them together, written out whole.
class Extension::Commit::Pack
  class Unreadable < StandardError; end
  class TooLarge < StandardError; end
  class Overdue < StandardError; end

  FILE, FOLDER, LINK = "100644", "40000", "120000"
  KINDS = { 1 => "commit", 2 => "tree", 3 => "blob", 4 => "tag" }.freeze
  # An object written as what changes in another: one that came before in the pack, or one named by its digest.
  FROM_OFFSET, FROM_NAME = 6, 7

  MAX_OBJECTS = 50_000
  # A larger one is read past and not kept: no file of a package, nor a tree that leads to one, is that large.
  MAX_OBJECT = 2.megabytes
  MAX_WHOLE = 128.megabytes
  SLICE = 4.kilobytes
  # How far a size written byte by byte may go: past it, it is no size but a way to keep Brain counting.
  WIDEST = 42
  DIGEST = 20
  # The longest name a file or a folder has on a disk.
  LONGEST_NAME = 255
  # What it begins with: the word, the version and how many objects.
  HEADER = 12

  # `deadline` is by the monotonic clock, and holds the opening of the objects and the reading of the trees too.
  def initialize(bytes, deadline: nil)
    @bytes, @whole, @deadline = bytes.b, 0, deadline
    raise Unreadable, "not a pack" if @bytes.bytesize < HEADER + DIGEST

    @at_offset, @by_name = {}, {}
    magic, version, count = @bytes.unpack("a4NN")
    raise Unreadable, "not a pack" unless magic == "PACK" && version == 2 && sha1(@bytes.byteslice(0...-DIGEST)) == @bytes.byteslice(-DIGEST..).unpack1("H*")
    raise TooLarge, "more than #{MAX_OBJECTS} objects" if count > MAX_OBJECTS

    @at = HEADER
    count.times { read_object }
  rescue Zlib::Error
    raise Unreadable, "an object that does not open"
  end

  # The digest of the tree a commit is of.
  def tree_of(commit) = content("commit", commit)[/\Atree (\h{40})\n/, 1] || raise(Unreadable, "a commit with no tree")

  # Each [ mode, name, digest ] of a tree, one at a time: a tree of the largest size has some ninety thousand, and who asks may want one.
  def entries(tree)
    return enum_for(:entries, tree) unless block_given?

    content, at = content("tree", tree), 0
    while at < content.bytesize
      keep_time
      finish = content.index("\0".b, at) || raise(Unreadable, "a tree cut short")
      raise Unreadable, "a name longer than any" if finish - at > FILE.bytesize + 1 + LONGEST_NAME

      mode, name = content.byteslice(at, finish - at).split(" ", 2)
      raise Unreadable, "a name longer than any" if name.to_s.bytesize > LONGEST_NAME

      digest = content.byteslice(finish + 1, DIGEST)
      raise Unreadable, "a tree cut short" unless name && digest&.bytesize == DIGEST

      yield mode, name, digest.unpack1("H*")
      at = finish + 1 + DIGEST
    end
  end

  # A file's bytes, or nil when it was too large to be sent.
  def blob(digest) = @by_name.dig([ "blob", digest ])

  private
    def content(kind, digest) = @by_name[[ kind, digest ]] || raise(Unreadable, "no such #{kind}")

    def keep_time
      raise Overdue, "still reading past the deadline" if @deadline && Process.clock_gettime(Process::CLOCK_MONOTONIC) > @deadline
    end

    def read_object
      keep_time
      start = @at
      byte = next_byte
      type, size, shift = (byte >> 4) & 7, byte & 15, 4
      while byte > 127
        byte = next_byte
        size |= (byte & 127) << shift
        shift = wider(shift)
      end

      kind, base = KINDS[type], nil
      kind, base = base_of(type, start) if kind.nil?
      text = open_up(size)
      text = changed(base, text) if [ FROM_OFFSET, FROM_NAME ].include?(type)
      keep(start, kind, text)
    end

    def keep(start, kind, text)
      @at_offset[start] = [ kind, text ]
      @by_name[[ kind, sha1("#{kind} #{text.bytesize}\0".b << text) ]] = text if text
    end

    def base_of(type, start)
      case type
      when FROM_OFFSET then @at_offset[start - back]
      when FROM_NAME then named(taken(DIGEST).unpack1("H*"))
      end || raise(Unreadable, "an object of another that did not come")
    end

    def named(digest) = KINDS.each_value.filter_map { |kind| @by_name[[ kind, digest ]]&.then { [ kind, it ] } }.first

    def back
      byte = next_byte
      far, shift = byte & 127, 0
      while byte > 127
        byte = next_byte
        far = ((far + 1) << 7) | (byte & 127)
        shift = wider(shift)
      end
      far
    end

    # The object's own bytes, `size` of them, or nil past what is kept.
    def open_up(size)
      count(size)
      opened, written, kept = Zlib::Inflate.new, 0, (+"".b if size <= MAX_OBJECT)
      from = @at
      until opened.finished?
        opened.inflate(taken_up_to(SLICE)) do |piece|
          written += piece.bytesize
          raise Unreadable, "an object larger than it says" if written > size
          kept << piece if kept
        end
      end
      raise Unreadable, "an object smaller than it says" unless written == size

      @at = from + opened.total_in
      kept
    ensure
      opened&.close
    end

    # `base` with the changes written in `delta`: pieces of the base, and bytes of its own.
    def changed(base, delta)
      return if base.nil? || delta.nil?

      from, size, at = *lengths(delta)
      raise Unreadable, "a change of another object" unless from == base.bytesize
      count(size)
      return if size > MAX_OBJECT

      text = +"".b
      while at < delta.bytesize
        order = delta.getbyte(at)
        at += 1
        if order > 127
          place = length = 0
          7.times do |bit|
            next unless order[bit] == 1

            value = delta.getbyte(at) || raise(Unreadable, "a change cut short")
            at += 1
            bit < 4 ? place |= value << (8 * bit) : length |= value << (8 * (bit - 4))
          end
          length = 0x10000 if length.zero?
          text << piece(base, place, length)
        else
          text << piece(delta, at, order)
          at += order
        end
        raise Unreadable, "a change larger than it says" if order.zero? || text.bytesize > size
      end
      text.bytesize == size ? text : raise(Unreadable, "a change smaller than it says")
    end

    def piece(bytes, at, length)
      bytes.byteslice(at, length).then { it&.bytesize == length ? it : raise(Unreadable, "a change that goes past the end") }
    end

    # The two sizes a change begins with, and where it goes on.
    def lengths(delta)
      at = 0
      sizes = Array.new(2) do
        size = shift = 0
        loop do
          byte = delta.getbyte(at) || raise(Unreadable, "a change cut short")
          at += 1
          size |= (byte & 127) << shift
          shift = wider(shift)
          break size if byte < 128
        end
      end
      [ *sizes, at ]
    end

    def wider(shift) = shift < WIDEST ? shift + 7 : raise(Unreadable, "a size with no end")

    def count(size)
      @whole += size
      raise TooLarge, "more than #{MAX_WHOLE} bytes in all" if @whole > MAX_WHOLE
    end

    def next_byte = taken(1).getbyte(0)

    def taken(length)
      raise Unreadable, "a pack cut short" if @at + length > @bytes.bytesize - DIGEST

      @bytes.byteslice(@at, length).tap { @at += length }
    end

    def taken_up_to(length)
      taken([ length, @bytes.bytesize - DIGEST - @at ].min.clamp(1..))
    end

    # Git's own names for its objects: they say which is which, and what holds a package to what was admitted is its SHA-256.
    def sha1(bytes) = OpenSSL::Digest.hexdigest("SHA1", bytes)
end
