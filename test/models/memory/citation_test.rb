require "test_helper"

# What a recollection says in front of its record, in every place that reads one (Memory::Citation, spec/05 §4). The LLM of the full mode
# writes the bank's facts, and an invented one was told as `[declarado]` of a decision (proven in review): inventing memory is the one
# unforgivable error. The fake server answers here with facts of an LLM's, by the document's id.
class Memory::CitationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  INVENTED = "Marina prometeu entregar as chaves novas na sexta."
  LITERAL = "o que foi dito exatamente sobre as chaves da padaria?"
  ASKED = "como ficou a entrega das chaves da padaria?"

  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    @decision = decisions(:vespera_natal)
    acting_as(:owner) { @decision.update!(rationale: "Decidimos não abrir a loja na véspera.\nOs padeiros passam a noite com as famílias.") }
    2.times { Memory::Sync.new.run }
  end

  test "an invented fact is a hint, never the record's word, nor its date, nor what stands" do
    read_by_llm
    facts @decision.code => INVENTED
    part = recall(ASKED).sole

    assert_equal [ "[memória]", INVENTED, nil, nil ], [ part.label, part.excerpt, part.on, part.status ]
    assert_equal I18n.t("memory.recall.hint", code: @decision.code), part.note
    assert_equal part.note, part.as_json["note"]
  end

  test "an invented fact answers nothing that asks for the exact words" do
    read_by_llm
    facts @decision.code => INVENTED
    assert Memory::Question.new(LITERAL).literal?
    assert_empty recall(LITERAL)
  end

  test "a fact with its passage is told in the document's own words, whole, so nothing it denies is lost" do
    read_by_llm
    [ "A loja abre na véspera.", "abrir a loja na véspera" ].each do |fact|
      facts @decision.code => fact
      [ ASKED, LITERAL ].each do |question|
        assert_equal [ [ "[#{@decision.prov}]", "Decidimos não abrir a loja na véspera.", nil ] ], recall(question).map { [ it.label, it.excerpt, it.note ] }, fact
      end
    end
  end

  test "two facts of one passage are it once, and an excerpt is never longer than one" do
    acting_as(:owner) { @decision.update!(rationale: "#{"O forno novo chega na segunda. " * 40}\nOs padeiros passam a noite com as famílias.") }
    read_by_llm
    facts [ [ @decision.code, "O forno novo chega." ], [ @decision.code, "Na segunda chega o forno." ], [ @decision.code, INVENTED ] ]
    parts = recall(ASKED)

    assert_equal [ "[#{@decision.prov}]", "[memória]" ], parts.map(&:label), "and a hint after what a record says"
    assert_operator parts.first.excerpt.size, :<=, Memory::Router::EXCERPT_MAX
  end

  test "many facts of one passage take the place of no other document" do
    read_by_llm
    other = decisions(:forno_misto)
    facts (1..Memory::Router::CONTEXT_LIMIT).map { [ @decision.code, "A loja abre na véspera #{it}" ] } << [ other.code, "Assa o pão de fermentação natural." ]
    assert_equal [ @decision.code, other.code ].sort, recall(ASKED).map(&:code).sort
  end

  test "the name of somebody makes no passage, so what a document says of them stands for nothing else" do
    acting_as(:owner) { @decision.update!(rationale: "Marina-demo pediu a bancada de mármore.") }
    read_by_llm
    facts @decision.code => "marina-demo acertou o prazo da encomenda"
    assert_equal [ "[memória]" ], recall(ASKED).map(&:label)
    assert_empty recall(LITERAL)

    facts @decision.code => "marina-demo quer a bancada de mármore"
    assert_equal [ "Marina-demo pediu a bancada de mármore." ], recall(LITERAL).map(&:excerpt)

    people(:marina_demo).update!(email: "marina-demo@bancada.example")
    assert_equal [ "Marina-demo pediu a bancada de mármore." ], recall(LITERAL).map(&:excerpt), "the words of an e-mail are nobody's name"
  end

  # The decision of the hint is the newer one, so between two records it would be the one that stands. Its text shares one word with the fact.
  test "a hint contradicts no record, and one word in common is no passage" do
    other = decisions(:forno_misto)
    acting_as(:owner) { @decision.update!(rationale: "Forno novo prazo: segunda") }
    read_by_llm
    facts @decision.code => "Forno novo prazo: segunda", other.code => "Forno novo prazo: sexta"
    told, hint = recall(ASKED)
    assert_equal [ @decision.code, "[#{@decision.prov}]", nil, nil ], [ told.code, told.label, told.status, told.superseded_by ]
    assert_equal [ other.code, "[memória]", nil ], [ hint.code, hint.label, hint.status ]
  end

  test "a text kept whole is told as it is, before his yes, after he left the LLM, and in embed" do
    text = "Decidimos não abrir a loja na véspera."
    facts @decision.code => text
    assert_equal [ [ "[#{@decision.prov}]", text ] ], recall(ASKED).map { [ it.label, it.excerpt ] }
    mode "full"
    assert_equal [ [ "[#{@decision.prov}]", text ] ], recall(ASKED).map { [ it.label, it.excerpt ] }
    facts @decision.code => INVENTED
    assert_equal [ "[memória]" ], recall(ASKED).map(&:label), "with an LLM on, a fact that is not in the text is nobody's word"

    read_by_llm
    mode "embed"
    assert_equal [ "[memória]" ], recall(ASKED).map(&:label), "what the LLM wrote stays until he sends it again"
  end

  test "the dossier, and so the pages, tell a hint as one and a passage as the record's" do
    read_by_llm
    facts @decision.code => INVENTED
    subject = @decision.decided_by.first.slug
    hint = Memory::Dossier.new(subject).excerpts.sole
    assert_equal [ "[memória]", INVENTED, nil, I18n.t("memory.recall.hint", code: @decision.code) ], [ hint.label, hint.excerpt, hint.on, hint.note ]

    facts @decision.code => "A loja abre na véspera."
    assert_equal [ [ "[#{@decision.prov}]", "Decidimos não abrir a loja na véspera." ] ], Memory::Dossier.new(subject).excerpts.map { [ it.label, it.excerpt ] }
  end

  test "the hook says beside a hint that it is one" do
    read_by_llm
    facts @decision.code => INVENTED
    framed = Memory::Hook.frame(Memory::Hook.recall(ASKED))
    assert_match "- [memória] #{@decision.code} (#{I18n.t("memory.hook.hint")}): #{INVENTED}", framed

    facts @decision.code => "A loja abre na véspera."
    assert_no_match I18n.t("memory.hook.hint"), Memory::Hook.frame(Memory::Hook.recall(ASKED))
  end

  private
    def recall(question) = Memory::Router.new.recall(question).parts_of("memory")

    def facts(by_document)
      results = by_document.map { |document_id, text| { id: SecureRandom.uuid, text:, type: "world", document_id:, tags: [], scores: { semantic: 0.9 } } }
      stub_request(:post, %r{/memories/recall\z}).to_return(status: 200, headers: { "content-type" => "application/json" }, body: { results: }.to_json)
    end

    def mode(name)
      acting_as(:owner) { MemorySetup.current.configure(mode: name, slots: name == "full" ? { "llm" => { "provider" => "anthropic", "key" => "chave-demo-0513" } } : {}) } # secret-scan: allow
    end

    def read_by_llm
      mode "full"
      acting_as(:owner) { Memory::Sync.new.then { |sync| sync.rebuild(digest: sync.preview(strangers: sync.strangers).digest) } }
      2.times { Memory::Sync.new.run }
    end
end
