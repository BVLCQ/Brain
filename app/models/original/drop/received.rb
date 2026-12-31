# What a drop takes of the files his browser sent (P3-12d, Q-151 B): chosen in the system's window or dropped on the box. It
# answers what a Plan does, so the drop's steps are the same for both, and always as a copy: a browser gives the bytes, a
# name and a day, never the place, so there is nothing to move, no folder to walk and no link to see.
#
# Each file is where the server put it, under a name of the server's. The one he knows it by is a text anybody could have
# written, so it is made one plain name before anything asks about it, and it is all that is said of the file from there on.
class Original::Drop::Received
  # The longest name a system gives a file, in bytes.
  NAME_BYTES = 255
  # What would break a name into another line, or end it.
  BREAKS = /[\p{Cc}\u2028\u2029]/

  # A file as the server has it, with the name and the day his computer gave it.
  class Entry < DelegateClass(Original::Drop::Entry)
    attr_reader :name, :mtime

    def initialize(entry, name:, mtime:)
      super(entry)
      @name, @mtime = name, mtime
    end

    def source = name
    def origin = "enviado"
  end

  attr_reader :files, :withheld

  # `modified` has each file's day in the order of the files, in milliseconds since 1970, as a browser counts it.
  def initialize(sent, modified: [])
    limit sent
    @reach = Original::Drop::Reach.new
    days = modified.size == sent.size ? modified : []
    entries = sent.each_with_index.map { |file, at| entry_of(file, days[at]) }
    withheld, @files = entries.partition { withheld?(it) }
    @withheld = withheld.map(&:source)
  end

  # What only a path can be.
  def skipped = []
  def missing = []
  def unreadable = []
  def forked = []
  def empty = []
  def one_way = []
  def volumes = {}
  def hidden = 0

  private
    def limit(sent)
      if sent.empty?
        refuse :files_blank
      elsif sent.size > Original::Drop::Plan::MAX_FILES
        refuse :too_many_files, max: Original::Drop::Plan::MAX_FILES
      elsif sent.sum(&:size) > Original::Drop::Plan::MAX_BYTES
        refuse :too_many_bytes, max: Original::Drop::Plan::MAX_BYTES / 1.gigabyte
      end
    end

    def entry_of(file, day)
      Entry.new(Original::Drop::Entry.of(file.path, File.lstat(file.path)), name: plain_name(file.original_filename), mtime: day_of(day))
    end

    # Its last part, whatever folders came before it, on one line and no longer than a system allows, with its extension kept.
    def plain_name(given)
      name = given.to_s.scrub("").split(%r{[/\\]}).last.to_s.gsub(BREAKS, "")
      extension = File.extname(name).then { it.bytesize > Original::Browsable::EXTENSION_BYTES ? "" : it }
      base = name.delete_suffix(extension).byteslice(0, NAME_BYTES - extension.bytesize).scrub("")

      "#{base}#{extension}".presence || "original"
    end

    # The day of the file on his computer, as a path's is; the day it came when the browser says none, or one still to come.
    def day_of(milliseconds)
      now = Current.time
      given = Integer(milliseconds.to_s, 10, exception: false)

      given&.between?(1, (now.to_f * 1_000).to_i) ? Time.zone.at(given / 1_000r) : now
    end

    # The names and first bytes that a path is refused for. The places are not asked: nobody knows them.
    def withheld?(entry)
      @reach.sent_reason(entry.name).present? || @reach.secret_bytes?(entry.name, File.binread(entry.path, Original::Drop::Reach::HEAD).to_s)
    end

    def refuse(key, **details)
      raise Original.refusal(:captured, key, field: :files, **details)
    end
end
