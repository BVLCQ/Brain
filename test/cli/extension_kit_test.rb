require "test_helper"
require "support/package_fixtures"
require "support/demo_fixtures"
require "support/reading_package"
require "open3"

# The agent kit's three subcommands (N-03, spec/11 §10, P7-04), by the real CLI in a process of its own: with no Brain running, and never
# reading or writing the folder that stands for the owner's data. What a preview does when its demo fails is asked of a stand-in for the release.
class ExtensionKitTest < ActiveSupport::TestCase
  include PackageFixtures
  include DemoFixtures
  include ReadingPackage

  CLI = Rails.root.join("bin/brain").to_s
  # The command as `bin/brain` runs it, in a checkout with no built pages, with a temporary folder of the test's own for the demos.
  PREVIEW = <<~RUBY
    require #{Rails.root.join("lib/brain/cli/extension_kit").to_s.inspect}
    Brain::Cli::ExtensionKit.new(base: ARGV[0], built: true).preview(ARGV[1]) { $stdout.puts(JSON.generate(it)); $stdout.flush }
  RUBY

  setup do
    @owner.join("diario").write("linhas do dono")
    @home = @base.join("casa").tap(&:mkdir)
  end

  test "writes a skeleton that is sound as it is, in the terminal's folder or the one it is told, and over nothing" do
    said = brain("extensions", "new", "massa_madre", chdir: @packages.to_s)
    folder = @packages.join("massa_madre")
    assert_equal folder.to_s, said.dig("data", "folder")
    assert_equal %w[ commands.yml extension.yml locales locales/pt-BR.yml records.yml screens.yml ], Dir.glob("**/*", base: folder).sort
    assert_no_match(/\{\{/, folder.glob("**/*.yml").map(&:read).join)
    assert(folder.glob("**/*.yml").all? { it.stat.mode & 0o777 == 0o644 })

    folder.join("extension.yml").write("minha")
    assert_equal [ "validation", 4 ], refusal("extensions", "new", "massa_madre", "--in", @packages.to_s)
    assert_equal "minha", folder.join("extension.yml").read
    assert brain("extensions", "new", "outra", "--in", @packages.to_s)["ok"]
  end

  test "keeps a draft where the page follows it, his alone, and takes it back by its name" do
    said = brain("extensions", "new", "massa_madre", "--draft")
    drafts = @owner.join("extensions-drafts")
    assert_equal drafts.realpath.join("massa_madre").to_s, said.dig("data", "folder")
    assert_match(/Criar com seu agente/, run_cli("extensions", "new", "broa_demo", "--draft", "--md").first)
    assert_equal "massa_madre", brain("extensions", "validate", "massa_madre", "--draft").dig("data", "name")

    drafts.chmod(0o755)
    assert_equal [ "not_found", 3 ], refusal("extensions", "validate", "sumiu_demo", "--draft")
    assert_equal 0o700, drafts.stat.mode & 0o777
    [ [ "validate", "../diario" ], [ "validate", drafts.join("massa_madre").to_s ], [ "preview", "a/b" ], [ "new", "../fora" ] ].each { |words| assert_equal [ "usage", 1 ], refusal("extensions", *words, "--draft"), words.join(" ") }
    assert_equal [ "usage", 1 ], refusal("extensions", "new", "forno_demo", "--draft", "--in", @packages.to_s)
    assert_equal %w[ broa_demo massa_madre ], drafts.children.map { it.basename.to_s }.sort

    kept = Extension::Draft::KEPT
    (kept - 2).times { drafts.join("massa#{it}").mkdir }
    assert_equal [ "validation", 4 ], refusal("extensions", "new", "forno_demo", "--draft")
    assert_equal [ kept, "extensions-#{Extension::Draft::FOLDER}" ], [ Brain::Cli::ExtensionKit::DRAFTS_KEPT, Brain::Cli::ExtensionKit::DRAFTS ]
  end

  test "makes no drafts' folder where there is no Brain, nor through a link" do
    nowhere = @base.join("nada")
    out, _, status = run_cli("extensions", "new", "massa_madre", "--draft", "BRAIN_DATA_DIR" => nowhere.to_s)
    assert_equal "unavailable", JSON.parse(out).dig("error", "code"), status.inspect
    assert_not nowhere.exist?

    outside = @base.join("fora").tap(&:mkdir)
    @owner.join("extensions-drafts").make_symlink(outside)
    assert_equal [ "validation", 4 ], refusal("extensions", "new", "massa_madre", "--draft")
    assert_empty outside.children
  end

  test "keeps the drafts of a checkout in its own storage, never in the installed Brain" do
    installed = standard_data_dir.tap(&:mkpath)
    installed.join("diario").write("linhas do dono")
    before = everything_in(@home)
    checkout = copy_of_the_release(@base.join("checkout"))

    out, _, status = run_cli("extensions", "new", "massa_madre", "--draft", **at_home(checkout))
    assert_predicate status, :success?, out
    folder = checkout.join("storage/extensions-drafts/massa_madre")
    assert_equal folder.realpath.to_s, JSON.parse(out).dig("data", "folder")
    # The copy has no Rails to judge with: that it looked at the folder, and what it says of one that is not there, is enough here.
    { "massa_madre" => "unexpected", "sumiu_demo" => "not_found" }.each do |name, code|
      out, = run_cli("extensions", "validate", name, "--draft", **at_home(checkout))
      assert_equal code, JSON.parse(out).dig("error", "code"), name
    end
    FileUtils.mkdir_p(checkout.join("public/assets"))
    out, = run_cli("extensions", "preview", "sumiu_demo", "--draft", **at_home(checkout))
    assert_match(%r{#{Regexp.escape(checkout.realpath.to_s)}/storage/extensions-drafts/sumiu_demo}, JSON.parse(out).dig("error", "message"))
    assert_equal before, everything_in(@home)
  end

  test "keeps the drafts of an installed release in the installed Brain, also when no wrapper named it" do
    installed = standard_data_dir.tap(&:mkpath)
    release = copy_of_the_release(@base.join("disco/releases/3.0.0"))
    app = @home.join(".local/share/brain-app").tap { it.dirname.mkpath && it.make_symlink(@base.join("disco")) }
    app.join("current").make_symlink(release)

    out, _, status = run_cli("extensions", "new", "massa_madre", "--draft", **at_home(app.join("current")))
    assert_predicate status, :success?, out
    assert_equal installed.realpath.join("extensions-drafts/massa_madre").to_s, JSON.parse(out).dig("data", "folder")
    assert_empty release.join("storage").children
  end

  # Issue 288: a native extension is code, so it is run to know, and never in this process, nor with what this process has.
  test "loads a native extension in a process of its own, with nothing of the owner's, and says what that does not promise" do
    ran = @base.join("rodou")
    dir = write_code("forno_demo", "File.write(#{ran.to_s.inspect}, [ Process.pid, ENV.to_h, begin; TCPSocket.new('127.0.0.1', 9); rescue => e; e.class.name; end ].to_json)")
    before = everything_in(dir)

    out, err, status = run_cli("extensions", "validate", dir.to_s, "ANTHROPIC_API_KEY" => "do-dono") # secret-scan: allow
    assert_predicate status, :success?, out
    said = JSON.parse(out)
    assert_equal [ "native", "forno_demo", "Forno de lenha", "1.0.0" ], said["data"].values_at("kind", "name", "title", "version")
    assert_match(/O código de “Forno de lenha” 1\.0\.0 carrega.*Isto não confere: se ela é segura.*API pública.*migrações/, said["summary"])
    assert_match(/o código dela vai rodar agora, como você.*pode alcançar os seus arquivos e a rede.*Rode só código seu ou em que você confia/, err)
    assert_no_match(/sem rede|sem os dados/, err + said["summary"])

    _, environment, network = JSON.parse(ran.read)
    assert_not environment.key?("ANTHROPIC_API_KEY")
    assert_not_includes environment.values.join("\n"), @owner.to_s
    assert_not_equal @base.to_s, environment["HOME"], "his own home is not the check's"
    assert_not File.exist?(environment["HOME"]), "a home made for the check, and gone with it"
    assert_equal "Brain::NativeExtensions::Offline::Refused", network
    assert_equal before, everything_in(dir)
  end

  test "says why a native extension does not load, in the words of Modo desenvolvedor, and outlives it" do
    ran = @base.join("rodou")
    dir = write_code("forno_demo", "File.write(#{ran.to_s.inspect}, Process.pid.to_s); raise \"\\e[2Jfalta lenha em #{@base}/forno/a.rb\"")

    refused = assert_raises(Brain::Cli::Failure) { Brain::Cli::ExtensionKit.new.validate(dir.to_s) }
    assert_match(/\ANão carregou\. Erro: RuntimeError: .*falta lenha em a\.rb \(forno_demo\/lib\/forno_demo\/engine\.rb:1/, refused.message)
    assert_no_match(/\e/, refused.message)
    assert_not_equal Process.pid, ran.read.to_i
    assert_not Object.const_defined?(:FornoDemo)
  end

  test "says a file of YAML that does not read in his language, and not in the reader's" do
    dir = write_code("forno_demo", "require 'yaml'; YAML.load_file(File.expand_path('../../forno.yml', __dir__))")
    dir.join("forno.yml").write("a: [\n")

    refused = assert_raises(Brain::Cli::Failure) { Brain::Cli::ExtensionKit.new.validate(dir.to_s) }
    assert_equal "Não carregou. O arquivo “forno.yml” não se lê como YAML. Confira nele os espaços do começo da linha, os dois-pontos, as chaves e as aspas.", refused.message
  end

  # An agent's tool call is cut long before the check's own limit, and an extension that hangs is what it was asked about.
  test "leaves nothing of a hung extension running when it is interrupted, told to end, or killed" do
    { INT: 130, TERM: 143, KILL: nil }.each do |signal, code|
      hung = nil
      mark = @base.join("rodou-#{signal}")
      dir = write_code("forno_demo", "File.write(#{mark.to_s.inspect}, Process.pid.to_s); loop { }")
      log = @base.join("dito-#{signal}")
      command = Process.spawn(cli_env, RbConfig.ruby, CLI, "extensions", "validate", dir.to_s, chdir: @base.to_s, unsetenv_others: true, pgroup: true, in: File::NULL, out: log.to_s, err: [ :child, :out ])
      assert 600.times.any? { mark.size? || (sleep 0.2; false) }, "the extension never ran: #{log.read}"

      hung = mark.read.to_i
      Process.kill(signal, signal == :INT ? -command : command)
      status = Process.wait2(command).last

      assert_equal [ code, (9 unless code) ], [ status.exitstatus, status.termsig ], "#{signal}: #{log.read}"
      assert 100.times.any? { !Brain::Updater::Liveness.alive?(hung) || (sleep 0.1; false) }, "#{signal}: #{hung} still runs"
      next unless code

      assert_match(/Interrompido\.\z/, log.read.strip)
      assert_no_match(/extension_kit\.rb|bin\/brain:/, log.read, "no backtrace")
      assert_empty @base.glob("brain-{extension,native}-*"), "nor a scratch folder"
    ensure
      Process.kill(:KILL, hung) if hung && Brain::Updater::Liveness.alive?(hung) # a red test leaves none either
    end
  end

  test "runs nothing of a native folder that Brain would not load, nor of a package with code in it, nor for a preview" do
    ran = @base.join("rodou")
    code = "File.write(#{ran.to_s.inspect}, 'x')"
    told = []
    refuse = ->(dir, **options) { assert_raises(Brain::Cli::Failure) { Brain::Cli::ExtensionKit.new(built: true).public_send(options[:do] || :validate, dir.to_s, **options.except(:do)) }.message }

    { "Gemfile" => /gems novas/, "lib/forno_demo/engine.rb" => /Falta o engine/, "extension.yml" => /não tem o manifesto/ }.each do |file, why|
      dir = write_code("forno_demo", code)
      dir.join(file).then { file == "Gemfile" ? it.write("x") : it.delete }
      assert_match why, refuse.(dir, native: -> { told << file }), file
    end
    dir = write_code("forno_demo", code)
    dir.join("fora.rb").make_symlink(@owner.join("diario"))
    assert_match(/atalho/, refuse.(dir, native: -> { told << "link" }))
    assert_match(/Esta é nativa/, refuse.(write_code("forno_demo", code), do: :preview))

    both = write_code("forno_demo", code)
    whole = both.join("extension.yml").read
    [ "#{whole}declarative: {}\n", YAML.load(whole).merge("declarative" => {}).to_json, "#{whole}\"declar\\u0061tive\": {}\n", "#{whole}? declarative\n: {}\n" ].each do |manifest|
      both.join("extension.yml").write(manifest)
      assert_match(/algo que não pode ter: “lib”/, refuse.(both, native: -> { told << "both" }), manifest)
    end

    { "#{whole}x: [\n" => /deixa de se ler como YAML na linha 7/, "#{whole}category: 2026-01-01\n" => /na linha 6, um valor que não é texto/, "#{whole}forno: 1\n" => /campo forno do manifesto não serve: o Brain não conhece/,
      whole.sub("forno_demo", "outro_demo") => /outro nome que o do manifesto/ }.each do |manifest, why|
      both.join("extension.yml").write(manifest)
      assert_match why, refuse.(both, native: -> { told << why })
    end
    both.join("extension.yml").delete
    both.join("extension.yml").make_symlink(@owner.join("manifesto.yml").tap { it.write(whole) })
    assert_match(/“extension\.yml”.*(?:atalho|link)/, refuse.(both, native: -> { told << "a linked manifest" }))
    assert_empty told
    assert_not ran.exist?
  end

  test "refuses a name no extension may have before it writes anything" do
    [ "Forno", "a", "../fora", "forno-demo", "forno/demo", "1forno", "x" * 41, "forno\nx", "pagina_html", "forné" ].each { assert_equal [ "usage", 1 ], refusal("extensions", "new", it, "--in", @packages.to_s), it }
    assert_empty @packages.children
    assert_equal Brain::Extensions::Manifest::NAME, Brain::Cli::ExtensionKit::NAME
  end

  test "simulates nothing: each of the three is refused with --dry-run, and nothing is written" do
    folder = write_package
    { "new" => "massa_madre", "validate" => folder.to_s, "preview" => folder.to_s }.each do |verb, target|
      assert_equal [ "usage", 1 ], refusal("extensions", verb, target, "--dry-run", chdir: @packages.to_s), verb
    end
    assert_equal [ folder ], @packages.children
  end

  test "works in a folder with an accent, whatever the terminal's locale" do
    shelf = @packages.join("Pães da manhã").tap(&:mkdir)
    { "--in" => [ "extensions", "new", "massa_madre", "--in", shelf.to_s ], "here" => [ "extensions", "new", "broa" ] }.each do |how, words|
      out, _, status = run_cli(*words, chdir: shelf.to_s, "LC_ALL" => "C")
      assert_predicate status, :success?, how
      assert_equal shelf.join(words[2]).to_s, JSON.parse(out).dig("data", "folder"), how
    end
    out, = run_cli("extensions", "validate", "massa_madre", chdir: shelf.to_s, "LC_ALL" => "C")
    assert_equal "massa_madre", JSON.parse(out).dig("data", "name")
  end

  test "gives a skeleton of any name a sound package, whose page has no width, colour or place of its own" do
    kit = Brain::Cli::ExtensionKit.new
    %w[ massa_madre ab x9 e2e_3 no on yes true false null ].push("z" * 40).each do |name|
      registry = Brain::Extensions::Registry.new.tap { Brain::Extensions::Loader.new(it).load(Rails.root.join(Brain::Extensions::OFFICIAL)) }
      folder = kit.new_package(name, inside: @packages.to_s)

      assert_nil Brain::Extensions::Declarative::Check.new(folder, registry:).call.refusal, name
      assert_no_match(/width|largura:|color|class|style/, Pathname(folder).join("screens.yml").read)
    end
  end

  test "judges a package in a process of its own: what it is and what it asks, or the rule it breaks" do
    # A copy of his own: CI's checkout is open to anybody, which the validation refuses.
    sample = @base.join("encomendas").tap { FileUtils.cp_r(Rails.root.join("samples/encomendas"), it) && FileUtils.chmod_R("go-w", it) }
    said = brain("extensions", "validate", sample.to_s)
    assert_equal [ "encomendas", "/encomendas", [ "Guarda só os registros dela (ENC-)", "Roda 1 rotina" ] ], said["data"].values_at("name", "page", "asks")
    assert_equal Brain::Extensions::Declarative::Package.read(sample, reserved: Struct.new(:none) { def method_missing(*) = false; def respond_to_missing?(*) = true }.new).digest, said.dig("data", "digest")

    reading = write_reading(screens: { **SCREENS, "pages" => { "person" => "gerar" } })
    assert_includes brain("extensions", "validate", reading.to_s).dig("data", "asks"), "Põe um botão na página de cada pessoa", "its author's agent is told what he will be"

    ran = @base.join("rodou")
    folder = write_package("hostil_demo", files: { "Gemfile" => "File.write(#{ran.to_s.inspect}, 'x')", ".bundle/config" => "x", "config/environment.rb" => "File.write(#{ran.to_s.inspect}, 'x')" })
    assert_equal [ "validation", 4 ], refusal("extensions", "validate", folder.to_s, chdir: folder.to_s)
    assert_not ran.exist?
    assert_equal [ "not_found", 3 ], refusal("extensions", "validate", @packages.join("nada").to_s)
  end

  test "judges with a key of its own for the once, and never the one Rails would leave in a file of the release" do
    release = stand_in(check: <<~RUBY)
      require "json"
      File.write(ARGV[1], JSON.generate(ok: true, package: ENV.to_h))
    RUBY
    told = Array.new(2) { Brain::Cli::ExtensionKit.new(release:).validate(@packages.to_s) }

    assert_equal 2, told.map { it.fetch("SECRET_KEY_BASE") }.grep(/\A\h{128}\z/).uniq.size
assert(told.none? { it.key?("SECRET_KEY_BASE_DUMMY") })
  end

  test "says that a preview never opened, whatever way it ended, with the end of its log" do
    error = assert_raises(Brain::Cli::Failure) { preview_of('puts "um", "\e[31mdisco cheio\e[0m"') }
    assert_equal "unexpected", error.code
    assert_equal "A prévia não abriu: parou em começar.\num\ndisco cheio", error.message

    error = assert_raises(Brain::Cli::Failure) { preview_of('say(state: "failed", step: "database"); exit 1') }
    assert_match(/parou em database/, error.message)
  end

  test "offers no link to a preview that is closing, nor to one whose data went meanwhile" do
    assert_equal 1, preview_of('ready; used; File.unlink(File.join(FOLDER, "open")); File.unlink(CODE); sleep 1').size
    assert_equal 1, preview_of('ready; used; FileUtils.rm_r(File.join(FOLDER, "data")); $stdin.read').size
  end

  test "says how it is used when it is asked for less, or for what it has not" do
    [ %w[ extensions ], %w[ extensions new ], %w[ extensions apagar x ], %w[ extensions validate --in ] ].each { assert_equal 1, run_cli(*it).last.exitstatus, it.join(" ") }
    assert_includes run_cli("--help").first, "extensions preview PASTA"
  end

  test "opens a package in a throwaway Brain that goes with the command, however it ends" do
    out, child = open_preview
    first = Timeout.timeout(300) { JSON.parse(out.gets) }
    demo = demo_folders.sole

    entered = get(first["link"])
    cookie = entered["set-cookie"].split(";").first
    page = get(first["page"], "Cookie" => cookie)
    assert_equal "200", page.code
    shown = Nokogiri::HTML(page.body.force_encoding("UTF-8"))
    assert_equal [ "“Demo pedidos_demo”", 1 ], [ shown.at("h1").text.strip, shown.css("main [name=cliente]").size ]
    assert_equal "401", get(first["page"]).code, "only the link signs in"
    assert_not_equal first["link"], Timeout.timeout(30) { JSON.parse(out.gets) }["link"], "one was used, so there is another"
    assert_equal [ @owner.join("diario") ], @owner.children
    assert_empty @base.glob("brain-extension-*")

    Process.kill("KILL", child)
    wait_until("the demo to go with it") { !demo.path.exist? }
  ensure
    let_go(child)
  end

  test "ends well when he closes the preview on its own page" do
    out, child = open_preview
    first = Timeout.timeout(300) { JSON.parse(out.gets) }
    demo = demo_folders.sole
    cookie = get(first["link"])["set-cookie"].split(";").first
    Timeout.timeout(30) { out.gets }
    page = get(first["page"], "Cookie" => cookie)
    form = Nokogiri::HTML(page.body).at("[data-demo-band] form")
    cookie = page["set-cookie"].split(";").first if page["set-cookie"]
    closed = Net::HTTP.post(URI.join(first["page"], form["action"]), URI.encode_www_form(form.css("input[name]").map { [ it["name"], it["value"] ] }), "Cookie" => cookie)
    assert_equal "200", closed.code

    _, status = Timeout.timeout(60) { Process.wait2(child) }
    child = nil
    assert_predicate status, :success?
    assert_nil out.gets, "no other link"
    assert_not demo.path.exist?
  ensure
    let_go(child)
  end

  private
    # The real preview, in a process of its own: what it says, and its number.
    def open_preview
      WebMock.disable!
      out, input = IO.pipe
      child = Process.spawn(cli_env, RbConfig.ruby, "-e", PREVIEW, @base.to_s, write_screens.to_s, out: input, err: @base.join("said").to_s, close_others: true)
      input.close
      [ out, child ]
    end

    def let_go(child)
      WebMock.enable!
      if child
        Process.kill("KILL", child)
        Process.wait(child)
      end
    end

    # A release whose judge and whose demo are these few lines.
    def stand_in(check: %(require "json"; Dir.mkdir(ARGV[2]); File.write(ARGV[1], JSON.generate(ok: true, package: { page: "/forno", missing: [] }))), demo: "")
      @base.join("release-#{SecureRandom.hex(4)}").tap do |release|
        release.join("bin").mkpath
        release.join("bin/brain-extension-check").write(check)
        release.join("bin/brain-demo").write(demo)
      end.to_s
    end

    # The links that a preview gave, whose demo does this.
    def preview_of(life)
      demo = <<~RUBY
        require "json"
        require "fileutils"
        exit if ARGV[0] == "sweep"
        $stdout.sync = true
        FOLDER = ARGV[1]
        CODE = File.join(FOLDER, "data/launch-code")
        def say(**status) = File.write(File.join(FOLDER, "status.json"), JSON.generate(status))
        def ready = Dir.mkdir(File.join(FOLDER, "data")) && say(state: "ready", port: 9, ends_at: 0)
        def used = (sleep 0.05 until File.exist?(CODE))
        #{life}
      RUBY
      [].tap { |links| Brain::Cli::ExtensionKit.new(release: stand_in(demo:), base: @base.to_s, built: true).preview(@packages.to_s) { links << it } }
    end

    def run_cli(*arguments, chdir: @base.to_s, cli: CLI, **told)
      Open3.capture3(cli_env.merge(told), RbConfig.ruby, cli, *arguments, chdir:, unsetenv_others: true)
    end

    # The command of that release, in a terminal of the scratch home where nothing names a data folder.
    def at_home(release) = { cli: release.join("bin/brain").to_s, "HOME" => @home.to_s, "BRAIN_DATA_DIR" => nil }

    # The command with what it loads, elsewhere: this checkout's own storage is not a test's to write in.
    def copy_of_the_release(place)
      place.join("storage").mkpath
      %w[ bin lib ].each { FileUtils.cp_r(Rails.root.join(it), place) }
      place
    end

    # A native extension in a folder of its author's: `code` runs as its engine is required.
    def write_code(name, code)
      dir = @packages.join(name)
      FileUtils.rm_rf(dir)
      dir.join("lib", name).mkpath
      dir.join("extension.yml").write({ "name" => name, "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "title" => "Forno de lenha" }.to_yaml)
      dir.join("lib", name, "engine.rb").write("#{code}\nmodule #{name.camelize}\n  class Engine < ::Rails::Engine\n    def self.register_points(ext)\n    end\n  end\nend\n")
      dir
    end

    def standard_data_dir = Brain::Launcher::Instance.new(env: {}, home: @home).data_dir
    def everything_in(folder) = folder.glob("**/*", File::FNM_DOTMATCH).to_h { [ it.to_s, (it.read if it.file?) ] }

    # What a terminal has, a key of the owner's and his data folder among it, and no locale.
    def cli_env
      ENV.to_h.slice(*Brain::Demo::Environment::PASSED).merge("PATH" => "/usr/bin:/bin", "HOME" => @base.to_s, "TMPDIR" => @base.to_s, "BRAIN_DATA_DIR" => @owner.to_s, "RUBYOPT" => nil, "BUNDLE_GEMFILE" => nil)
    end

    def brain(...)
      out, _, status = run_cli(...)
      assert_predicate status, :success?, out
      JSON.parse(out)
    end

    def refusal(...)
      out, _, status = run_cli(...)
      [ JSON.parse(out).dig("error", "code"), status.exitstatus ]
    end

    def get(address, headers = {})
      uri = URI(address)
      Net::HTTP.start(uri.host, uri.port, read_timeout: 60) { it.get(uri.request_uri, headers) }
    end
end
