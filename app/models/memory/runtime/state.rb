# What the memory runtime keeps between runs, in a file of the data folder only the owner reads (0600): the loopback
# port the server listens on, the image it runs and the one before it (the way back of a rollback), the volumes of a memory
# started over, the names of those it left and the way back to them (#406), the local decider's port, what the server was created
# with, without a key (Memory::ServerSetup), and what the last watch found (Services::Watch), which Saúde reads without asking the
# machine again.
#
# It is the runtime's bookkeeping, not the owner's data, so it is a file and no row: nothing in it is a fact he would want
# in his history. It is written whole to a draft, synced, and renamed over the old one, so a crash leaves one or the
# other, never half (pitfall 11). A file that is missing or unreadable reads as empty, and the runtime starts again from
# its defaults.
class Memory::Runtime::State
  FILE_NAME = "memory-runtime.json"

  def initialize(directory)
    @path = Pathname(directory).join(FILE_NAME)
  end

  def port
    Integer(data["port"], exception: false)
  end

  def image
    data["image"].presence
  end

  def previous_image
    data["previous_image"].presence
  end

  # The pair of volumes the server writes to (Compose#volumes), or nil for the project's first ones.
  def volumes
    data["volumes"].to_s[Memory::Runtime::Compose::VOLUMES]
  end

  # The volumes of the memories before this one, by Docker's names: kept until he removes them.
  def left
    Array.wrap(data["left"]).grep(String)
  end

  # What was here before a memory was started over, until the new one is checked: `Memory::Runtime#go_back` puts it back.
  def former
    data["former"].is_a?(Hash) ? data["former"] : {}
  end

  # Brain's account of what this computer's server holds, while the memory is in another (Memory::OtherServer): `at` and `documents`.
  def aside
    data["aside"].is_a?(Hash) ? data["aside"] : {}
  end

  # The volumes of a try that did not hold, with the version that wrote them: the next try of that same version uses them again.
  def tried
    data["tried"].is_a?(Hash) ? data["tried"].slice("volumes", "image") : {}
  end

  # The loopback port the local decider listens on (Memory::Runtime::Mlx).
  def decider_port
    Integer(data["decider_port"], exception: false)
  end

  # What the server was created with (Memory::ServerSetup): one record, or the old and the new while a start did not end well.
  # Empty when nobody wrote it, or what is there is not a record.
  def made_with
    records = data["made_with"]
    records.is_a?(Array) && records.all? { record?(it) } ? records : []
  end

  def watch
    data["watch"].is_a?(Hash) ? data["watch"] : {}
  end

  def update(**changes)
    @data = data.merge(changes.stringify_keys).compact
    write
  end

  private
    def record?(record)
      record.is_a?(Hash) && record.values.all? { it.is_a?(Hash) && it["provider"].is_a?(String) && it["hosts"].is_a?(Array) }
    end

    def data
      @data ||= begin
        parsed = JSON.parse(@path.read)
        parsed.is_a?(Hash) ? parsed : {}
      rescue Errno::ENOENT, JSON::ParserError
        {}
      end
    end

    def write
      @path.dirname.mkpath
      draft = @path.sub_ext(".#{SecureRandom.hex(8)}")
      File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
        file.write(JSON.pretty_generate(@data))
        file.fsync
      end
      File.rename(draft, @path)
      File.open(@path.dirname, &:fsync)
    ensure
      FileUtils.rm_f(draft) if draft
    end
end
