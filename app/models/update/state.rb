# What the last check found, kept as a file beside the job (`<data>/update/state.json`): when it looked, the version it
# found and where its package is, or why it could not look. A file, not a row: the update restores the databases, and the
# answer has to survive that.
class Update::State
  attr_reader :path

  def initialize(path)
    @path = path
  end

  def read
    JSON.parse(path.read)
  rescue SystemCallError, JSON::ParserError
    {}
  end

  def write(content)
    path.dirname.mkpath
    draft = path.sub_ext(".#{SecureRandom.hex(4)}.partial")
    File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write(JSON.generate(content)) }
    File.rename(draft, path)
  end

  def checked_at = time_of("checked_at")

  # When the feed last answered, with what could be read or not; nil when the last look did not reach it.
  def answered_at
    case error
    when nil then checked_at
    when "unreadable" then time_of("attempted_at")
    end
  end

  # The version waiting, if the last check found one newer than the one installed (it may have been applied since).
  def available
    found = read["available"]
    found if found && Update.newer?(found["version"])
  end

  # The key of `update.errors` for why the last check failed, or nil.
  def error
    read["error"]
  end

  def news
    Array(read["news"])
  end

  private
    def time_of(key)
      read[key]&.then { Time.iso8601(it) }
    rescue ArgumentError
      nil
    end
end
