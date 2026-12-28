require "test_helper"

# The sweep of the owner's ruling (D-11, apps/brain #70, part c): every command that writes and that an agent may call says,
# beside its own declaration (`owner_word:`), which decision of the owner's it could take back: `:guarded` when there is one,
# or why there is none. A new command without its answer fails here, an extension's included.
#
# `:guarded` is proved by a row under the command's own name in an owner_word*_test.rb file. A lane adds a file of its own, so
# two lanes meet in no list. An owner act or a door answers by its class, run here with each one's own example.
class OwnerWordSweepTest < ActionDispatch::IntegrationTest
  include OwnerWordMatrix

  EXTENSIONS = %w[ focus opportunities opportunity_drive processes reports ].freeze
  OWNER_KINDS = %w[ owner_act door approval ].freeze

  setup do
    acting_as(:owner) { EXTENSIONS.each { Extension.turn_on(it) } }
  end

  test "has an answer beside every command that writes and that an agent may call, and beside no other" do
    registered = Brain::Extensions.registry.entries(:command).map(&:key) - Brain::Commands::Catalog.unserved
    assert_empty registered - entries.map(&:name), "turn their extension on in EXTENSIONS, so its commands are swept"

    # An agent merges two tasks on the decider's yes, though the command is an owner act (G-08).
    mine, others = entries.partition { it.kind != "read" && (it.kind.in?(OWNER_KINDS) ? it.name == "actions.merge" : true) }
    assert_operator mine.size, :>, 40
    assert_empty mine.select { it.declaration.owner_word.nil? }.map { "#{it.name}: write `owner_word:` on its declaration, in #{declared_in(it)}" },
      "each says `:guarded`, with a row in an owner_word*_test.rb, or why it takes nothing of the owner's back"
    assert_empty others.select { it.declaration.owner_word }.map(&:name), "a read takes nothing back, and an owner act answers by its class"
  end

  test "proves every guarded command by a row under its name, and has no row for another" do
    files = Dir[Rails.root.join("test/**/owner_word*_test.rb")].without(__FILE__)
    proved = files.flat_map { File.read(it).scan(/^\s+"([a-z_]+\.[a-z_]+)" => \{/).flatten }

    guarded, acts = entries.select { it.declaration.owner_word == :guarded }.map(&:name), entries.select { it.kind.in?(OWNER_KINDS) }.map(&:name)

    assert_empty guarded - proved, "give each a row in an owner_word*_test.rb (OwnerWordMatrix)"
    assert_empty proved - guarded - acts, "a row proves these take something back: declare them `owner_word: :guarded`"
  end

  test "refuses an answer that is neither" do
    [ :none, "", " ", true ].each do |answer|
      error = assert_raises(ArgumentError, answer.inspect) { declare(owner_word: answer) }
      assert_match "owner_word", error.message
    end
    assert_equal :guarded, declare(owner_word: :guarded).owner_word
  end

  test "refuses every owner act and door to an agent alone and an unattended run, writing nothing" do
    let_through = entries.select { it.kind.in?(OWNER_KINDS) && it.name != "actions.merge" }.flat_map do |entry|
      # An answer to take back.
      acting_as(:owner) { questions(:empreiteiro).respond(answer: "caio-demo") } if entry.name == "questions.retract_answer"
      path, body = path_for(entry), acting_as(:owner) { example_for(entry) }
      body = PROVENANCE.slice(*entry.schema["properties"].keys).merge(body.stringify_keys)

      %i[ agent unattended ].filter_map do |who|
        assert_no_difference(-> { Event.where.not(eventable_type: "AccessToken").count }, entry.name) { request_as who, entry.verb, "#{path}.json", body }
        refused = response.parsed_body.dig("error", "code").in?(REFUSED) || response.body.include?("só do dono")
        "#{entry.name} (#{who}): #{response.body.first(200)}" unless refused
      end
    end

    assert_empty let_through
  end

  private
    def entries = Brain::Commands::Catalog.entries

    # The file a lane opens to answer for the command.
    def declared_in(entry)
      extension = EXTENSIONS.find { entry.name.start_with?("#{it}.") }
      extension ? "extensions/#{extension}/lib/#{extension}/engine.rb" : "app/controllers/#{entry.declaration.controller_path}_controller.rb"
    end

    def declare(**options)
      Brain::Commands::Declaration.build("probes.create", controller_path: "probes", action: :create, kind: :fact, irreversible: true, example: {}, ui: true, **options)
    end

    def request_as(who, verb, path, body)
      Brain::BearerAuth.with_tokens("t" => CALLERS.fetch(who)) do
        process verb.downcase, path, params: body.to_json, headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
      end
    end
end
