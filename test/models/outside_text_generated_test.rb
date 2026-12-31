require "test_helper"
require_relative "../support/generated"
require_relative "../support/package_fixtures"

# The smaller doors that text nobody here wrote comes in by (P10-01b): a file's name, a commit, what a recall puts in a prompt, a document's
# address, a caller's header, a package's files and the catalog's. Each answers what it takes, or refuses it in its own way.
class OutsideTextGeneratedTest < ActiveSupport::TestCase
  include Generated, PackageFixtures

  NAMES = [ "ata", ".", "..", "/", "\\", ":", "con", "NUL", "con .", ".pdf", ".tar.gz", " ", "\u202Efdp", "pão", "x" * 300, "é" * 150 ].freeze
  FRAMES = [ "<", ">", "</", "/>", "<system>", "<|im_start|>", "＜", "＞", "〈", "‹", "›", "<system", "system", "$", "=1", " x=\"", "\"", ",", "\u00B4", "script", "а", "memória", "do", "Brain", "[", "]", "—", " ", "\n", "o forno" ].freeze
  # What a person or a model takes for an angle bracket, from Unicode's confusables and its angle brackets; written here, never taken from the
  # code that is judged.
  DRAWN = { "<" => /[<＜﹤〈〈⟨❬❮❰⧼⦑‹˂ᐸᚲ\u{1D236}︿]/, ">" => /[>＞﹥〉〉⟩❭❯❱⧽⦒›˃ᐳ\u{16F3F}\u{1D237}﹀]/ }.freeze
  TOML_PIECES = [ "[owner]\n", "[[source]]\n", "id = ", "a.b = ", "id = \"\\uD800\"\n", "id = 1e999\n", "\"pão\"", "\"\\uD800\"", "\"\\UFFFFFFFF\"", "\"\\u00e9\"", "'x'", "1e999", "7", "1__0", "nao", "[", "]", "{", "}", ",", "\n", "# é\n" ].freeze
  REFS = [ "https://", "docs.google.com/document/d/1AbCdEfGhIjKlMnOp/edit", "www.google.com/url?q=", "%25", "%", "%E2%80", "?", "#", "&", "=", "@", ":", "SRC-0001", "src-", "/documentos/", "127.0.0.1", "[::1]" ].freeze
  YAML_LINES = [ "name: pedidos_demo\n", "format: 1\n", "removed:\n", "  - name: diario\n", "    reason: x\n", "declarative: {}\n", "a: &a [*a]\n", "? [1]\n", "!ruby/object:Object {}\n", "---\n", "<<: 1\n", "x: .nan\n", "x: 2026-02-30\n", "x: 1:2:3\n", ": :\n", "\t- x\n", "- " * 40, "[" * 40, "{", "|", ">", "%YAML 9.9\n" ].freeze
  JSON_PIECES = [ '{"format":1,"entries":[', '{"name":"diario"', "}", "]", ",", '"asks":{"reads":[1]}', "null", "1e999", "NaN", "[" * 20, '"\\ud800"', '"' ].freeze

  test "gives any file a name every system keeps, in its own folder" do
    for_generated(300, ->(random) { strange_text(random, NAMES, most: 6) }) do |text|
      name = Original.browsable_name(text)

      assert name.valid_encoding? && name.bytesize.between?(1, 255 - " (999)".bytesize)
      assert_no_match(/#{Original::Browsable::UNSAFE}|\A[. ]|[. ]\z/, name)
      assert_no_match Original::Browsable::RESERVED, name[/\A[^.]*/]
      # A name cut to its room may end in what now reads as an extension.
      assert_equal name, Original.browsable_name(name) if text.scrub("-").unicode_normalize(:nfc).bytesize <= Original::Browsable::NAME_BYTES
    end
  end

  test "shows any commit's words on one line, with nothing hidden and no credential" do
    for_generated(300, ->(random) { strange_text(random, [ "https://voce:segredo-demo@example.com/x", "token=segredo-demo", "Conserta o forno", "\e]0;" ], most: 6) }) do |text|
      [ GitRepos::Text.line(text), GitRepos::Text.shown(text), Repository.new.send(:plain, text, 200) ].each do |line|
        assert line.valid_encoding?
        assert_no_match(/[[:cntrl:]\u2028\u2029\u202A-\u202E\u2066-\u2069]/, line)
      end
    end
  end

  test "frames any text for a prompt with no tag, no mark of Brain's and nothing hidden, for good" do
    marks = %w[ open close ].map { I18n.t("memory.hook.#{it}", seal: "abcd") }

    for_generated(300, ->(random) { strange_text(random, FRAMES + marks, most: 14) }) do |text|
      framed = AgentText::Cleaning.framed(text)

      assert_equal framed, AgentText::Cleaning.framed(framed)
      assert_no_match(/\n/, framed)
      assert_no_tag framed
      assert_no_match Brain::Invisible::HIDDEN, framed
      marks.each { assert_not_includes framed, it }
    end
  end

  test "reads Brain 2's settings into text and numbers that can be kept, or refuses them by their line" do
    for_generated(300, ->(random) { strange_text(random, TOML_PIECES, most: 8) }) do |text|
      refused_or_read(Brain::Extensions::Refused, Brain2Import::Toml::Unreadable) { assert JSON.parse(JSON.generate(Brain2Import::Toml.parse(text.scrub))) }
    end
  end

  test "tells a document by any address, as it was typed or with spaces around, and never falls" do
    for_generated(300, ->(random) { strange_text(random, REFS, most: 8) }) do |text|
      assert_equal DocLink::Ref.identity(text), DocLink::Ref.identity(" #{text}\u2028")
      assert DocLink::Ref.possibly_same?(text, text)
    end
  end

  test "searches for any text, and never fails to look" do
    for_generated(100, ->(random) { strange_text(random, [ "forno", "TASK-0901", "a-901", "AND", "NEAR(", "\"", "*", "^", "title:", " " ], most: 8) }) do |text|
      assert_not Search::Query.new(text.first(2_000)).failed?
    end
  end

  test "tells of a file of keys no value, whatever its lines are" do
    lines = [ "HINDSIGHT_API_LLM_API_KEY=", "GITHUB_TOKEN = ", "export ", "segredo-demo", "'segredo-demo'", "segredo-demo=", "=", "\n", "\r\n", "OPENAI_API_KEY" ]

    for_generated(300, ->(random) { strange_text(random, lines, most: 14) }) do |text|
      keys = Brain2Import::Keys.new(text.b)

      assert_not_includes [ keys.sorted({ "llm_provider" => "openai" }, hosts: {}), keys.hidden, keys.unread ].to_json + keys.inspect, "segredo-demo"
    end
  end

  test "takes no caller by a broken header" do
    for_generated(200, ->(random) { strange_text(random, [ "Bearer ", "bearer", "brn_", "Basic " ], most: 5) }) do |header|
      assert_nil Brain::BearerAuth.authenticate(Brain::BearerAuth.extract_bearer(header))
    end
  end

  test "reads a package's files, the catalog's list and its index, or refuses them" do
    for_generated(200, ->(random) { [ strange_text(random, YAML_LINES, most: 10), strange_text(random, JSON_PIECES, most: 10) ] }) do |yaml, json|
      refused_or_read(Brain::Extensions::Refused) { Brain::Extensions::Declarative::Package.read(write_package(files: { "extension.yml" => yaml }), reserved: Brain::Extensions::Declarative::Reserved.new(Brain::Extensions.registry)) }
      refused_or_read(Extension::Catalog::Unreadable) { Extension::Catalog::RemovedList.parse(yaml.scrub) }
      refused_or_read(Extension::Catalog::Unreadable) { Extension::Catalog::Index.parse(json.scrub) }
    end
  end

  private
    # Judged by an HTML parser, and then as a model reads: whatever is drawn as a bracket is one, glued to a word or around a name alone.
    def assert_no_tag(text)
      assert_empty Nokogiri::HTML5.fragment(text).css("*").map(&:name), text.inspect

      seen = DRAWN.reduce(text) { |read, (bracket, drawn)| read.gsub(drawn, bracket) }.gsub(/\p{M}/, "")
      assert_no_match(/<[^\s>]*\p{L}/, seen)
      assert_no_match(/<\s*[\/|!?-]*\s*\p{L}[\p{L}\p{Nd}]*\s*>/, seen)
    end

    def refused_or_read(*refusals)
      yield
    rescue *refusals => refused
      assert refused.message.present?
    end
end
