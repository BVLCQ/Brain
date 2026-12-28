# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "rbconfig"
require "tmpdir"
require_relative "failure"
require_relative "terminal"
require_relative "../demo/environment"
require_relative "../demo/folder"
require_relative "../demo/leash"
require_relative "../launcher/handoff"

module Brain
  module Cli
    # The agent kit's three subcommands (N-03, spec/11 §10, P7-04): `brain extensions new`, `validate` and `preview`. None asks the
    # Brain that is running anything, nor reads or writes a data folder of the owner's: `new` copies a skeleton, `validate` has a process
    # of this release judge the folder (bin/brain-extension-check), and `preview` opens a throwaway demo with it (bin/brain-demo).
    #
    # Plain Ruby, no Rails, for macOS, Linux and WSL: bin/brain loads it with the standard library alone.
    class ExtensionKit
      SKELETON = File.expand_path("../extension_skeleton", __dir__)
      RELEASE = File.expand_path("../../..", __dir__)
      # Brain::Extensions::Manifest::NAME, which is not loaded here (ExtensionKitTest holds them equal).
      NAME = /\A[a-z][a-z0-9_]{1,39}\z/
      CHECK_TIME = 180
      POLL = 0.25
      # Whose demos these are (Demo::Folder.key): the previews', never a Brain's own.
      KEY = Digest::SHA256.hexdigest("brain extensions preview")[0, 12]

      # `built` says whether the release has the pages' styles and scripts, which a checkout may not.
      def initialize(release: RELEASE, base: Dir.tmpdir, ruby: RbConfig.ruby, built: File.directory?(File.join(release, "public/assets")))
        @release, @base, @ruby, @built = release, base, ruby, built
      end

      # A folder with a package that is sound as it is, in `inside`: the folder's path.
      def new_package(name, inside: Dir.pwd)
        raise Failure.new("usage", "Diga o nome da extensão: de 2 a 40 letras minúsculas sem acento, números e _, começando por uma letra.") unless NAME.match?(name.to_s)

        folder = File.join(File.expand_path(inside), name)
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

      # What the package is, or a refusal in Brain's words.
      def validate(path)
        Dir.mktmpdir("brain-extension-") { |scratch| judge(path, scratch) }
      end

      # Opens it in a demo of its own and stays until the demo ends: when this process is told to, or dies, or the demo's time is up.
      # Yields a link that signs in, good once, and another each time one was used.
      def preview(path, &)
        raise Failure.new("unavailable", "Esta cópia do Brain não tem as páginas montadas, de que a prévia precisa.") unless @built

        # The scratch folder is gone before the demo opens, so a preview that is killed leaves the demo's folder alone, which goes by itself.
        opened = Dir.mktmpdir("brain-extension-") do |scratch|
          copy = File.join(scratch, "copy")
          package = judge(path, scratch, copy:)
          raise Failure.new("validation", "A prévia só tem o que vem com o Brain, e esta extensão precisa de: #{package["missing"].join(", ")}.") if package["missing"].any?

          folder, lock = Demo::Folder.create(base: @base, key: KEY)
          FileUtils.cp_r(copy, folder.package)
          [ package, folder, lock ]
        end
        show(*opened, &)
      end

      private
        def make_folder(folder)
          Dir.mkdir(folder, 0o755)
        rescue Errno::EEXIST
          raise Failure.new("validation", "Já existe #{Terminal.clean(folder)}. Nada foi escrito.")
        rescue SystemCallError => error
          raise Failure.new("validation", "Não consegui criar #{Terminal.clean(folder)} (#{error.class.name}).")
        end

        def judge(path, scratch, copy: nil)
          folder = File.expand_path(path)
          raise Failure.new("not_found", "Não há uma pasta em #{Terminal.clean(folder)}.") unless File.directory?(folder)

          answer = ask(folder, scratch, copy)
          raise Failure.new("validation", answer["refusal"].to_s) unless answer["ok"]

          answer.fetch("package")
        end

        # The environment is named whole: nothing of the terminal's, no key, token or data folder, reaches the process.
        def ask(folder, scratch, copy)
          answer, data = File.join(scratch, "answer.json"), File.join(scratch, "data")
          Dir.mkdir(data, 0o700)
          environment = Brain::Demo::Environment.passed.merge("HOME" => scratch, "TMPDIR" => scratch, "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => data, "BOOTSNAP_CACHE_DIR" => File.join(scratch, "cache"), "SECRET_KEY_BASE_DUMMY" => "1")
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
          until @ending || (gone = Process.wait(@child, Process::WNOHANG))
            said = folder.status
            code = offer(folder, said, package, code) { yield it } if said["state"] == "ready"
            sleep POLL
          end
          @child = nil if gone
          raise Failure.new("unexpected", "A prévia não abriu: parou em #{said&.fetch("step", nil) || "começar"}.") if gone && folder.status["state"] == "failed"
        ensure
          before&.each { |signal, handler| trap(signal, handler || "DEFAULT") }
        end

        Door = Data.define(:data_dir, :launch_code_path, :base_url)
        private_constant :Door

        def offer(folder, said, package, code)
          handoff = Launcher::Handoff.new(Door.new(folder.data, folder.data.join("launch-code"), "http://127.0.0.1:#{said.fetch("port")}"))
          return code if code && !handoff.redeemed?(code)

          handoff.mint.tap do |fresh|
            yield({ "link" => handoff.link(fresh), "page" => ("http://127.0.0.1:#{said.fetch("port")}#{package["page"]}" if package["page"]), "ends_at" => Time.at(said.fetch("ends_at")).strftime("%H:%M") }.compact)
          end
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
