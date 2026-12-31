require "test_helper"

# What the catalog says of who may call a command (`presence`: the contract's "Quem pode", the tool list) against what the
# model answers when he calls it: every command that writes × the owner, an agent relaying him, an agent alone and an
# unattended run, each with the command's own example (issue 315). A word that promises more than the model gives, or less,
# fails here with its command and voice.
class PresenceWordsTest < ActionDispatch::IntegrationTest
  include OwnerWordMatrix

  # Allowed by their class, and refused to an agent for what the example names: the record is one the owner decided on
  # (D-11), or the target is one only he may choose. The command's own summary says which. This list only shrinks.
  FOR_WHAT_IT_NAMES = {
    "docs.unlink" => "a document the owner linked, or asked to watch",
    "events.undo" => "what the owner did",
    "opportunities.status" => "any stage but `ideia`",
    "questions.drop" => "a question the owner answered"
  }.freeze

  setup do
    serve_every_command
    extensions(:hindsight).update!(enabled: true)
    MemorySetup.create!(mode: "embed", providers: { "decider" => "hindsight" }, consents: { "decider" => "2026-12-14T10:00:00-03:00" })
    Credential.create!(key: "memory.decider", value: "chave-decisor-demo-0004") # secret-scan: allow
    stub_request(:post, "https://inference.hindsight.vectorize.io/v1/systemone").to_return { { body: JSON.generate(answers: { same_task: { answer: @decider, reason: "a mesma vistoria" } }) } }
    @decider = "yes"
    let_agents_bring_all
  end

  test "says of an agent alone and of an unattended run what the model answers them" do
    named = []
    wrong = writes.flat_map do |entry|
      %w[ agent unattended ].filter_map do |voice|
        word, answer = entry.presence.fetch(voice), answer_to(entry, voice)
        if word == "allowed" && answer.in?(REFUSED) && FOR_WHAT_IT_NAMES.key?(entry.name)
          named << entry.name
          next
        end

        "#{entry.name}: the catalog says #{word} of #{voice}, and the model answers #{answer}" unless holds_word?(word, answer)
      end
    end

    assert_empty wrong
    assert_empty FOR_WHAT_IT_NAMES.keys - named, "take these out: the model no longer refuses their example"
  end

  test "says of the owner and of his relay that they may, but for what is the agent's own work" do
    wrong = writes.flat_map do |entry|
      %w[ owner relay ].filter_map do |voice|
        word = entry.presence.fetch(voice)
        refused = voice == "owner" ? entry.declaration.refused_voice(voice).present? : answer_to(entry, voice).in?(REFUSED)
        "#{entry.name}: the catalog says #{word} of #{voice}, and the model #{refused ? "refuses" : "takes"} it" unless refused ? word == "forbidden_presence" : word == "allowed"
      end
    end

    assert_empty wrong
    assert_equal %w[ opportunity_drive.root opportunity_drive.sync ], writes.select { it.declaration.in_person? }.map(&:name), "what he alone does, in his session"
    assert_equal %w[ proposals.propose questions.applied questions.ask ], writes.select { it.presence["owner"] == "forbidden_presence" }.map(&:name)
  end

  test "lets every presence read whatever the catalog says it may" do
    reads = Brain::Commands::Catalog.entries.select { it.kind == "read" }
    assert_equal [ "allowed" ], reads.flat_map { it.presence.except("phone").values }.uniq
    wrong = reads.product(CALLERS.keys.map(&:to_s)).filter_map do |entry, voice|
      answer = answer_to(entry, voice)
      "#{entry.name}: a read, which answers #{answer} to #{voice}" unless answer == "ok"
    end

    assert_empty wrong
  end

  test "promises a decider's yes only for a command whose act takes one, which a no refuses" do
    assert_equal %w[ actions.merge ], writes.select { it.presence["agent"] == "verdict" }.map(&:name)
    assert_equal({ "Task" => %w[ dropped merged ] }, decided_acts, "a verb that takes a decider's yes (`acts … decided: true`) has a command that asks him (`decided: true`)")

    @decider = "no"
    assert_equal "validation", answer_to(Brain::Commands::Catalog.find("actions.merge"), "agent")
  end

  test "keeps a job the owner's to retry, resume and cancel, as those commands say" do
    Rails.application.eager_load!

    assert_empty Run.kinds.values.reject { it.name.start_with?("test_") || it.as.in?(%w[ owner_act door ]) }.map(&:name), "a job an agent alone may start needs another word on runs.retry, runs.resume and runs.cancel"
  end

  test "has a word for every answer of the row, in the contract" do
    said = Brain::Commands::Catalog.entries.flat_map { it.presence.values }.uniq

    assert_empty said.reject { I18n.exists?("mcp.contract.presence.#{it}", :"pt-BR") }
  end

  private
    def writes = Brain::Commands::Catalog.entries.reject { it.kind == "read" }

    # An owner act may refuse the call for another reason before it asks who speaks; it never lets it through.
    def holds_word?(word, answer)
      case word
      when "allowed" then REFUSED.exclude?(answer) && answer != "unsourced"
      when "verdict" then answer == "ok"
      when "hard_signal", "gate_required" then answer.in?(%w[ gate_required validation ])
      else answer == word
      end
    end

    # "ok", or the code of the refusal, or "unsourced" when an agent's fact lacks where it comes from: the call carries
    # it wherever the schema has a place for it, and a command that says he may call it has one. A refused call is
    # made as it is; one that may write is taken back after.
    def answer_to(entry, voice)
      path, body = call_of(entry)

      if entry.presence.fetch(voice).in?(REFUSED)
        assert_no_difference(-> { changes.count }, "#{entry.name} (#{voice})") { call_as(voice, entry.verb, path, body) }
      else
        apart_unless_door(entry) { call_as(voice, entry.verb, path, body) }
      end

      return "ok" if response.parsed_body["ok"]

      error = response.parsed_body["error"]
      error["field"].in?(PROVENANCE.keys) ? "unsourced" : error["code"]
    end

    # The command's example, made once for every voice: a sample may write a file, which no transaction takes back.
    def call_of(entry)
      (@calls ||= {})[entry.name] ||= begin
        path, body = path_for(entry), acting_as(:owner) { example_for(entry) }.stringify_keys
        [ "#{path}.json", PROVENANCE.slice(*entry.schema["properties"].keys).merge(body) ]
      end
    end

    # An export commits its own row before it moves a file, so it runs in no transaction of a test's.
    def apart_unless_door(entry, &)
      entry.kind == "door" || entry.name.start_with?("doors.") ? yield : apart(&)
    end

    def call_as(voice, verb, path, body)
      read = verb == "GET"
      body = body.merge("quote" => "ok") if voice == "relay" && !read

      Brain::BearerAuth.with_tokens("t" => CALLERS.fetch(voice.to_sym)) do
        process verb.downcase, path, params: read ? body : body.to_json, headers: { "Authorization" => "Bearer t", **({ "Content-Type" => "application/json" } unless read) }
      end
    end

    def decided_acts
      Rails.application.eager_load!

      ApplicationRecord.descendants.select { it.respond_to?(:declared_acts) }.filter_map { |model|
        verbs = model.declared_acts.select { |_, act| act.decided }.keys.sort
        [ model.name, verbs ] if verbs.any?
      }.to_h
    end
end
