# The launcher's one-time sign-in code (spec/01 §8). The app icon mints a code into a file only the owner can read, in
# the data directory, and opens /session/new with it; the app trades it for the owner's session. A process that cannot
# read the owner's files cannot become the owner.
#
# A code is good for one attempt: any code offered, right or wrong, consumes the file, so a guess never gets a second
# try and a used code never works again. The launcher mints a new one on every launch.
class LaunchCode
  FILE_NAME = "launch-code"

  class << self
    def path
      Rails.root.join(ENV.fetch("BRAIN_DATA_DIR", "storage"), FILE_NAME)
    end

    def mint
      SecureRandom.base58(43).tap do |code|
        draft = path.sub_ext(".#{SecureRandom.hex(8)}")
        File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write(code) }
        File.rename(draft, path)
      end
    end

    def redeem(code)
      return false if code.blank?

      if (stored = claim)
        ActiveSupport::SecurityUtils.secure_compare(stored, code.to_s)
      else
        false
      end
    end

    private
      # Moves the file aside before reading it, so two requests racing with the same code cannot both have it.
      def claim
        claimed = path.sub_ext(".#{SecureRandom.hex(8)}")
        File.rename(path, claimed)
        claimed.read.chomp if owner_only?(claimed)
      rescue Errno::ENOENT
        nil
      ensure
        FileUtils.rm_f(claimed) if claimed
      end

      def owner_only?(file)
        file.stat.mode.nobits?(0o077)
      end
  end
end
