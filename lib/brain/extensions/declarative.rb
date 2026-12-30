module Brain
  module Extensions
    # The declarative extensions (N-03, spec/11 §7, ADR-0030): packages of text files in `<data>/extensions/<name>/`, with
    # no code that runs in Brain's process. Each boot reads them after the officials and the natives (Loader).
    module Declarative
      FOLDER = "extensions"
      # How much of what a package says a refusal repeats, and how long a refusal gets.
      QUOTE_MAX = 60
      MESSAGE_MAX = 600
      # How much a refusal says of a list of what would be right, and of a place in a file: names, each cut as one is (Part::NAME).
      LISTED_MAX = 200
      PLACE_MAX = 130
      NAME_MAX = 40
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

        # The packages that ship with Brain, then those of the data folder. The updater's Core-only run (its migration and health check)
        # reads none of the second, as it loads no native.
        def register(registry)
          register_official(registry)
          Loader.new(registry, root, pins:, known:).load unless root.nil? || ENV["BRAIN_CORE_ONLY"] == "1"
        end

        # The release's own extensions that are text files alone (ADR-0030 item 39), those that are not registered yet.
        def register_official(registry)
          official.reject { registry.package(it.basename) }.each { add_official(registry, it) }
        end

        def official = ::Rails.root.join(OFFICIAL).glob("*/#{Package::MANIFEST}").sort.map(&:dirname).select { package?(it) }

        # Whether a folder of an extension is a package, by its manifest.
        def package?(dir)
          document = YAML.safe_load(dir.join(Package::MANIFEST).read)
          document.is_a?(Hash) && document.key?("declarative")
        rescue Psych::Exception
          false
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
        def quote(text, max: QUOTE_MAX) = one_line(text).gsub(MARKS, "").truncate(max, omission: "…")

        # A place in a file, as the path to it (`pedido.fields.total`): a long name in it never hides the end of the path.
        def place(at) = quote(at.map { quote(it, max: NAME_MAX) }.join("."), max: PLACE_MAX)

        # A value of the package's as a refusal repeats it: a word or a number, and of anything else only that it is a list or a group.
        def said(value)
          case value
          when Hash then "{…}"
          when Array then "[…]"
          else quote(value).presence || "…"
          end
        end

        # The names that would be right, as many as fit, or that there is none.
        def listed(names)
          return why(:none) if names.empty?

          names = names.map { quote(it, max: NAME_MAX) }
          fit = names.each_index.take_while { |last| names[..last].sum { it.length + 2 } <= LISTED_MAX }.size
          [ *names.first(fit), *("…" if fit < names.size) ].join(", ")
        end

        # What is wrong at a place and what would be right, worded when it is read, as the sentence it goes in is.
        def why(key, **values) = Refused.text("extensions.refusals.why.#{key}", **values)

        # Why a text is no line somebody can read whole (`line?`), or nil when it is one.
        def why_no_line(text, max)
          if text.nil? || text == "" then why(:line_absent, max:)
          elsif !text.is_a?(String) then why(:line_text, max:)
          elsif text.length > max then why(:line_long, max:, length: text.length)
          elsif text.match?(/[\r\n]/) then why(:line_breaks, max:)
          elsif text.match?(MARKS) then why(:line_marks)
          elsif !line?(text, max) then why(:line_hidden, max:)
          end
        end

        # The line of a file where the first character is that nobody sees, or that a terminal acts on.
        def hidden_at(text, seen = Cli::Terminal.clean(text))
          text.each_char.zip(seen.each_char).find_index { |was, is| was != is }.to_i.then { text[...it].count("\n") + 1 }
        end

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
          # Read by the rules of any package, and one that breaks one stops the start, so CI catches it. Unless an extension of his own
          # machine is there first, with a prefix or an address it has too: then this one is left out, with the reason.
          def add_official(registry, dir)
            registry.add_package(Package.read(dir, reserved: Reserved.new(registry), official: true))
          rescue Refused => refused
            raise if NativeExtensions.loaded.none?

            name, title = dir.basename.to_s, registry.manifest(dir.basename)&.title
            registry.forget(name)
            registry.leave_out(Loader::Left.new(name:, title: title || name, message: message(refused.message)))
          end

          def one_line(text) = Cli::Terminal.clean(text.to_s).gsub(/[[:space:]]+/, " ").strip
      end
    end
  end
end
