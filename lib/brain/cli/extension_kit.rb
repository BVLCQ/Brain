# frozen_string_literal: true

require "fileutils"
require "json"
require "rbconfig"
require "securerandom"
require "tmpdir"
require "yaml"
require_relative "failure"
require_relative "terminal"
require_relative "../demo/environment"
require_relative "../demo/folder"
require_relative "../demo/leash"
require_relative "../launcher/handoff"

module Brain
  module Cli
    # The agent kit's three subcommands (N-03, spec/11 §10, P7-04): `brain extensions new`, `validate` and `preview`. None asks the
    # Brain that is running anything: `new` copies a skeleton, `validate` has a process of this release judge the folder
    # (bin/brain-extension-check), and `preview` opens a throwaway demo with it (bin/brain-demo). Of a data folder they touch nothing but the
    # drafts, and those only with `--draft`: `extensions-drafts/` of this release's own Brain (`data_dir`), where `new` makes the folder and the
    # draft, and the other two find one by its name.
    #
    # Plain Ruby, no Rails, for macOS, Linux and WSL: bin/brain loads it with the standard library alone.
    class ExtensionKit
      SKELETON = File.expand_path("../extension_skeleton", __dir__)
      RELEASE = File.expand_path("../../..", __dir__)
      # Brain::Extensions::Manifest::NAME, which is not loaded here (ExtensionKitTest holds them equal).
      NAME = /\A[a-z][a-z0-9_]{1,39}\z/
      # Extension::Draft's, which is not loaded here either: the folder of the drafts, beside the packages', and how many it takes.
      DRAFTS = "extensions-drafts"
      DRAFTS_KEPT = 10
      CHECK_TIME = 180
      POLL = 0.25
      MANIFEST_READ = 256 * 1024
      # What the check of a native does not promise, in the answer itself.
      NOT_CHECKED = [
        "se ela é segura: ligada, o código dela roda dentro do Brain, com acesso a tudo, e as garantias ficam suspensas",
        "se ela usa o que não é da API pública do Brain, ou muda o código dele",
        "as migrações, os dados e a rede: a checagem não teve nenhum dos três, nem fez a checagem que ela mesma declara"
      ].freeze
      # Whose demos these are (Demo::Folder.key): the previews', never a Brain's own.
      KEY = Demo::Folder::COMMAND

      # `built` says whether the release has the pages' styles and scripts, which a checkout may not.
      def initialize(release: RELEASE, base: Dir.tmpdir, ruby: RbConfig.ruby, built: File.directory?(File.join(release, "public/assets")))
        @release, @base, @ruby, @built = release, base, ruby, built
      end

      # The data folder of the Brain this release is of: the one named to it, as the installed command always does; the installed Brain's for a
      # release in its app folder; and for a checkout, its own storage/, which its page reads (NativeExtensions.data_dir).
      def data_dir(instance)
        named = !instance.env["BRAIN_DATA_DIR"].to_s.empty?
        (named || within?(instance.app_dir) ? instance.data_dir : File.join(@release, "storage")).to_s
      end

      # The folder of the drafts of the Brain whose data is in `data_dir` (P7-06d), which Criar com seu agente follows: made here, his alone, and never
      # through a link. With no Brain there, nothing is made.
      def drafts(data_dir)
        unless File.directory?(data_dir)
          raise Failure.new("unavailable", "Não achei os dados do Brain em #{Terminal.clean(data_dir.to_s)}, e é junto deles que ficam os rascunhos. Sem --draft, trabalhe numa pasta sua.")
        end

        folder = File.join(File.realpath(data_dir), DRAFTS)
        begin
          Dir.mkdir(folder, 0o700)
        rescue Errno::EEXIST
          stat = File.lstat(folder)
          raise Failure.new("validation", "A pasta dos rascunhos não é uma pasta deste usuário. Nada foi escrito.") unless stat.directory? && stat.uid == Process.uid

          File.chmod(0o700, folder)
        end
        folder
      rescue SystemCallError => error
        raise Failure.new("validation", "Não consegui abrir a pasta dos rascunhos (#{error.class.name}).")
      end

      # The draft of this name.
      def draft(name, data_dir)
        raise Failure.new("usage", "Com --draft, diga o nome do rascunho, e não um caminho.") unless NAME.match?(utf8(name.to_s).scrub)

        File.join(drafts(data_dir), name)
      end

      # A new one there, while there is room.
      def new_draft(name, data_dir)
        inside = drafts(data_dir)
        if Dir.children(inside).count { NAME.match?(utf8(it).scrub) } >= DRAFTS_KEPT
          raise Failure.new("validation", "Já há #{DRAFTS_KEPT} rascunhos. Peça ao dono para apagar, na página Criar com seu agente, os que ele não usa. Nada foi escrito.")
        end

        new_package(name, inside:)
      end

      # A folder with a package that is sound as it is, in `inside`: the folder's path.
      def new_package(name, inside: Dir.pwd)
        name = utf8(name.to_s)
        # The skeleton's type has its name too, and none of a package's names ends in html (Declarative::Part::NAME).
        unless name.valid_encoding? && NAME.match?(name) && !name.end_with?("html")
          raise Failure.new("usage", "Diga o nome da extensão: de 2 a 40 letras minúsculas sem acento, números e _, começando por uma letra e sem terminar em html.")
        end

        folder = File.join(absolute(inside), name)
        make_folder(folder)
        words = { "nome" => name, "titulo" => name.tr("_", " ").capitalize, "prefixo" => name.delete("^a-z").ljust(5, "x")[0, 5].upcase }
        Dir.glob("**/*.yml", base: SKELETON).sort.each do |file|
          text = File.read(File.join(SKELETON, file), encoding: Encoding::UTF_8).gsub(/\{\{(\w+)\}\}/) { words.fetch($1) }
          FileUtils.mkdir_p(File.dirname(File.join(folder, file)), mode: 0o755)
          # Never writable by another, whatever the umask: Brain refuses a package that is.
          File.write(File.join(folder, file), text, mode: File::WRONLY | File::CREAT | File::EXCL, perm: 0o644)
        end
        folder
      end

      # What the package is, or a refusal in Brain's words. A native extension, which is code (spec/11 §8), is said before it runs (`native`), because
      # the only way to know whether it loads is to run it: a throwaway process does, and never this one.
      def validate(path, native: -> { })
        Dir.mktmpdir("brain-extension-") do |scratch|
          folder = existing(path)
          next judge(folder, scratch) unless native?(folder)

          load_native(folder, File.realpath(scratch), native)
        end
      end

      # Opens it in a demo of its own and stays until the demo ends: when this process is told to, or dies, or the demo's time is up.
      # Yields a link that signs in, good once, and another each time one was used.
      def preview(path, &)
        raise Failure.new("unavailable", "Esta cópia do Brain não tem as páginas montadas, de que a prévia precisa.") unless @built

        # The scratch folder is gone before the demo opens, so a preview that is killed leaves the demo's folder alone, which goes by itself.
        opened = Dir.mktmpdir("brain-extension-") do |scratch|
          copy, folder = File.join(scratch, "copy"), existing(path)
          raise Failure.new("validation", "A prévia é só de uma extensão declarativa. Esta é nativa: o dono a liga em Modo desenvolvedor, no Brain dele.") if native?(folder)

          package = judge(folder, scratch, copy:)
          raise Failure.new("validation", "A prévia só tem o que vem com o Brain, e esta extensão precisa de: #{package["missing"].join(", ")}.") if package["missing"].any?

          folder, lock = Demo::Folder.create(base: @base, key: KEY)
          FileUtils.cp_r(copy, folder.package)
          [ package, folder, lock ]
        end
        show(*opened, &)
      end

      private
        # A path as he typed it, whatever the terminal's locale said it is written in (review-pitfalls 39): the names of files are UTF-8
        # on the systems Brain runs on, and one that is not could not be told in the answer.
        def absolute(path)
          File.expand_path(utf8(path), utf8(Dir.pwd)).tap do
            raise Failure.new("usage", "O caminho da pasta tem um nome que não está em UTF-8.") unless it.valid_encoding?
          end
        end

        def utf8(text) = text.dup.force_encoding(Encoding::UTF_8)

        # Whether this release is in that folder, where both really are: `current` is a link to one.
        def within?(folder)
          File.realpath(@release).start_with?(File.join(File.realpath(folder), ""))
        rescue SystemCallError
          false
        end

        def make_folder(folder)
          Dir.mkdir(folder, 0o755)
        rescue Errno::EEXIST
          raise Failure.new("validation", "Já existe #{Terminal.clean(folder)}. Nada foi escrito.")
        rescue SystemCallError => error
          raise Failure.new("validation", "Não consegui criar #{Terminal.clean(folder)} (#{error.class.name}).")
        end

        def existing(path)
          absolute(path).tap { raise Failure.new("not_found", "Não há uma pasta em #{Terminal.clean(it)}.") unless File.directory?(it) }
        end

        # A folder with code and a manifest that declares no package. One that has both is a package with something it may not have, and is
        # read as one, so nothing of it runs.
        def native?(folder)
          manifest = File.join(folder, "extension.yml")
          return false unless File.directory?(File.join(folder, "lib"))

          !File.exist?(manifest) || (File.lstat(manifest).file? && !File.binread(manifest, MANIFEST_READ).to_s.match?(/(?:^|[{,])\s*["']?declarative["']?\s*:/n))
        end

        # The throwaway check of a native (NativeExtensions::Check, `load`), as an update runs it: a process of its own and its group, with a
        # limit, no network, an empty data folder and nothing of the terminal's. It loads a copy, so the author's folder is not written in.
        def load_native(folder, scratch, about_to_run)
          require_relative "../native_extensions"
          name = File.basename(folder)
          problem = NativeExtensions::Folder.new(File.dirname(folder)).alone(name).problem
          raise Failure.new("validation", native_words("problems", problem)) if problem

          about_to_run.call
          root = File.join(scratch, NativeExtensions::FOLDER)
          Dir.mkdir(root, 0o700)
          FileUtils.cp_r(folder, File.join(root, name))
          result = NativeExtensions::Check.new(release: @release, root:, data_dir: scratch, env: native_environment(scratch), timeout: CHECK_TIME, ruby: @ruby).call("load", name)
          raise Failure.new("validation", why_not_loaded(result)) unless result.ok?

          manifest = YAML.safe_load(File.read(File.join(root, name, "extension.yml"), encoding: Encoding::UTF_8))
          { "kind" => "native", "name" => name, "title" => Terminal.clean(manifest["title"] || name)[0, 60], "version" => manifest["version"], "not_checked" => NOT_CHECKED }
        end

        def native_environment(scratch)
          Brain::Demo::Environment.passed.merge("HOME" => scratch, "TMPDIR" => scratch, "RAILS_ENV" => "production", "BOOTSNAP_CACHE_DIR" => File.join(scratch, "cache"),
            "SECRET_KEY_BASE" => SecureRandom.hex(64), "SECRET_KEY_BASE_DUMMY" => nil)
        end

        def why_not_loaded(result)
          return native_words("problems", result.detail) if result.reason == "refused"

          [ native_words("reasons", result.reason), ("Erro: #{Terminal.clean(result.detail)}" if result.detail) ].compact.join(" ")
        end

        # As Modo desenvolvedor says it: the release's own words, read only when there is something to refuse.
        def native_words(kind, key)
          words = YAML.safe_load_file(File.join(@release, "config/locales/pt-BR.yml"), aliases: true).dig("pt-BR", "native_extensions", kind)
          words[key.to_s] || words["unknown"] || "Algo inesperado aconteceu."
        end

        def judge(folder, scratch, copy: nil)
          answer = ask(folder, scratch, copy)
          raise Failure.new("validation", answer["refusal"].to_s) unless answer["ok"]

          answer.fetch("package")
        end

        # The environment is named whole: nothing of the terminal's, no key, token or data folder, reaches the process. The key is one of
        # its own, for this once: Rails' SECRET_KEY_BASE_DUMMY keeps one in a file of the release, where nothing may be written.
        def ask(folder, scratch, copy)
          answer, data = File.join(scratch, "answer.json"), File.join(scratch, "data")
          Dir.mkdir(data, 0o700)
          environment = Brain::Demo::Environment.passed.merge("HOME" => scratch, "TMPDIR" => scratch, "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => data, "BOOTSNAP_CACHE_DIR" => File.join(scratch, "cache"), "SECRET_KEY_BASE" => SecureRandom.hex(64))
          child = Process.spawn(environment, *program("brain-extension-check", folder, answer, *copy), chdir: @release,
            unsetenv_others: true, close_others: true, in: File::NULL, out: File::NULL, err: File::NULL)
          wait_for(child)
          JSON.parse(File.read(answer, encoding: Encoding::UTF_8))
        rescue SystemCallError, JSON::ParserError
          raise Failure.new("unexpected", "O Brain não conseguiu julgar o pacote: o processo que o lê terminou sem resposta.")
        end

        def wait_for(child)
          deadline = clock + CHECK_TIME
          sleep 0.05 until (gone = Process.wait(child, Process::WNOHANG)) || clock > deadline
        ensure
          unless gone
            Process.kill("KILL", child)
            Process.wait(child)
          end
        end

        def show(package, folder, lock)
          stdin, held = IO.pipe
          @child = Process.spawn(Brain::Demo::Environment.supervisor(folder), *program("brain-demo", "preview", folder.path.to_s), chdir: @release,
            unsetenv_others: true, close_others: true, pgroup: true, in: stdin, out: [ folder.log.to_s, File::WRONLY | File::CREAT | File::APPEND, 0o600 ], err: [ :child, :out ], Demo::Leash::LOCK_FD => lock)
          [ stdin, lock ].each(&:close)
          watch(folder, package) { yield it }
        ensure
          # The end of its input is what tells the demo to go, and it is so too when this process is killed.
          [ held, lock ].compact.reject(&:closed?).each(&:close)
          Process.wait(@child) if @child
          sweep if folder.path.exist?
        end

        def watch(folder, package)
          before = %w[ INT TERM HUP ].to_h { |signal| [ signal, trap(signal) { @ending = true } ] }
          code = nil
          until @ending || @over || (gone = Process.wait(@child, Process::WNOHANG))
            said = folder.status
            code = offer(folder, said, package, code) { yield it } if said["state"] == "ready" && !folder.asked_to_close?
            sleep POLL
          end
          @child = nil if gone
          raise never_opened(folder) unless code || @ending
        ensure
          before&.each { |signal, handler| trap(signal, handler || "DEFAULT") }
        end

        # Why, by the last step it told and the end of its log, which goes with its folder.
        def never_opened(folder)
          last = (folder.log.binread if folder.log.file?).to_s.lines.last(5).map { Terminal.clean(it).strip }.reject(&:empty?)
          Failure.new("unexpected", [ "A prévia não abriu: parou em #{folder.status["step"] || "começar"}.", *last ].join("\n"))
        end

        Door = Data.define(:data_dir, :launch_code_path, :base_url)
        private_constant :Door

        def offer(folder, said, package, code)
          handoff = Launcher::Handoff.new(Door.new(folder.data, folder.data.join("launch-code"), "http://127.0.0.1:#{said.fetch("port")}"))
          return code if code && !handoff.redeemed?(code)

          fresh = mint(handoff)
          return code unless fresh

          yield({ "link" => handoff.link(fresh), "page" => ("http://127.0.0.1:#{said.fetch("port")}#{package["page"]}" if package["page"]), "ends_at" => Time.at(said.fetch("ends_at")).strftime("%H:%M") }.compact)
          fresh
        end

        # A code that is gone was used, or went with the demo's data, which closed meanwhile: there is no place for another, so it is over.
        def mint(handoff)
          handoff.mint
        rescue SystemCallError
          @over = true
          nil
        end

        # What a preview that failed left, by the one program that deletes a demo's folder.
        def sweep
          system(Brain::Demo::Environment.passed, *program("brain-demo", "sweep", @base, KEY), unsetenv_others: true, close_others: true, in: File::NULL, out: File::NULL, err: File::NULL)
        end

        # One of the release's own programs, as a list of words: no shell reads it.
        def program(name, *words) = [ @ruby, File.join(@release, "bin", name), *words.map(&:to_s) ]

        def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
