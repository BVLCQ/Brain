require "test_helper"

# The one nav registry (spec/04 §3, AGENTS.md › Single-source nav): the Core's areas with their default number keys
# (E-05, O-09), the Mais section and Configurações. Extension entries join through the same registry (P2-12).
class NavTest < ActiveSupport::TestCase
  test "lists the Core's areas with their default number keys" do
    main = Nav.section(:main)

    assert_equal %w[ inicio tarefas revisao planejamento documentos pessoas ], main.map(&:key)
    assert_equal %w[ 1 2 3 4 6 7 ], main.map(&:number)
    assert_equal %w[ / /tarefas /revisao /planejamento /documentos /pessoas ], main.map(&:path)
  end

  test "keeps 5 free for Portfólio, which the processes and opportunities extensions register" do
    assert_not_includes Nav.entries.map(&:number), "5"
  end

  test "puts the other Core pages under Mais, without a number key, and Configurações last" do
    assert_equal [ %w[ decisoes /decisoes ], %w[ conquistas /conquistas ], [ "linha-do-tempo", "/linha-do-tempo" ] ],
      Nav.section(:more).map { [ it.key, it.path ] }
    assert Nav.section(:more).all? { it.number.nil? }
    assert_equal [ %w[ configuracoes /configuracoes ] ], Nav.section(:settings).map { [ it.key, it.path ] }
  end

  test "labels every entry from the pt-BR locale" do
    labels = Nav.entries.map { I18n.t(it.label, locale: :"pt-BR") }

    assert_equal [ "Início", "Tarefas", "Revisão", "Planejamento", "Documentos", "Pessoas", "Decisões", "Conquistas",
      "Linha do tempo", "Configurações" ], labels
  end

  test "badges Revisão with the review count" do
    assert_equal [ "revisao" ], Nav.entries.select { it.badge == :review }.map(&:key)
  end

  test "finds a record's page in its area by its code, in its current form" do
    { "TASK-0146" => "/tarefas/TASK-0146", "a-146" => "/tarefas/TASK-0146", "PROJ-3" => "/planejamento/PROJ-3",
      "P3.2" => "/planejamento/PROJ-3.2", "GOAL-1" => "/planejamento/GOAL-1", "PROP-0001" => "/revisao/PROP-0001",
      "ASK-0012" => "/revisao/ASK-0012", "SRC-0042" => "/documentos/SRC-0042", "DEC-0012" => "/decisoes/DEC-0012",
      "WIN-0001" => "/conquistas/WIN-0001" }.each { |code, path| assert_equal path, Nav.record_path(code), code }
  end

  test "has no page for a code with no area of the Core, or for what is not a code" do
    [ "FOCUS-0001", "MSG-0001", "DUPE:TASK-0901:TASK-0902", "marina-demo", "", nil ].each { assert_nil Nav.record_path(it), it.inspect }
  end

  test "keeps keys and number keys unique" do
    assert_equal Nav.entries.map(&:key).uniq, Nav.entries.map(&:key)
    numbers = Nav.entries.filter_map(&:number)
    assert_equal numbers.uniq, numbers
  end

  test "adds an extension's entry after the Core's own" do
    batches = Nav::Entry.new(key: "fornadas", label: "batches.nav.label", path: "/fornadas", number: "8", section: :main)

    entries = Nav.entries(extensions: [ batches ])

    assert_equal "fornadas", entries.select { it.section == :main }.last.key
    assert_equal Nav::CORE, entries - [ batches ]
  end

  test "refuses an extension entry that takes a Core key or number key" do
    [ { key: "inicio", number: "8" }, { key: "fornadas", number: "3" } ].each do |taken|
      entry = Nav::Entry.new(label: "batches.nav.label", path: "/fornadas", section: :main, **taken)

      assert_raises(ArgumentError, taken.inspect) { Nav.entries(extensions: [ entry ]) }
    end
  end

  test "marks the entry the path is under, and only it" do
    assert_equal "inicio", Nav.current("/")&.key
    assert_equal "tarefas", Nav.current("/tarefas/TASK-0901")&.key
    assert_equal "linha-do-tempo", Nav.current("/linha-do-tempo")&.key
    assert_nil Nav.current("/tarefasx")
    assert_nil Nav.current("/atividade")
  end

  test "lists Configurações' sections under /configuracoes, Visão geral first and Novidades where the version points" do
    assert_equal "/configuracoes", Nav::SETTINGS.first.path
    assert Nav::SETTINGS.all? { it.path == "/configuracoes" || it.path.start_with?("/configuracoes/") }
    assert_equal Nav::SETTINGS.size, Nav::SETTINGS.map(&:path).uniq.size
    assert_includes Nav::SETTINGS.map(&:path), Nav::NEWS_PATH
    assert Nav::SETTINGS.all? { I18n.exists?(it.label, :"pt-BR") }
  end

  test "finds the Configurações section a path is in" do
    assert_equal "overview", Nav.current_setting("/configuracoes").key
    assert_equal "memory", Nav.current_setting("/configuracoes/memoria").key
    assert_equal "news", Nav.current_setting(Nav::NEWS_PATH).key
    assert_equal "overview", Nav.current_setting("/configuracoes/desconhecida").key
    assert_nil Nav.current_setting("/configuracoesx")
    assert_nil Nav.current_setting("/")
  end
end
