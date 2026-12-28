require "test_helper"
require "support/package_fixtures"
require "support/demo_fixtures"
require "open3"

# The agent kit's three subcommands (N-03, spec/11 §10, P7-04), by the real CLI in a process of its own: with no Brain running, and never
# reading or writing the folder that stands for the owner's data.
class ExtensionKitTest < ActiveSupport::TestCase
  include PackageFixtures
  include DemoFixtures

  CLI = Rails.root.join("bin/brain").to_s
  # The command as `bin/brain` runs it, in a checkout with no built pages, with a temporary folder of the test's own for the demos.
  PREVIEW = <<~RUBY
    require #{Rails.root.join("lib/brain/cli/extension_kit").to_s.inspect}
    Brain::Cli::ExtensionKit.new(base: ARGV[0], built: true).preview(ARGV[1]) { $stdout.puts(JSON.generate(it)); $stdout.flush }
  RUBY

  setup { @owner.join("diario").write("linhas do dono") }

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

  test "refuses a name no extension may have before it writes anything" do
    [ "Forno", "a", "../fora", "forno-demo", "forno/demo", "1forno", "x" * 41, "forno\nx" ].each { assert_equal [ "usage", 1 ], refusal("extensions", "new", it, "--in", @packages.to_s), it }
    assert_empty @packages.children
    assert_equal Brain::Extensions::Manifest::NAME, Brain::Cli::ExtensionKit::NAME
  end

  test "gives a skeleton of any name a sound package, whose page has no width, colour or place of its own" do
    kit = Brain::Cli::ExtensionKit.new
    registry = Brain::Extensions::Registry.new.tap { Brain::Extensions::Loader.new(it).load(Rails.root.join(Brain::Extensions::OFFICIAL)) }
    %w[ massa_madre ab x9 e2e_3 ].push("z" * 40).each do |name|
      folder = kit.new_package(name, inside: @packages.to_s)

      assert_nil Brain::Extensions::Declarative::Check.new(folder, registry:).call.refusal, name
      assert_no_match(/width|largura:|color|class|style/, Pathname(folder).join("screens.yml").read)
    end
  end

  test "judges a package in a process of its own: what it is and what it asks, or the rule it breaks" do
    said = brain("extensions", "validate", Rails.root.join("samples/encomendas").to_s)
    assert_equal [ "encomendas", "/encomendas", [ "Guarda só os registros dela (ENC-)", "Roda 1 rotina" ] ], said["data"].values_at("name", "page", "asks")
    assert_equal Brain::Extensions::Declarative::Package.read(Rails.root.join("samples/encomendas"), reserved: Struct.new(:none) { def method_missing(*) = false; def respond_to_missing?(*) = true }.new).digest, said.dig("data", "digest")

    ran = @base.join("rodou")
    folder = write_package("hostil_demo", files: { "Gemfile" => "File.write(#{ran.to_s.inspect}, 'x')", ".bundle/config" => "x", "config/environment.rb" => "File.write(#{ran.to_s.inspect}, 'x')" })
    assert_equal [ "validation", 4 ], refusal("extensions", "validate", folder.to_s, chdir: folder.to_s)
    assert_not ran.exist?
    assert_equal [ "not_found", 3 ], refusal("extensions", "validate", @packages.join("nada").to_s)
  end

  test "says how it is used when it is asked for less, or for what it has not" do
    [ %w[ extensions ], %w[ extensions new ], %w[ extensions apagar x ], %w[ extensions validate --in ] ].each { assert_equal 1, run_cli(*it).last.exitstatus, it.join(" ") }
    assert_includes run_cli("--help").first, "extensions preview PASTA"
  end

  test "opens a package in a throwaway Brain that goes with the command, however it ends" do
    folder = write_screens
    WebMock.disable!
    out, input = IO.pipe
    child = Process.spawn(cli_env, RbConfig.ruby, "-e", PREVIEW, @base.to_s, folder.to_s, out: input, err: File::NULL, close_others: true)
    input.close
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
    assert_empty Dir.glob(File.join(Dir.tmpdir, "brain-extension-*")).select { File.stat(it).uid == Process.uid && File.mtime(it) > 1.minute.ago }

    Process.kill("KILL", child)
    wait_until("the demo to go with it") { !demo.path.exist? }
  ensure
    WebMock.enable!
    if child
      Process.kill("KILL", child)
      Process.wait(child)
    end
  end

  private
    def run_cli(*arguments, chdir: @base.to_s)
      Open3.capture3(cli_env, RbConfig.ruby, CLI, *arguments, chdir:, unsetenv_others: true)
    end

    # What a terminal has, a key of the owner's and his data folder among it, and no locale.
    def cli_env
      ENV.to_h.slice(*Brain::Demo::Environment::PASSED).merge("PATH" => "/usr/bin:/bin", "HOME" => @base.to_s, "BRAIN_DATA_DIR" => @owner.to_s, "RUBYOPT" => nil, "BUNDLE_GEMFILE" => nil)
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
