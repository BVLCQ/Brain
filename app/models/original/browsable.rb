# The originals' folder (P-05, ADR-0006 § Amendment): each file is stored at `<AAAA>/<MM>/<kind>/<file name>` under the
# files folder, by the year and month it was captured in the machine's zone, so the folder reads as Brain 2's
# `RAW/<year>/<month>/<type>/` did. The folder is for looking, not for editing: Brain never watches it, so a file renamed
# or moved there by hand is a missing file, which Saúde reports (Health::Checks).
module Original::Browsable
  extend ActiveSupport::Concern

  # A name's bytes, leaving room for a clash's ` (999)` under the 255 every file system allows.
  NAME_BYTES = 200
  EXTENSION_BYTES = 16
  IN_FOLDER = %r{\A\d{4}/\d{2}/[^/]+/[^/]+\z}
  # What Windows, macOS or Linux refuse in a name, the controls (U+0085 among them), the line and paragraph separators,
  # and the marks that make a name read backwards.
  UNSAFE = %r{[/\\:*?"<>|\p{Cc}\u2028\u2029\u200E\u200F\u202A-\u202E\u2066-\u2069]}
  # Windows' device names, which it refuses with any extension.
  RESERVED = /\A(?:con|prn|aux|nul|com\d|lpt\d)\z/i

  included do
    # Reclassifying moves the file to the new kind's folder, so the folder keeps reading as the data says. It runs once
    # the new kind is committed: a reclassification rolled back moves nothing.
    after_update_commit :file_to_kind_folder, if: :saved_change_to_kind?
  end

  class_methods do
    # The key a file is stored under. A name already taken in its folder, in any case (macOS and Windows tell no
    # difference), or by a file Brain does not know, gets ` (2)`, ` (3)`… before its extension. A file there with the
    # same bytes is the copy of a move that stopped halfway, and is taken over.
    def browsable_key(filename:, kind:, captured_at:, sha256:)
      folder = captured_at.in_time_zone(Current.zone).strftime("%Y/%m/#{kind}")
      name = browsable_name(filename)
      extension = File.extname(name)
      base = name.delete_suffix(extension)
      taken = ActiveStorage::Blob.where("key LIKE ?", "#{folder}/%").pluck(:key).to_set { folded(it) }

      (1..).lazy.map { "#{folder}/#{it == 1 ? name : "#{base} (#{it})#{extension}"}" }.find { free?(it, taken, sha256) }
    end

    # The file's own name, made safe for every system: what one refuses becomes `-`, the spaces are collapsed, the dots
    # and spaces at either end go, and a Windows device name takes a `_`.
    def browsable_name(filename)
      name = filename.to_s.scrub("-").unicode_normalize(:nfc).gsub(UNSAFE, "-").gsub(/[[:space:]]+/, " ")
      name = name.sub(/\A[. ]+/, "").sub(/[. ]+\z/, "")
      extension = File.extname(name)
      extension = "" if extension.bytesize > EXTENSION_BYTES || extension.include?(" ")
      base = name.delete_suffix(extension).strip.sub(/\A[^.]*/) { RESERVED.match?(it.rstrip) ? "#{it.rstrip}_" : it }
      base = base.byteslice(0, NAME_BYTES - extension.bytesize).scrub("").sub(/[. ]+\z/, "")

      base.empty? ? "original#{extension}" : "#{base}#{extension}"
    end

    # The one-time move of the originals stored under Active Storage's random keys into their folders (P-05). Each file
    # is copied first, and its old file goes only once the copy's sha256 is the original's. Running it again moves
    # nothing.
    def move_to_folders
      report = { moved: 0, kept: 0, missing: [], failed: [] }

      includes(file_attachment: :blob).find_each do |original|
        case result = original.move_to_folder
        when :moved, :kept then report[result] += 1
        else report[result] << original.code
        end
      end

      report
    end

    # The originals whose file is not where Brain stored it, in code order.
    def with_missing_file
      includes(file_attachment: :blob).find_each.select(&:file_missing?).sort_by(&:code)
    end
    alias_method :missing_files, :with_missing_file

    # The files in the originals' folder that no row names, each by its place in it, but for one put there less than an hour
    # ago: a save under way has its file in place before its row commits (Original::Shelf).
    def stray_files
      stored = ActiveStorage::Blob.pluck(:key).to_set { folded(it) }

      originals_folder.glob("[0-9]*/[0-9]*/*/*").filter_map do |path|
        name = relative(path)
        name if IN_FOLDER.match?(name) && path.file? && !path.symlink? && path.lstat.ctime < 1.hour.ago && stored.exclude?(folded(name))
      end.sort
    end

    # Saúde's fix for a missing file (P-05): a file in the originals' folder with a missing original's bytes, renamed or
    # moved there by hand, goes back to where Brain stored it. A file another original is stored at is never taken, and
    # nothing is written over. Answers each move, from where and to where, relative to the folder.
    def put_back_missing_files
      wanted = with_missing_file.index_by(&:sha256)
      return [] if wanted.empty?

      service = ActiveStorage::Blob.service
      stored = ActiveStorage::Blob.pluck(:key).to_set { Pathname(service.path_for(it)) }

      originals_folder.glob("**/*").filter_map do |path|
        next if wanted.empty? || !path.file? || path.symlink? || stored.include?(path)
        next unless (original = wanted.delete(Digest::SHA256.file(path).hexdigest))

        target = Pathname(service.path_for(original.file.key))
        next if target.exist?

        target.dirname.mkpath
        File.rename(path, target)
        { "code" => original.code, "from" => relative(path), "to" => relative(target) }
      end
    end

    # The undo of put_back_missing_files: each file goes back where it was found, if that place is still free.
    def put_aside(moves)
      moves.each do |move|
        from, to = originals_folder.join(move["to"]), originals_folder.join(move["from"])
        next unless from.file? && !to.exist?

        to.dirname.mkpath
        File.rename(from, to)
      end
    end

    def stored_sha256(key)
      digest = Digest::SHA256.new
      ActiveStorage::Blob.service.download(key) { digest << it }
      digest.hexdigest
    end

    private
      def originals_folder
        Pathname(ActiveStorage::Blob.service.root)
      end

      def relative(path)
        path.relative_path_from(originals_folder).to_s
      end

      def free?(key, taken, sha256)
        taken.exclude?(folded(key)) && (!ActiveStorage::Blob.service.exist?(key) || stored_sha256(key) == sha256)
      end

      def folded(key)
        key.unicode_normalize(:nfc).downcase(:fold)
      end
  end

  def move_to_folder
    blob = file.blob

    if IN_FOLDER.match?(blob.key)
      :kept
    elsif file_missing?
      :missing
    else
      copy_to_folder(blob) ? :moved : :failed
    end
  end

  def file_missing?
    !file.attached? || !file.service.exist?(file.key)
  end

  private
    # The copy is checked before the old file goes; a file missing or a copy that does not match stays where it was, and
    # Saúde or `originals:check` reports the first.
    def file_to_kind_folder
      copy_to_folder(file.blob) unless file_missing?
    end

    # The blob points at the copy only once the copy is checked, and the old file goes last: a move cut short leaves
    # the original whole where it was, with at most a copy its next run takes over.
    def copy_to_folder(blob)
      old_key = blob.key
      key = self.class.browsable_key(filename: blob[:filename], kind:, captured_at:, sha256:)

      blob.open { |file| blob.service.upload(key, file, checksum: blob.checksum) }
      # A file only the owner could read stays only his (P3-12).
      File.chmod(File.stat(blob.service.path_for(old_key)).mode & 0o777, blob.service.path_for(key))

      if self.class.stored_sha256(key) == sha256
        # Where the file lies is the storage's, not a fact of the original: it records no event (C-06 holds for the
        # domain's rows), and skips the touch an update would send to the original.
        blob.update_columns(key:)
        blob.service.delete(old_key)
        true
      else
        blob.service.delete(key)
        false
      end
    rescue ActiveStorage::IntegrityError, ActiveStorage::FileNotFoundError
      false
    end
end
