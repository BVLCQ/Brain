module Brain
  module Extensions
    module Declarative
      # The files of one package, each read once, into memory (R1, ADR-0030 item 1). What is judged is what was read:
      # nothing opens a file of the package again, so one swapped after this changes nothing. The walk goes by `lstat` and
      # never through a link; a file is opened with no link followed, and must be the one the walk saw; the folders are
      # looked at again once all is read, so none was swapped for a link meanwhile.
      class Files
        # The whole layout: anything else in the folder refuses the package.
        FOLDERS = %w[ mcp mcp/prompts locales templates ].freeze
        LAYOUT = %r{\A(?:extension\.yml|records\.yml|commands\.yml|screens\.yml|locales/pt-BR\.yml|mcp/prompts/[a-z][a-z0-9]{0,39}\.md|templates/[a-z][a-z0-9_]{0,39}\.liquid)\z}
        # What a file manager leaves in a folder somebody opened: never read, and no part of the package.
        LITTER = %w[ .DS_Store desktop.ini Thumbs.db ].freeze

        MAX_FILES = 64
        MAX_BYTES = 1.megabyte
        MAX_FILE_BYTES = 64.kilobytes
        # What describes many fields takes more than the rest, and a template less.
        LIMITS = { "records.yml" => 256.kilobytes, "locales/pt-BR.yml" => 256.kilobytes }.freeze

        # `shipped` is a folder of the release, whose owner is whoever installed it, or one that is only copied (Extension::Offer::Folder).
        # `barred` answers, of a file's stat, whether it is never to be opened.
        def self.read(dir, shipped: false, barred: nil) = new(dir, shipped:, barred:).read

        def initialize(dir, shipped: false, barred: nil)
          @dir, @shipped, @barred = Pathname(dir), shipped, barred
          @folders = {}
          @found = {}
        end

        # The texts by path inside the package (`mcp/prompts/pedidos.md`), UTF-8.
        def read
          walk("")
          texts = @found.to_h { |path, stat| [ path, text_of(path, stat) ] }
          refuse :package_too_big, limit: MAX_BYTES / 1.kilobyte if texts.values.sum(&:bytesize) > MAX_BYTES
          refuse :package_changed unless @folders.all? { |path, stat| same?(@dir.join(path).lstat, stat) }

          texts.freeze
        rescue SystemCallError, IOError
          refuse :package_unreadable
        end

        # One file alone, by the same rules, of a folder that may be no package.
        def only(path)
          stat = @dir.join(path).lstat
          refuse :package_link, file: quoted(path) if stat.symlink?
          refuse :package_stray, file: quoted(path) unless stat.file?
          refuse :package_foreign, file: quoted(path) unless own?(stat)
          text_of(path, stat)
        rescue Errno::ENOENT
          nil
        rescue SystemCallError, IOError
          refuse :package_unreadable
        end

        private
          def walk(folder)
            stat = @dir.join(folder).lstat
            refuse :package_link, file: quoted(folder) if stat.symlink?
            refuse :package_stray, file: quoted(folder) unless stat.directory?
            refuse :package_foreign, file: quoted(folder) unless own?(stat)
            @folders[folder] = stat

            @dir.join(folder).each_child(false) { |name| judge([ folder.presence, name.to_s.dup.force_encoding(Encoding::UTF_8) ].compact.join("/")) }
          end

          def judge(path)
            refuse :package_stray, file: quoted(path) unless path.valid_encoding?

            stat = @dir.join(path).lstat
            return if stat.file? && LITTER.include?(File.basename(path))

            refuse :package_link, file: quoted(path) if stat.symlink?
            return walk(path) if stat.directory? && FOLDERS.include?(path)

            refuse :package_stray, file: quoted(path) unless stat.file? && LAYOUT.match?(path)
            refuse :package_foreign, file: quoted(path) unless own?(stat)
            refuse :package_link, file: quoted(path) if @barred&.call(stat)
            @found[path] = stat
            refuse :package_too_many, limit: MAX_FILES if @found.size > MAX_FILES
          end

          # NONBLOCK: a pipe put in the file's place answers at once, and is refused as another file.
          def text_of(path, stat)
            limit = path.end_with?(Template::EXTENSION) ? Template::MAX_BYTES : LIMITS.fetch(path, MAX_FILE_BYTES)
            bytes = File.open(@dir.join(path), File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |file|
              refuse :package_changed unless same?(file.stat, stat)
              file.binmode.read(limit + 1) || +""
            end
            refuse :package_file_too_big, file: quoted(path), limit: limit / 1.kilobyte if bytes.bytesize > limit

            text = bytes.force_encoding(Encoding::UTF_8)
            refuse :package_encoding, file: quoted(path) unless text.valid_encoding?
            text
          end

          def own?(stat) = @shipped || Declarative.own?(stat)

          def same?(now, before)
            [ now.dev, now.ino, now.ftype ] == [ before.dev, before.ino, before.ftype ]
          end

          def quoted(path) = Declarative.quote(path.empty? ? @dir.basename : path)

          def refuse(reason, **values) = Declarative.refuse(reason, **values)
      end
    end
  end
end
