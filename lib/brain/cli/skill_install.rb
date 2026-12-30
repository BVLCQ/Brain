# frozen_string_literal: true

require "digest"
require "json"
require "securerandom"
require_relative "failure"
require_relative "terminal"
require_relative "../skill_pack"
require_relative "../launcher/instance"

module Brain
  module Cli
    # `brain skill install --agent <agent>` (spec/03 §4, F-07): writes the agent skill, built from the same files the MCP
    # server serves as prompts (Brain::SkillPack), into one folder of the agent's own, in the user's home.
    #
    # - The agent is one of four names, each mapped to a fixed folder; nothing typed reaches a path.
    # - Every folder on the way, existing or made, must resolve inside the home (a symlinked `~/.claude` that points
    #   elsewhere is refused); a file in the way that is a link, or not a plain file, is refused.
    # - The folder keeps a manifest of what Brain wrote, by digest. A file the user changed since, or one Brain did not
    #   write, is refused before anything is written, unless `--force`; a file of an earlier install that this one no
    #   longer has is removed only if the user left it as it was.
    # - The skills of the extensions go under `extensions/`. Those of the extensions that ship with Brain are Brain's own
    #   texts, read from this release's files and written while their extension is on (P4-13f): `official` says which are,
    #   and nil says that nobody knows. The others are somebody else's texts his agent will follow, so only Conectar, which
    #   he presses, writes them (Extension::Skills): `extensions` has their files, and nil is who does not know them. What
    #   is not known is left as it is, neither written nor taken away.
    # - Each file is written whole (a temporary file, then a rename), 0644, and one install at a time writes in a folder. The
    #   manifest names what an install is about to write before it writes it, so one cut at any point is finished by the
    #   next, with nothing of Brain's taken for the user's, and the temporary file it left is swept.
    #
    # Nothing it writes or prints is a secret, and it opens no connection: bin/brain asks the running Brain what is on, and
    # no text of the answer is ever written. Plain Ruby, no Rails: bin/brain loads it with the standard library alone.
    class SkillInstall
      # Each agent's own skills folder in the home. Brain's skill is the folder named like its MCP server, `brain3` until
      # the switch (B-10), so it never takes the name Brain 2 keeps.
      AGENTS = {
        "claude" => ".claude/skills",
        "codex" => ".codex/skills",
        "cursor" => ".cursor/skills",
        "hermes" => ".hermes/skills"
      }.freeze

      NAME = Brain::Constants::MCP_SERVER_NAME

      MANIFEST = ".brain-skill.json"
      EXTENSIONS = "extensions/"
      RELATIVE = %r{\A(?:[a-z0-9][a-z0-9_-]*/)*[A-Za-z0-9][A-Za-z0-9_-]*\.md\z}

      # Held while an install or an uninstall writes in the folder, and gone after it.
      LOCK = ".brain-skill.lock"

      # The name of a temporary file, beside the file it becomes.
      TEMPORARY = /\A\.(.+)\.[0-9a-f]{12}\.tmp\z/

      # When nobody knew what is on, of the skills that ship with Brain: `kept` is those an earlier install wrote, left as
      # they were, and `left_out` those that are not there.
      Outcome = Data.define(:folder, :written, :unchanged, :removed, :kept, :left_out) do
        def initialize(kept: [], left_out: [], **) = super
      end

      # The agent's skills folder in the home, or a refusal: asked before anything else is.
      def self.folder_of(agent)
        AGENTS.fetch(agent.to_s) { raise Failure.new("usage", "Diga o agente com --agent: #{AGENTS.keys.join(", ")}.") }
      end

      # `root` is the skills folder of an agent's own config folder (Configurações › Agentes, spec/07 §6), in place of the
      # agent's default one; it must lie inside the home all the same.
      #
      # `official` is the skills of the extensions that ship with Brain and are on, by extension, and `extensions` the files
      # of the others' by path inside the skill; each is nil for who does not know them.
      #
      # `name` is Brain's MCP server's as this agent knows it, which is the folder's too (P9-03b).
      def initialize(agent:, force: false, home: nil, root: nil, official: nil, extensions: nil, name: NAME)
        @name = name
        @agent = agent
        @force = force == true
        @home = home
        @root = root
        @official = official
        @extensions = extensions
      end

      def call
        relative_folder
        home = real_home
        folder = folder_in(home)
        ensure_directory(folder, home)

        locked(folder) do
          manifest = read_manifest(folder)
          kept = unknown_in(manifest)
          files = self.files(kept: kept.keys)
          preflight!(folder, home, files)
          states = files.to_h { |path, content| [ path, state(folder, path, content, manifest) ] }
          refuse_changed(states) unless @force

          digests = files.transform_values { digest(it) }
          written = files.keys.reject { states[it] == :same }
          sweep(folder, files.keys)
          write_manifest(folder, home, manifest, digests.slice(*written)) if written.any?
          written.each { write(folder, home, it, files[it]) }
          removed = remove_stale(folder, manifest.except(*kept.keys), files)
          write_manifest(folder, home, digests.merge(kept))

          Outcome.new(folder:, written:, unchanged: files.size - written.size, removed:, **(@official ? {} : unanswered(kept.keys)))
        end
      end

      # Desconectar (spec/07 §6): removes what an install wrote, each file only while it is as Brain wrote it, and never
      # through a linked folder. A file the user changed stays, and with it the manifest that names it and the folders on
      # its way; once none is left, the manifest and the empty folders go. `unchanged` counts the files that stayed.
      def uninstall
        relative_folder
        home = real_home
        folder = folder_in(home)
        inside_home!(folder, home)
        return Outcome.new(folder:, written: [], unchanged: 0, removed: []) unless File.directory?(folder) && !File.symlink?(folder)

        removed, kept = locked(folder) { take_away(folder) }
        remove_folder(folder) if kept.empty?

        Outcome.new(folder:, written: [], unchanged: kept.size, removed:)
      end

      # Saúde's drift check (spec/07 §6): the skill read back against what an install writes now, with nothing written and
      # no link followed:
      #
      # - :present: every file as this install writes it, and the manifest naming each;
      # - :stale: Brain's own, of an earlier install or with a file or the manifest gone, which an install writes again;
      # - :changed: a file the user changed, or one in Brain's place that Brain did not write, which an install refuses;
      # - :missing: none of the skill's files.
      #
      # An extension that ships with Brain counts once its skill was installed: one turned on since is no drift.
      def status
        home = real_home
        folder = folder_in(home)
        inside_home!(folder, home)
        refuse_not_plain(@name) if File.symlink?(folder) || (File.exist?(folder) && !File.directory?(folder))
        return :missing unless File.directory?(folder)

        manifest = read_manifest(folder)
        files = self.files(kept: unknown_in(manifest).keys, official: installed_official(folder, manifest))
        preflight!(folder, home, files)
        states = files.to_h { |path, content| [ path, state(folder, path, content, manifest) ] }.values

        if states.intersect?(%i[ changed foreign ]) then :changed
        elsif states.all?(:new) then :missing
        elsif states.all?(:same) && files.all? { |path, content| manifest[path] == digest(content) } then :present
        else :stale
        end
      rescue SystemCallError
        raise Failure.new("validation", "A pasta da skill em #{Terminal.clean(folder.to_s)} não se lê.")
      end

      # Whether an install of Brain's is in the folder, whole or in part, by its manifest; whether one was, or was begun there and cut before that; and whether
      # nobody else has the place.
      def installed? = plain_folder?(folder_in(real_home)) && manifest_parts(folder_in(real_home)).any?(&:any?)
      def traces? = installed? || (plain_folder?(folder_in(real_home)) && barely_begun?(folder_in(real_home)))
      def free? = traces? || !(File.symlink?(folder_in(real_home)) || File.exist?(folder_in(real_home)))

      # The same skill under another name, written there first, then taken from here. It has the extensions' that either of the two has, as a cut
      # may have left one of them in part.
      def move_to(name)
        there = self.class.new(agent: @agent, home: @home, root: @root, official: @official, extensions: @extensions, name:)
        held = [ self, there ].map(&:held).reduce(:merge)
        self.class.new(agent: @agent, home: @home, root: @root, official: held, extensions: @extensions, name:).call if installed?
        uninstall
      end

      # Of the extensions' skills that ship with Brain and are on, those that are in the folder.
      def held = folder_in(real_home).then { installed_official(it, plain_folder?(it) ? read_manifest(it) : {}).to_h }

      # Whether the folder has these files, by what the manifest says Brain wrote.
      def holds?(files)
        home = real_home
        folder = folder_in(home)
        inside_home!(folder, home)
        refuse_not_plain(@name) if File.symlink?(folder)
        manifest = read_manifest(folder)
        files.all? { |path, content| manifest[path] == digest(content) && File.file?(File.join(folder, path)) }
      end

      # What the skill folder holds, by path inside it: the SKILL.md (its head naming this install's MCP server and CLI
      # command, B-10), each prompt, the author's guide, the extraction templates, and the extensions' skills that are known. The SKILL.md lists
      # the skills of the extensions that ship with Brain beside its own, those left as they are (`kept`) included, and
      # points to the others' index when there is any.
      def files(kept: [], official: @official)
        prompts = SkillPack.prompts
        index = prompts.map { "- `prompts/#{it.name}.md`: #{it.description}" }
        head = SkillPack.skill_head.gsub("{{servidor}}", @name).gsub("{{comando}}", Brain::Launcher::Instance::COMMAND)
        lines = (official ? by_path(official) : shipped_paths.select { |path, _| kept.include?(path) }).map { |path, (_, prompt)| "- `#{path}`: #{prompt.description}" }
        index += [ "", "Estas são das extensões ligadas que vêm com o Brain:", "", *lines ] if lines.any?
        if @extensions.to_h.any? || kept.any? { !shipped_paths.key?(it) && !shipped?(it) }
          index += [ "", "As skills das extensões ligadas que não são do Brain estão em `extensions/index.md`, que diz de qual extensão é cada uma." ]
        end
        skill = [ head.rstrip, "", *index, "", SkillPack.rules.rstrip, "" ].join("\n")

        { "SKILL.md" => skill }
          .merge(prompts.to_h { [ "prompts/#{it.name}.md", it.body ] })
          .merge("guides/extensions.md" => SkillPack.extensions_guide(Brain::Launcher::Instance::COMMAND))
          .merge(SkillPack.extraction_templates.to_h { |kind, text| [ "templates/extraction/#{kind}.md", text ] })
          .merge(by_path(official).transform_values { |extension, prompt| SkillPack.said_first(SkillPack.official(extension), prompt) })
          .merge(@extensions.to_h)
          .each_key { raise Failure.new("unexpected", "A skill desta instalação tem um arquivo de nome inválido.") unless RELATIVE.match?(it) }
      end

      private
        # Nothing there but what an install writes before its manifest: its lock, and files on their way to a name.
        def barely_begun?(folder)
          names = Dir.glob("**/*", File::FNM_DOTMATCH, base: folder).select { File.symlink?(File.join(folder, it)) || File.file?(File.join(folder, it)) }
          names.all? { it == LOCK || File.basename(it).match?(TEMPORARY) }
        end

        def plain_folder?(folder) = File.directory?(folder) && !File.symlink?(folder)

        def relative_folder = self.class.folder_of(@agent)

        def folder_in(home) = File.join(@root ? @root.to_s : File.join(home, relative_folder), @name)

        # The skills that ship with this release, on or not.
        def shipped
          @shipped ||= SkillPack.official_skills
        end

        # Skills given by extension, by their path inside the skill, in one order whoever lists them.
        def by_path(skills)
          skills.to_h.flat_map { |extension, prompts| prompts.map { [ SkillPack.extension_path(extension, it), [ extension, it ] ] } }.sort_by(&:first).to_h
        end

        # Whether a path under `extensions/` is of an extension that ships with Brain.
        def shipped?(path)
          name = path.delete_prefix(EXTENSIONS).split("/").first
          shipped.key?(name) || @official.to_h.key?(name)
        end

        # The skills that ship with Brain by where an install may have put them: now, and before P4-13f, among the Core's.
        def shipped_paths
          @shipped_paths ||= by_path(shipped).merge(by_path(shipped).values.to_h { |extension, prompt| [ "prompts/#{prompt.name}.md", [ extension, prompt ] ] })
        end

        # What an earlier install wrote for the extensions this one does not know about: left as it is.
        def unknown_in(manifest)
          manifest.select do |path, _|
            if path.start_with?(EXTENSIONS) then (shipped?(path) ? @official : @extensions).nil?
            else @official.nil? && shipped_paths.key?(path)
            end
          end
        end

        def unanswered(paths)
          kept = shipped_paths.slice(*paths).values.map { |_, prompt| prompt.name }.uniq.sort
          { kept:, left_out: by_path(shipped).values.map { |_, prompt| prompt.name } - kept }
        end

        # Of the extensions that are on, those whose skill was installed: as the manifest says or, when it is gone, as the
        # folder does.
        def installed_official(folder, manifest)
          @official&.select do |extension, prompts|
            prompts.map { SkillPack.extension_path(extension, it) }.any? { manifest.empty? ? File.file?(File.join(folder, it)) : manifest.key?(it) }
          end
        end

        def real_home
          home = @home || Dir.home
          raise Failure.new("usage", "Não sei onde fica a sua pasta pessoal (HOME).") if home.to_s.empty? || !File.directory?(home)

          File.realpath(home)
        rescue ArgumentError, SystemCallError
          raise Failure.new("usage", "Não sei onde fica a sua pasta pessoal (HOME).")
        end

        # :new, :same (already as Brain writes it), :ours (as Brain wrote it before), :changed (Brain wrote it, and it
        # changed since) or :foreign (there, and not Brain's).
        def state(folder, path, content, manifest)
          full = File.join(folder, path)
          return :new unless File.exist?(full) || File.symlink?(full)

          refuse_not_plain(path) if File.symlink?(full) || !File.file?(full)
          current = digest(File.binread(full))
          if current == digest(content) then :same
          elsif manifest[path] == current then :ours
          elsif manifest.key?(path) then :changed
          else :foreign
          end
        end

        def refuse_changed(states)
          changed = states.select { |_, state| state == :changed || state == :foreign }.keys
          return if changed.empty?

          raise Failure.new("validation", "Estes arquivos da skill mudaram desde que o Brain os gravou, ou não são dele: " \
            "#{changed.map { Terminal.clean(it) }.join(", ")}. Nada foi gravado. Para substituí-los, rode de novo com --force.")
        end

        def refuse_not_plain(path)
          raise Failure.new("validation", "#{Terminal.clean(path)} na pasta da skill é um link ou não é um arquivo comum. Nada foi gravado.")
        end

        # Before anything is read or written: every folder on the way resolves inside the home, every folder of the skill
        # the files need is a plain folder of the skill's own (no link below the skill folder), and the manifest, when
        # there is one, is a plain file. A refusal here leaves every file as it was.
        def preflight!(folder, home, files)
          inside_home!(folder, home)
          return unless File.exist?(folder) || File.symlink?(folder)

          real = File.realpath(folder)
          files.keys.map { File.dirname(it) }.uniq.reject { it == "." }.each do |relative|
            relative.split("/").inject(folder) do |parent, name|
              path = File.join(parent, name)
              break unless File.exist?(path) || File.symlink?(path)
              refuse_not_plain(path.delete_prefix("#{folder}/")) if File.symlink?(path) || !File.directory?(path) || !own?(path, real)

              path
            end
          end

          manifest = File.join(folder, MANIFEST)
          refuse_not_plain(MANIFEST) if File.symlink?(manifest) || (File.exist?(manifest) && !File.file?(manifest))
        rescue SystemCallError
          raise Failure.new("validation", "A pasta da skill em #{Terminal.clean(folder)} não se lê. Nada foi gravado.")
        end

        # Whether `path` resolves inside the skill folder (whose real path is `real`).
        def own?(path, real)
          File.realpath(path).start_with?("#{real}/")
        end

        # The digests of what Brain wrote, or none when there is no manifest or it does not read. `writing` is what an
        # install was about to write when it was cut: a file that has that text is Brain's, and any other is judged by what
        # was there before.
        def read_manifest(folder)
          files, writing = manifest_parts(folder)
          files.merge(writing.select { |relative, digest| written_as?(File.join(folder, relative), digest) })
        rescue SystemCallError
          {}
        end

        def manifest_parts(folder)
          path = File.join(folder, MANIFEST)
          return [ {}, {} ] unless File.file?(path) && !File.symlink?(path)

          data = JSON.parse(File.read(path, encoding: Encoding::UTF_8))
          data.is_a?(Hash) ? data.values_at("files", "writing").map { digests_in(it) } : [ {}, {} ]
        rescue JSON::ParserError, SystemCallError
          [ {}, {} ]
        end

        def digests_in(value)
          value.is_a?(Hash) ? value.select { |path, digest| text?(path) && text?(digest) && RELATIVE.match?(path) } : {}
        end

        def text?(value) = value.is_a?(String) && value.valid_encoding?

        def written_as?(full, digest)
          File.file?(full) && !File.symlink?(full) && digest(File.binread(full)) == digest
        end

        def write_manifest(folder, home, files, writing = {})
          data = { "brain_skill" => 1, "files" => files.sort.to_h }
          data["writing"] = writing.sort.to_h if writing.any?
          write(folder, home, MANIFEST, JSON.pretty_generate(data) + "\n")
        end

        # Runs the block with the folder to itself. The lock is a file of the folder's, which goes with it: who waited
        # for one that is gone by then takes the one there is.
        def locked(folder)
          path = File.join(folder, LOCK)
          lock = take_lock(path, folder)
          yield
        ensure
          if lock
            gone = delete_lock(path)
            lock.close
            delete_lock(path) unless gone # Windows deletes no open file
          end
        end

        def take_lock(path, folder)
          give_up = now + patience
          loop do
            refuse_not_plain(LOCK) if File.symlink?(path) || (File.exist?(path) && !File.file?(path))
            lock = open_lock(path)
            return lock if lock.flock(File::LOCK_EX | File::LOCK_NB) && File.identical?(lock, path)

            lock.close
            raise Failure.new("unexpected", "Outra instalação da skill está gravando em #{Terminal.clean(folder)}. Nada foi gravado: rode de novo daqui a pouco.") if now > give_up
            sleep 0.05
          end
        rescue SystemCallError => e
          raise Failure.new("unexpected", "Não consegui gravar a skill em #{Terminal.clean(folder)} (#{e.class.name}).")
        end

        def open_lock(path)
          File.open(path, File::RDWR | File::CREAT | (defined?(File::NOFOLLOW) ? File::NOFOLLOW : 0), 0o600)
        end

        def delete_lock(path)
          File.delete(path)
          true
        rescue SystemCallError
          false
        end

        def patience = 10

        def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

        # The temporary files an install that was killed left: plain files, named as `write` names them, beside one of
        # `paths`, of what ships or of what the manifest names, in the folder that path says and never through a link. Only who holds the
        # lock may sweep, as nobody is writing then. What does not go stays: it harms nothing.
        def sweep(folder, paths)
          real = File.realpath(folder)
          [ MANIFEST, *paths, *shipped_paths.keys, *manifest_parts(folder).flat_map(&:keys) ].uniq.group_by { File.dirname(it) }.each do |relative, ours|
            directory = File.expand_path(relative, folder)
            next unless File.directory?(directory) && File.realpath(directory) == File.expand_path(relative, real)

            names = ours.map { File.basename(it) }
            Dir.children(directory).each do |name|
              next unless name.valid_encoding? && names.include?(name[TEMPORARY, 1])

              full = File.join(directory, name)
              File.delete(full) if File.lstat(full).file?
            end
          end
        rescue SystemCallError
          nil
        end

        # A file of an earlier install that this one does not have, removed only while it is as Brain wrote it, and only
        # where it really lies inside the skill folder: never through a linked subfolder.
        def remove_stale(folder, manifest, files)
          real = File.realpath(folder)
          (manifest.keys - files.keys).select { RELATIVE.match?(it) }.filter_map do |path|
            full = File.join(folder, path)
            next if File.symlink?(full) || !File.file?(full)
            next unless File.realpath(File.dirname(full)) == real || own?(File.dirname(full), real)
            next if digest(File.binread(full)) != manifest[path]

            File.delete(full)
            path
          end
        end

        # Removes what is as Brain wrote it, and says what went and what stayed. When nothing stayed, the manifest goes too,
        # and every folder below the skill folder that is empty (the deepest first): Brain's own folders. A link is never
        # followed, nor removed.
        def take_away(folder)
          sweep(folder, files.keys)
          removed = remove_stale(folder, read_manifest(folder), {})
          kept = Dir.glob("**/*", File::FNM_DOTMATCH, base: folder).reject do |relative|
            path = File.join(folder, relative)
            [ MANIFEST, LOCK ].include?(relative) || File.basename(relative) == "." || (File.directory?(path) && !File.symlink?(path))
          end
          remove_empty_folders(folder) if kept.empty?

          [ removed, kept ]
        end

        def remove_empty_folders(folder)
          manifest = File.join(folder, MANIFEST)
          File.delete(manifest) if File.file?(manifest) && !File.symlink?(manifest)

          real = File.realpath(folder)
          Dir.glob("**/", base: folder).sort_by { -it.count("/") }.each do |relative|
            path = File.join(folder, relative.chomp("/"))
            Dir.rmdir(path) if !File.symlink?(path) && File.directory?(path) && own?(path, real) && Dir.empty?(path)
          end
        rescue SystemCallError
          nil
        end

        # The skill folder itself, once its lock is gone and it is empty. Never the skills folder above it, nor the agent's own
        # folder, which the owner may have had before Brain.
        def remove_folder(folder)
          Dir.rmdir(folder) if Dir.empty?(folder)
          sync_folder(File.dirname(folder))
        rescue SystemCallError
          nil
        end

        def write(folder, home, path, content)
          target = File.join(folder, path)
          directory = ensure_directory(File.dirname(target), home)
          refuse_not_plain(path) if File.symlink?(target) || (File.exist?(target) && !File.file?(target))

          temporary = File.join(directory, ".#{File.basename(target)}.#{SecureRandom.hex(6)}.tmp")
          File.open(temporary, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
            file.binmode
            file.write(content.b)
            file.flush
            file.fsync
          end
          File.chmod(0o644, temporary)
          File.rename(temporary, target)
          sync_folder(directory)
        rescue SystemCallError => e
          File.delete(temporary) if temporary && File.exist?(temporary)
          raise Failure.new("unexpected", "Não consegui gravar a skill em #{Terminal.clean(folder)} (#{e.class.name}).")
        end

        # Each folder from the home down to `directory`, made 0755 where it is missing, and each one resolving inside the
        # home: a link on the way that points out of it is refused before anything is made below it.
        def ensure_directory(directory, home)
          each_folder(directory, home) do |path|
            make_folder(path) unless File.exist?(path) || File.symlink?(path)
            inside!(path, home)
          end
        end

        # Two first installs may both find it missing: the folder the other one made serves, and nothing else does.
        def make_folder(path)
          Dir.mkdir(path, 0o755)
        rescue Errno::EEXIST
          raise Failure.new("validation", "#{Terminal.clean(path)} não é uma pasta comum. Nada foi gravado ali.") if File.symlink?(path) || !File.directory?(path)
        rescue SystemCallError => e
          raise Failure.new("unexpected", "Não consegui gravar a skill em #{Terminal.clean(path)} (#{e.class.name}).")
        end

        # The same check, before anything is read or written, on the folders that exist already.
        def inside_home!(directory, home)
          each_folder(directory, home) do |path|
            break unless File.exist?(path) || File.symlink?(path)

            inside!(path, home)
          end
        end

        def each_folder(directory, home)
          relative = directory.delete_prefix("#{home}/")
          raise Failure.new("unexpected", "A pasta da skill fica fora da sua pasta pessoal.") if relative == directory || relative.split("/").include?("..")

          relative.split("/").inject(home) do |parent, name|
            File.join(parent, name).tap { yield it }
          end
        end

        def inside!(path, home)
          real = File.realpath(path)
          return if File.directory?(real) && real.start_with?("#{home}/")

          raise Failure.new("validation", "#{Terminal.clean(path)} leva para fora da sua pasta pessoal, ou não é uma pasta. Nada foi gravado ali.")
        rescue SystemCallError
          raise Failure.new("validation", "#{Terminal.clean(path)} leva para fora da sua pasta pessoal, ou não é uma pasta. Nada foi gravado ali.")
        end

        # The rename counts once the folder that holds it is on disk too (review-pitfalls entry 11). A filesystem that
        # cannot sync a folder says so, and the file is written all the same. It is Ruby's IO#fsync, with no
        # F_FULLFSYNC of Brain's own on macOS: ADR-0016 item 10 records the choice, as for Harness::Home.
        def sync_folder(directory)
          File.open(directory, File::RDONLY) { it.fsync }
        rescue Errno::EINVAL, Errno::EBADF, Errno::EACCES, Errno::ENOTSUP
          nil
        end

        def digest(content)
          Digest::SHA256.hexdigest(content.b)
        end
    end
  end
end
