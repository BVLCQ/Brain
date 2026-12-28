module Brain
  module Extensions
    # The declarative extensions (N-03, spec/11 §7, ADR-0030): packages of text files in `<data>/extensions/<name>/`, with
    # no code that runs in Brain's process. Each boot reads them after the officials and the natives (Loader).
    module Declarative
      FOLDER = "extensions"
      # How much of what a package says a refusal repeats, and how long a refusal gets.
      QUOTE_MAX = 60
      MESSAGE_MAX = 400
      # What closes a quotation, or opens one: the marks Brain's sentences wrap a package's words in, and those that look
      # like them. An apostrophe is not one (“pão d'água”): Brain wraps no free text in it.
      MARKS = /["`“”„‟«»‹›＂″〝〞〟❝❞]/
      # Those a title or a word may be written in, one at a time; every other one counts as one more. Japanese and Korean use several.
      ALPHABETS = [ /\p{Latin}/, /\p{Greek}/, /\p{Cyrillic}/, /[\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}]/ ].freeze

      class << self
        attr_writer :root

        # The folder of the packages. In a test there is none until the test gives one.
        def root
          @root || (NativeExtensions.data_dir.join(FOLDER) unless ::Rails.env.test?)
        end

        # The updater's Core-only run (its migration and health check) reads no package, as it loads no native.
        def register(registry)
          Loader.new(registry, root, pins:, known:).load unless root.nil? || ENV["BRAIN_CORE_ONLY"] == "1"
        end

        # Every folder in the packages' folder, in name order, links to one too, which the reader refuses by name. The folder itself
        # not being the owner's own refuses them all.
        def folders(root)
          stat = root.lstat
          refuse :package_root unless stat.directory? && own?(stat)

          root.children.select { it.symlink? || it.directory? }.sort
        rescue Errno::ENOENT
          []
        rescue SystemCallError
          refuse :package_root
        end

        # The fingerprint each package was admitted with, by name (R2): what the installer writes on its row. One he put in the
        # folder himself has none. With no database yet there is no row to ask.
        def pins
          -> { ::Extension.table_exists? ? ::Extension.where(kind: "declarative").where.not(content_digest: nil).pluck(:name, :content_digest).to_h : {} }
        end

        # Whether he has a package already: the text of its skills is the one he read and accepted last (Extension::Skills), on or
        # off since; one with no skill, which gave him nothing to read, is on.
        def known
          ->(package) do
            row = ::Extension.find_by(kind: "declarative", name: package.name) if ::Extension.table_exists?
            row.present? && (package.skills.any? ? ::Extension.accepted_skills([ row.name ])[row.name] == ::Extension::Skills.token(package) : row.enabled)
          end
        end

        # Puts the package of a folder among the installed ones, in the place of the one of its name, and reads it again at once.
        def install(folder)
          name, registry = File.basename(folder), Extensions.registry
          root.mkpath
          FileUtils.rm_rf(root.join(name))
          FileUtils.cp_r(folder, root.join(name))
          FileUtils.chmod_R("go-w", root.join(name))

          registry.forget(name) if registry.packages.key?(name)
          registry.broken.delete(name)
          registry.add_package(Package.read(root.join(name), reserved: Reserved.new(registry)))
          AutoSync.define
        end

        # What a package says, as a refusal may repeat it, between “ ”: short, on one line, with nothing a reader cannot see and
        # nothing that closes the quotation.
        def quote(text) = one_line(text).gsub(MARKS, "").truncate(QUOTE_MAX, omission: "…")

        def message(text) = one_line(text).truncate(MESSAGE_MAX, omission: "…")

        # Whether a folder's name may be an extension's. The disk gives any bytes, and a pattern, as most of Pathname, raises
        # on what is not UTF-8: it is asked first.
        def name?(folder) = folder.dup.force_encoding(Encoding::UTF_8).valid_encoding? && Manifest::NAME.match?(folder)

        # One line somebody can read whole, and that Brain may quote: no control, bidirectional or invisible character, no line
        # break, and nothing that would end the quotation and let the rest read as Brain's own words.
        def line?(text, max)
          text.is_a?(String) && text.present? && text.length <= max && !text.match?(/[\t\r\n]/) && !text.match?(MARKS) && Cli::Terminal.clean(text) == text
        end

        # Letters of two alphabets in one text (a Cyrillic `Р` among Latin ones): it would read as another.
        def mixed?(text)
          text.scan(/(?!\p{Common})\p{L}/).map { |letter| ALPHABETS.index { it.match?(letter) } }.uniq.many?
        end

        def refuse(reason, **values)
          raise Refused.new(reason, field: "package", **values)
        end

        # Its owner's, and writable by nobody else: the rule the native extensions' folder has (NativeExtensions::Folder).
        def own?(stat)
          stat.uid == Process.uid && (stat.mode & 0o002).zero? &&
            ((stat.mode & 0o020).zero? || stat.gid == NativeExtensions::Folder.private_gid)
        end

        private
          def one_line(text) = Cli::Terminal.clean(text.to_s).gsub(/[[:space:]]+/, " ").strip
      end
    end
  end
end
