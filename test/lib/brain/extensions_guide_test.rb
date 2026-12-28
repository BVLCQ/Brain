require "test_helper"
require "support/package_fixtures"

# The guide of who writes an extension (P7-04, spec/11 §10) says the format as Brain's readers have it: its own example is a package that
# loads, every word of a closed list is in it, and it names nothing they do not know. Whoever changes a reader changes the guide.
class ExtensionsGuideTest < ActiveSupport::TestCase
  include PackageFixtures

  Reader = Brain::Extensions::Declarative

  test "shows an example that is a sound package, put together from its own blocks" do
    folder = @packages.join("sobras")
    write(folder, "extension.yml", block("extension.yml").deep_merge("declarative" => { "commands" => %w[ registrar corrigir separar entregar listar abrir marcar_doacao ], "skills" => %w[ sobrasdodia ], "templates" => %w[ resumo ] },
      **block("Rotinas")))
    records = block("records.yml").tap { it["sobra"]["fields"]["doada"] = { "type" => "boolean" } }
    write(folder, "records.yml", records)
    write(folder, "commands.yml", block("commands.yml").merge("entregar" => { "act" => "move", "record" => "sobra", "move" => "entregar" }))
    write(folder, "screens.yml", block("screens.yml"))
    write(folder, "locales/pt-BR.yml", block("locales/pt-BR.yml").tap { it["sobras"]["records"]["sobra"]["fields"]["doada"] = "Doada" })
    write(folder, "mcp/prompts/sobrasdodia.md", raw("Skills: `mcp/prompts/<skill>.md`", "markdown"))
    write(folder, "templates/resumo.liquid", raw("Templates: `templates/<nome>.liquid`", "liquid"))

    registry = Brain::Extensions::Registry.new.tap { Brain::Extensions::Loader.new(it).load(Rails.root.join(Brain::Extensions::OFFICIAL)) }
    verdict = Reader::Check.new(folder, registry:).call
    assert_nil verdict.refusal
    assert_equal %w[ conferir ], verdict.package.routines.keys

    { "timeline" => 1, "list" => 1 }.each_key do |opening|
      write(folder, "screens.yml", { opening => openings.fetch(opening), **block("screens.yml").slice("detail", "form") })
      manifest = YAML.safe_load(folder.join("extension.yml").read)
      write(folder, "extension.yml", manifest.deep_merge("declarative" => { "screens" => [ opening, "detail", "form" ] }))
      again = Brain::Extensions::Registry.new.tap { Brain::Extensions::Loader.new(it).load(Rails.root.join(Brain::Extensions::OFFICIAL)) }
      assert_nil Reader::Check.new(folder, registry: again).call.refusal, opening
    end
  end

  test "names every word of each closed list, so that nobody has to read Brain's code for one" do
    { "extension.yml" => Brain::Extensions::Manifest::CATEGORIES + Reader::Package::READS + Reader::Package::PARTS + Reader::Package::LATER,
      "records.yml" => Reader::Field::TYPES.keys + Reader::Field::TYPES.values.flatten + Reader::RecordType::KEYS - %w[ snapshot ] + Reader::Field::COLUMNS + Reader::Field::OF_FORM + Reader::Moves::GATES,
      "commands.yml" => Reader::Command::ACTS.keys + Reader::Command::KEYS, "screens.yml" => Reader::Screens::KINDS + Reader::Screens::OPENINGS.values.flatten + %w[ fields marks create edit ],
      "Leituras do Brain: `snapshot`" => Reader::Snapshot::READINGS.keys + Reader::Snapshot::KEYS,
      "Templates: `templates/<nome>.liquid`" => Reader::Template::Grammar::TAGS.keys + Reader::Template::Filters.public_instance_methods(false).map(&:to_s) }.each do |part, words|
      assert_empty words.uniq.reject { section(part).match?(/(?<![a-z_])#{it}(?![a-z_])/) }, part
    end

    kept = Reader::Field::RESERVED.reject { it.start_with?("_") }
    assert_empty kept.reject { section("records.yml").include?("`#{it}`") }
  end

  test "names every function of a formula, and none that it does not have" do
    named = section("records.yml")[/### Fórmulas.*/m].scan(/\b[A-Z]{2,}\b/).uniq - %w[ TRUE FALSE ]
    known = %w[ TODAY NOT ABS AND OR CONCAT IF EMPTY COUNT SUM AVG MIN MAX ROUND ]
    source = Rails.root.join("lib/brain/extensions/declarative/formula.rb").read[/def call\(.*?\n          end\n/m].scan(/"([A-Z]+)"/).flatten.uniq

    assert_equal source.sort, known.sort
    assert_equal known.sort, named.sort
  end

  test "states the limits as they are, and the one page width" do
    text = guide.squish
    [ "Até #{Reader::Files::MAX_FILES} arquivos", "#{Reader::Files::MAX_FILE_BYTES / 1.kilobyte} KB por arquivo", "#{Reader::Template::MAX_BYTES / 1.kilobyte} KB por template", "Até #{Reader::RecordType::MAX_TYPES} tipos, cada um com até #{Reader::RecordType::MAX_FIELDS} campos",
      "de até #{Reader::Texts::LABEL_MAX} caracteres para cada nome", "Até #{Reader::Computed::MAX_COMPUTED} por tipo", "Até #{Reader::Command::MAX_COMMANDS} comandos",
      "Toda página do Brain tem a mesma largura, a de Tarefas, e a da sua extensão também." ].each { assert_includes text, it }
    assert_includes Brain::SkillPack.find("brain-extension").body.squish, "a mesma largura de todas as do Brain, a de Tarefas"
  end

  private
    def guide = @guide ||= Brain::SkillPack.extensions_guide("brain3")

    # A part of the guide by its heading, with or without the marks of a file's name. A `## ` inside an example is no heading.
    def section(title)
      fenced = false
      parts = guide.lines.slice_before { |line| fenced = !fenced if line.start_with?("```"); !fenced && line.start_with?("## ") }.map { it.join.delete_prefix("## ") }
      parts.find { it.start_with?("`#{title}`\n") || it.start_with?("#{title}\n") } || flunk("no part #{title}")
    end

    def raw(title, kind) = section(title)[/^```#{kind}\n(.*?)^```/m, 1]
    def block(title) = YAML.safe_load(raw(title, "yaml"))
    def openings = YAML.safe_load(section("screens.yml").scan(/^```yaml\n(.*?)^```/m).flatten.second)

    def write(folder, path, content)
      folder.join(path).tap { it.dirname.mkpath }.write(content.is_a?(String) ? content : content.to_yaml)
    end
end
