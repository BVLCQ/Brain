require "test_helper"
require "support/package_fixtures"

# What `brain extensions validate` answers of a folder (P7-04, spec/11 §10): the reader every start of Brain asks, and the rules only the
# public catalog has. One refused case per rule, and nothing of the folder runs, is followed or is left registered for the next.
class Brain::Extensions::Declarative::CheckTest < ActiveSupport::TestCase
  include PackageFixtures

  test "takes a sound package, and says what it is and what lies beside it" do
    verdict = check(write_screens)

    assert_nil verdict.refusal
    assert_equal [ "pedidos_demo", [], [] ], [ verdict.package.name, verdict.missing, verdict.litter ]
    assert_equal [ ".DS_Store", "locales/Thumbs.db" ], check(write_screens(files: { ".DS_Store" => "x", "locales/Thumbs.db" => "x" })).litter
  end

  test "refuses a stranger's folder by the reader's own rules, and never waits, follows or runs" do
    outside = @packages.join("segredo.md").tap { it.write("segredo do dono") }
    ran = @packages.join("rodou")
    hostile = {
      /tem um link/ => ->(dir) { dir.join("records.yml").make_symlink(outside) },
      /algo que não pode ter: “run\.rb”/ => ->(dir) { dir.join("run.rb").write("File.write(#{ran.to_s.inspect}, 'x')") },
      /YAML|etiqueta|tag/ => ->(dir) { dir.join("extension.yml").write("--- !ruby/object:Gem::Installer\ni: x\n") },
      /maior|KB/ => ->(dir) { dir.join("extension.yml").write("#" * 70.kilobytes) }
    }
    hostile.each_with_index do |(why, make), index|
      dir = write_package("hostil#{index}_demo").tap(&make)
      refusal = Timeout.timeout(10) { check(dir).refusal }
      assert_match why, refusal
      assert_not_includes refusal, "segredo do dono"
    end

    dir = write_package("cano_demo")
    File.mkfifo(dir.join("records.yml"))
    assert Timeout.timeout(10) { check(dir).refusal }
    assert_not ran.exist?
  end

  test "refuses what only the catalog would, and says which rule" do
    { "version" => [ "01.0.0", /version.*três números/ ], "title" => [ "Fornadas oficial", /title/ ], "requires_brain" => [ ">=3.0#{" " * 60}<4", /requires_brain/ ],
      "reads" => [ %w[ tasks tasks ], /reads/ ] }.each_with_index do |(key, (value, why)), index|
      assert_match why, check(write_package("caso#{index}_demo", manifest: { key => value })).refusal, key
    end

    bare = write_package("mudo_demo")
    bare.join("extension.yml").write(YAML.safe_load(bare.join("extension.yml").read).except("summary").to_yaml)
    assert_match(/summary.*uma linha/, check(bare).refusal)

    program = write_package("programa_demo").tap { it.join("extension.yml").chmod(0o755) }
    assert_match(/marcado como programa: “extension\.yml”/, check(program).refusal)
  end

  test "refuses what no public package may carry, by its kind and never by its words" do
    at = "@"
    { "uma chave privada" => "-----BEGIN RSA #{"PRIVATE"} KEY-----", "token" => "ghp_#{"a" * 36}", "um e-mail" => "fale com caio-demo#{at}forno-demo.com", "um CPF" => "o CPF é #{%w[ 111 222 333 ].join(".")}-44" }.each_with_index do |(kind, slip), index|
      refusal = check(write_package("caso#{index}_demo", body: "Confira os pedidos.\n\n#{slip}")).refusal

      assert_includes refusal, kind
      assert_not_includes refusal, slip
    end
    assert_nil check(write_package("limpo_demo", body: "Confira os pedidos de caio-demo#{at}forno.example.")).refusal
  end

  test "refuses a character nobody sees in any file, a comment among them" do
    dir = write_package("oculto_demo")
    dir.join("extension.yml").write("# a\u200Bb\n", mode: "a")

    assert_match(/caractere invisível na linha \d+/, check(dir).refusal)
  end

  test "refuses a name that is kept for the catalog or that reads as an extension that comes with Brain" do
    %w[ timeline catalogo brain_padaria bra1n_x granoia siack ].each { assert_match(/nome “#{it}”|já é/, check(write_package(it, skill: nil, manifest: { "title" => "Forno", "declarative" => {} })).refusal, it) }
    assert_nil check(write_package("brainstorm", skill: nil, manifest: { "title" => "Forno", "declarative" => {} })).refusal
  end

  test "says what it needs that does not come with Brain, and judges one of Brain's version as a start would" do
    assert_equal [ "outra_demo" ], check(write_package(manifest: { "requires" => { "outra_demo" => ">=1.0" } })).missing
    assert check(write_package("anel_demo", manifest: { "requires" => { "anel_demo" => ">=1.0" } })).refusal, "one that needs itself never loads"
    assert_match(/versão|Brain/, check(write_package("futuro_demo", manifest: { "requires_brain" => ">=99" })).refusal)
  end

  test "answers of the folder alone, whatever stands beside it, and says so when it is no folder" do
    write_package("antes_demo", manifest: { "requires_brain" => ">=98" })

    assert_nil check(write_package).refusal
    assert_match(/>=99/, check(write_package("futuro_demo", manifest: { "requires_brain" => ">=99" })).refusal, "its own reason, and not its neighbour's")
    assert check(@packages.join("nada_demo")).refusal
  end

  private
    def check(dir)
      registry = Brain::Extensions::Registry.new.tap { Brain::Extensions::Loader.new(it).load(Rails.root.join(Brain::Extensions::OFFICIAL)) }
      Brain::Extensions::Declarative::Check.new(dir, registry:).call
    end
end
