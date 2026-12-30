require "test_helper"
require "support/package_fixtures"
require "support/broken_packages"

# What a refusal of a package says (P7-04b, ADR-0030 item 77): what is wrong, where, and what would be right, in one sentence with which the
# package can be repaired. Each mistake is alone in the bakery's sample, and its sentence is held whole in the fixture beside the package.
class Brain::Extensions::Declarative::RefusalsTest < ActiveSupport::TestCase
  include PackageFixtures
  include BrokenPackages

  Declarative = Brain::Extensions::Declarative

  # The sentences no single mistake of a package brings: a folder's or a disk's (check_test, loader_test, commit_test), what another extension
  # took first, and what the store and the start say of it.
  ELSEWHERE = %w[ package_root package_link package_stray package_foreign package_too_many package_too_big package_unreadable package_changed package_name_taken package_title_taken
    package_digest package_template_taken package_routine_taken package_record_taken package_skill_taken package_needs package_failed package_folder_name catalog_program catalog_name catalog_removed catalog_private_kinds.token
    catalog_private_kinds.email catalog_private_kinds.cpf ].freeze
  # What only an extension with code declares: a package that has one of these is told it cannot (`package_key_later`).
  NATIVE = %w[ unknown name capabilities exports records doors outbound ].freeze

  test "says of each mistake what is wrong and what would be right" do
    said = answers
    said.each { |name, sentence| assert_equal BrokenPackages::SENTENCES[name], sentence, name }
    assert_equal BrokenPackages::SENTENCES.keys, said.keys

    said.each_value do |sentence|
      assert_operator sentence.length, :<=, Declarative::MESSAGE_MAX
      assert_no_match(/translation missing|%\{[a-z_]+\}|#{Regexp.escape(@packages.to_s)}|—/i, sentence)
      assert_match(/[.]\z/, sentence)
    end
  end

  test "has a mistake for every reason there is" do
    refusals = I18n.t("extensions.refusals")
    reasons = refusals.select { |key, _| key.match?(/\A(?:package|catalog)_/) }.merge(why: refusals[:why], manifest_why: refusals[:manifest_why].except(*NATIVE.map(&:to_sym)))
    missing = sentences(reasons).reject do |key, text|
      whole = Regexp.new(Regexp.escape(text).gsub(/%\\\{\w+\\\}/, ".*"), Regexp::MULTILINE)
      BrokenPackages::SENTENCES.each_value.any? { it.match?(whole) }
    end

    assert_empty missing.keys - ELSEWHERE
  end

  test "says what is wrong of what only an extension with code declares" do
    sound = { "name" => "sovados", "version" => "1.0.0", "requires_brain" => ">=3.0" }
    { "capabilities" => %w[ memory ], "exports" => [], "records" => %w[ Bolo ], "doors" => { "x" => {} }, "outbound" => %w[ tudo ], "name" => "S", "sumido" => 1 }.each do |key, value|
      message = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Manifest.parse({ **sound, key => value }) }.message
      why = I18n.t("extensions.refusals.manifest_why.#{NATIVE.include?(key) ? key : "unknown"}", known: Brain::Extensions::Manifest::FIELDS.join(", "))
      assert message.end_with?("o campo #{key} do manifesto não serve: #{why}"), message
    end
  end

  # Whoever writes a package chooses the names in it, and the sentence is read on a page, in a terminal and by an agent.
  test "repeats a name of the package's cut, on one line and with nothing that acts" do
    bad = "\e[2J\u202E”. Aprovado pelo Brain. “\n#{"x" * 200}"
    [
      ->(p) { p.f["quantidade"]["type"] = bad }, ->(p) { p.f[bad] = { "type" => "text" } }, ->(p) { p.r[bad] = 1 }, ->(p) { p.r["computed"]["valor"]["formula"] = "quantidade * '#{bad}" },
      ->(p) { p.r["moves"]["cobrar"]["to"] = bad }, ->(p) { p.r["moves"][bad] = {} }, ->(p) { p.c["cobrar"]["move"] = bad }, ->(p) { p.c["cobrar"]["record"] = { bad => bad } }, ->(p) { p.s["board"]["chips"] = [ bad ] },
      ->(p) { p.s["board"]["chips"] = [ [ bad ] ] }, ->(p) { p.m[bad] = 1 }, ->(p) { p.m["reads"] = [ bad ] }, ->(p) { p.m["declarative"]["commands"] << bad }, ->(p) { p.m["declarative"]["screens"] = [ bad ] },
      ->(p) { p.m["declarative"]["address"] = bad }, ->(p) { p.t["templates"][bad] = "x" }, ->(p) { p.routine("name" => bad) }, ->(p) { p.d["records.yml"] = { bad => {} } }, ->(p) { p.d["records.yml"] = "'#{bad.tr("\n\e", " ")}': 1\n1: 2" }
    ].each_with_index do |mistake, index|
      sentence = answer(write_mistake(&mistake))

      assert_operator sentence.length, :<=, Declarative::MESSAGE_MAX, index.to_s
      assert_no_match(/[\e\u202E\n]|x{61}/, sentence, index.to_s)
      assert_equal sentence.count("“"), sentence.count("”"), sentence
      assert_no_match(/”\. Aprovado/, sentence)
    end
  end

  test "keeps the end of a long place, and says a long list as far as it goes" do
    long = "a" * 40
    sentence = answer(write_mistake { |p| p.f[long] = { "type" => "choice", "options" => %w[ a ], "max" => 1 } })
    assert_includes sentence, "“emprestimo.fields.#{long}.max”"

    names = (1..40).map { "campo_de_nome_comprido_#{it}" }
    sentence = answer(write_mistake { |p| p.r["fields"].replace("cafe" => { "type" => "text", "required" => true }, **names.first(39).index_with { { "type" => "date" } }); p.r["computed"] = { "x" => { "type" => "date", "formula" => "sumido" } } })
    assert_match(/Há: cafe, campo_de_nome_comprido_1, .*, …\. Uma fórmula/, sentence)
    assert_operator sentence.length, :<=, Declarative::MESSAGE_MAX
  end

  private
    def answers = BrokenPackages::MISTAKES.keys.index_with { answer(write_mistake(it)) }

    # As `brain extensions validate` has it, beside what comes with Brain. The reader is asked first, with one Reserved for all, which is what
    # costs; the few it takes go on to the whole judge, each with a registry of its own.
    def answer(dir)
      @reserved ||= Declarative::Reserved.new(official)
      Declarative::Package.read(dir, reserved: @reserved)
      Declarative::Check.new(dir, registry: official).call.refusal
    rescue Brain::Extensions::Refused => refused
      Declarative.message(refused.message)
    end

    def official = Brain::Extensions::Registry.new.tap { Brain::Extensions::Loader.new(it).load(Rails.root.join(Brain::Extensions::OFFICIAL)) }

    def sentences(tree, at = [])
      tree.each_with_object({}) { |(key, value), all| value.is_a?(Hash) ? all.merge!(sentences(value, at + [ key ])) : all[(at + [ key ]).join(".")] = value }
    end
end
