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
    # - The skills of the extensions are texts his agent will follow, so only Conectar, which he presses, writes them
    #   (Extension::Skills), under `extensions/`. The CLI does not know them: it leaves what Conectar wrote as it is.
    # - Each file is written whole (a temporary file, then a rename), 0644.
    #
    # Nothing it writes or prints is a secret, and it opens no connection: it reads the files it ships with. Plain Ruby, no
    # Rails: bin/brain loads it with the standard library alone.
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

      Outcome = Data.define(:folder, :written, :unchanged, :removed)

      # `root` is the skills folder of an agent's own config folder (Configurações › Agentes, spec/07 §6), in place of the
      # agent's default one; it must lie inside the home all the same.
      #
      # `extensions` is the texts of the extensions' skills by path inside the skill, or nil for who does not know them.
      def initialize(agent:, force: false, home: nil, root: nil, extensions: nil)
        @agent = agent
        @force = force == true
        @home = home
        @root = root
        @extensions = extensions
      end

      def call
        relative = relative_folder
        home = real_home
        folder = File.join(@root ? @root.to_s : File.join(home, relative), NAME)

        inside_home!(folder, home)
        manifest = read_manifest(folder)
        kept = @extensions ? {} : manifest.select { |path, _| path.start_with?(EXTENSIONS) }
        files = self.files(extensions: kept.any? || @extensions.to_h.any?)
        preflight!(folder, home, files)
        states = files.to_h { |path, content| [ path, state(folder, path, content, manifest) ] }
        refuse_changed(states) unless @force

        written = files.reject { |path, _| states[path] == :same }.each_key.map do |path|
          write(folder, home, path, files[path])
          path
        end
        removed = remove_stale(folder, manifest.except(*kept.keys), files)
        write(folder, home, MANIFEST, JSON.pretty_generate("brain_skill" => 1, "files" => files.transform_values { digest(it) }.merge(kept).sort.to_h) + "\n")

        Outcome.new(folder:, written:, unchanged: files.size - written.size, removed:)
      end

      # Desconectar (spec/07 §6): removes what an install wrote, each file only while it is as Brain wrote it, and never
      # through a linked folder. A file the user changed stays, and with it the manifest that names it and the folders on
      # its way; once none is left, the manifest and the empty folders go. `unchanged` counts the files that stayed.
      def uninstall
        relative = relative_folder
        home = real_home
        folder = File.join(@root ? @root.to_s : File.join(home, relative), NAME)
        inside_home!(folder, home)
        return Outcome.new(folder:, written: [], unchanged: 0, removed: []) unless File.directory?(folder) && !File.symlink?(folder)

        manifest = read_manifest(folder)
        removed = remove_stale(folder, manifest, {})
        kept = Dir.glob("**/*", File::FNM_DOTMATCH, base: folder).reject { it == MANIFEST || File.basename(it) == "." || (File.directory?(File.join(folder, it)) && !File.symlink?(File.join(folder, it))) }
        remove_empty_folders(folder) if kept.empty?

        Outcome.new(folder:, written: [], unchanged: kept.size, removed:)
      end

      # Saúde's drift check (spec/07 §6): the skill read back against what an install writes now, with nothing written and
      # no link followed:
      #
      # - :present: every file as this install writes it, and the manifest naming each;
      # - :stale: Brain's own, of an earlier install or with a file or the manifest gone, which an install writes again;
      # - :changed: a file the user changed, or one in Brain's place that Brain did not write, which an install refuses;
      # - :missing: none of the skill's files.
      def status
        home = real_home
        folder = File.join(@root ? @root.to_s : File.join(home, relative_folder), NAME)
        inside_home!(folder, home)
        refuse_not_plain(NAME) if File.symlink?(folder) || (File.exist?(folder) && !File.directory?(folder))
        return :missing unless File.directory?(folder)

        files = self.files
        preflight!(folder, home, files)
        manifest = read_manifest(folder)
        states = files.to_h { |path, content| [ path, state(folder, path, content, manifest) ] }.values

        if states.intersect?(%i[ changed foreign ]) then :changed
        elsif states.all?(:new) then :missing
        elsif states.all?(:same) && files.all? { |path, content| manifest[path] == digest(content) } then :present
        else :stale
        end
      rescue SystemCallError
        raise Failure.new("validation", "A pasta da skill em #{Terminal.clean(folder.to_s)} não se lê.")
      end

      # What the skill folder holds, by path inside it: the SKILL.md (its head naming this install's MCP server and CLI
      # command, B-10), each prompt, the extraction templates, and the extensions' skills, which the SKILL.md points to when
      # there is any (`extensions`).
      def files(extensions: @extensions.to_h.any?)
        prompts = SkillPack.prompts
        index = prompts.map { "- `prompts/#{it.name}.md`: #{it.description}" }
        head = SkillPack.skill_head.gsub("{{servidor}}", NAME).gsub("{{comando}}", Brain::Launcher::Instance::COMMAND)
        index += [ "", "As skills das extensões ligadas estão em `extensions/index.md`, que diz de qual extensão é cada uma." ] if extensions
        skill = [ head.rstrip, "", *index, "", SkillPack.rules.rstrip, "" ].join("\n")

        { "SKILL.md" => skill }
          .merge(prompts.to_h { [ "prompts/#{it.name}.md", it.body ] })
          .merge(SkillPack.extraction_templates.to_h { |kind, text| [ "templates/extraction/#{kind}.md", text ] })
          .merge(@extensions.to_h)
          .each_key { raise Failure.new("unexpected", "A skill desta instalação tem um arquivo de nome inválido.") unless RELATIVE.match?(it) }
      end

      private
        def relative_folder
          AGENTS.fetch(@agent.to_s) do
            raise Failure.new("usage", "Diga o agente com --agent: #{AGENTS.keys.join(", ")}.")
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

        # The digests of what Brain wrote, or none when there is no manifest or it does not read.
        def read_manifest(folder)
          path = File.join(folder, MANIFEST)
          return {} unless File.file?(path) && !File.symlink?(path)

          files = JSON.parse(File.read(path, encoding: Encoding::UTF_8))["files"]
          files.is_a?(Hash) ? files.select { |key, value| key.is_a?(String) && value.is_a?(String) } : {}
        rescue JSON::ParserError, SystemCallError, NoMethodError
          {}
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

        # The manifest, then every folder below the skill folder that is empty (the deepest first), then the skill folder
        # itself when empty: Brain's own folders. Never the skills folder above it, nor the agent's own folder, which the
        # owner may have had before Brain. A link is never followed, nor removed.
        def remove_empty_folders(folder)
          manifest = File.join(folder, MANIFEST)
          File.delete(manifest) if File.file?(manifest) && !File.symlink?(manifest)

          real = File.realpath(folder)
          Dir.glob("**/", base: folder).sort_by { -it.count("/") }.each do |relative|
            path = File.join(folder, relative.chomp("/"))
            Dir.rmdir(path) if !File.symlink?(path) && File.directory?(path) && own?(path, real) && Dir.empty?(path)
          end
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
            Dir.mkdir(path, 0o755) unless File.exist?(path) || File.symlink?(path)
            inside!(path, home)
          end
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
