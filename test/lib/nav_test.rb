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
      "WIN-0001" => "/conquistas/WIN-0001", "PUB-0001" => "/exportacoes/PUB-0001" }.each { |code, path| assert_equal path, Nav.record_path(code), code }
  end

  test "has no page for a code with no area of the Core, or for what is not a code" do
    [ "FOCUS-0001", "MSG-0001", "DUPE:TASK-0901:TASK-0902", "marina-demo", "", nil ].each { assert_nil Nav.record_path(it), it.inspect }
  end

  test "keeps keys and number keys unique" do
    assert_equal Nav.entries.map(&:key).uniq, Nav.entries.map(&:key)
    numbers = Nav.entries.filter_map(&:number)
    assert_equal numbers.uniq, numbers
  end

  test "gives extension pages only keys no Core page holds, and Portfólio its 5" do
    assert_equal %w[ 8 9 0 ], Nav::EXTENSION_NUMBERS
    assert_empty Nav::EXTENSION_NUMBERS & Nav::CORE.filter_map(&:number)
    assert_equal({ "portfolio" => "5" }, Nav::RESERVED_NUMBERS)
  end

  # O-09: each extension page takes the next free key of 8, 9 and 0, in the order the extensions were turned on.
  test "gives extension pages 8, 9 and 0 in the order their extensions were turned on, and none past the third" do
    pages = { "padaria" => %w[ fornadas ], "confeitaria" => %w[ bolos tortas ], "cafe" => %w[ cafes ] }
    switches = [ [ "confeitaria", true ], [ "padaria", true ], [ "cafe", true ] ]

    assert_equal({ "bolos" => "8", "tortas" => "9", "fornadas" => "0" },
      Nav.default_numbers(pages, switches:, on: %w[ confeitaria padaria cafe ]))
  end

  test "keeps a page's key while another extension goes off, and gives the freed key to the next turned on" do
    pages = { "padaria" => %w[ fornadas ], "confeitaria" => %w[ bolos ], "cafe" => %w[ cafes ], "sorveteria" => %w[ sorvetes ] }
    switches = [ [ "padaria", true ], [ "confeitaria", true ], [ "padaria", false ] ]

    assert_equal({ "bolos" => "9" }, Nav.default_numbers(pages, switches:, on: %w[ confeitaria ]))

    switches += [ [ "cafe", true ], [ "padaria", true ], [ "sorveteria", true ] ]
    assert_equal({ "bolos" => "9", "cafes" => "8", "fornadas" => "0" },
      Nav.default_numbers(pages, switches:, on: %w[ confeitaria cafe padaria sorveteria ]))
  end

  test "gives a waiting page the key that frees, and a page with no switch recorded what is free" do
    pages = { "a" => %w[ a ], "b" => %w[ b ], "c" => %w[ c ], "d" => %w[ d ], "e" => %w[ e ] }
    switches = [ [ "a", true ], [ "b", true ], [ "c", true ], [ "d", true ], [ "b", false ] ]

    assert_equal({ "a" => "8", "c" => "0", "d" => "9" }, Nav.default_numbers(pages, switches:, on: %w[ a c d ]))
    assert_equal({ "a" => "8", "c" => "0", "d" => "9" }, Nav.default_numbers(pages, switches:, on: %w[ a c d e ]))
    assert_equal({ "e" => "8" }, Nav.default_numbers(pages, switches: [], on: %w[ e ]))
  end

  test "lets a waiting page take a freed key at once, so an extension turned on later never takes it" do
    pages = { "a" => %w[ a ], "b" => %w[ b ], "c" => %w[ c ], "d" => %w[ d ], "e" => %w[ e ] }
    switches = [ [ "a", true ], [ "b", true ], [ "c", true ], [ "d", true ], [ "b", false ], [ "e", true ] ]

    assert_equal({ "a" => "8", "c" => "0", "d" => "9" }, Nav.default_numbers(pages, switches:, on: %w[ a c d e ]))

    switches += [ [ "a", false ], [ "b", true ] ]
    assert_equal({ "c" => "0", "d" => "9", "e" => "8" }, Nav.default_numbers(pages, switches:, on: %w[ c d e b ]))
  end

  test "gives Portfólio its 5, outside the extension keys" do
    pages = { "opportunities" => %w[ portfolio ], "padaria" => %w[ fornadas ] }

    assert_equal({ "portfolio" => "5", "fornadas" => "8" },
      Nav.default_numbers(pages, switches: [ [ "opportunities", true ], [ "padaria", true ] ], on: %w[ opportunities padaria ]))
  end

  test "never hands out a key the owner set, and gives no default to a page whose key he set" do
    pages = { "padaria" => %w[ fornadas ], "confeitaria" => %w[ bolos ] }
    switches = [ [ "padaria", true ], [ "confeitaria", true ] ]

    assert_equal({ "bolos" => "9" }, Nav.default_numbers(pages, switches:, on: %w[ padaria confeitaria ],
      owner_keys: { "fornadas" => "0", "decisoes" => "8" }))
  end

  test "lets the owner's key win over a Core default, and clear any key" do
    entries = Nav.entries(owner_keys: { "decisoes" => "2", "pessoas" => nil })

    assert_equal "2", entries.find { it.key == "decisoes" }.number
    assert_nil entries.find { it.key == "tarefas" }.number
    assert_equal "2", entries.find { it.key == "tarefas" }.default
    assert_nil entries.find { it.key == "pessoas" }.number
    numbers = entries.filter_map(&:number)
    assert_equal numbers.uniq, numbers
  end

  test "holds as the Core's every address the app routes, and draws the extensions' pages last" do
    routes = Rails.application.routes.routes.reject { it.name.in?(%w[ extension_page settings_panel ]) }
    roots = routes.filter_map { it.path.spec.to_s[%r{\A/([^/(.:*]+)}, 1] }.uniq

    assert_includes roots, "tarefas"
    roots.each { assert Nav.core_path?("/#{it}"), "/#{it} is routed by the Core but not in Nav::CORE_ROOTS" }

    app = Rails.application.routes.routes.select { it.defaults[:controller] && !it.defaults[:controller].start_with?("rails/", "active_storage/", "turbo/", "action_mailbox/") }
    assert_equal "extension_page", app.last.name
  end

  test "knows the Core's addresses, which no extension page takes" do
    %w[ / /tarefas /tarefas/TASK-0901 /revisao /atividade/hoje /ir-para /configuracoes/fornadas /dev/session /manifest /service-worker /parado /celular /hooks/recall ].each do |path|
      assert Nav.core_path?(path), path
    end
    %w[ /fornadas /fornadas/BATCH-0001 /tarefasx /foco ].each { assert_not Nav.core_path?(it), it }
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
    assert Nav::NEWS_PATH.start_with?("/configuracoes/")
    assert_equal [ "Atualização e Novidades" ], Nav::SETTINGS.map { I18n.t(it.label) }.grep(/Novidades/), "the menu names it once"
    assert Nav::SETTINGS.all? { I18n.exists?(it.label, :"pt-BR") }
  end

  test "finds the Configurações section a path is in" do
    assert_equal "overview", Nav.current_setting("/configuracoes").key
    assert_equal "memory", Nav.current_setting("/configuracoes/memoria").key
    assert_equal "update", Nav.current_setting(Nav::NEWS_PATH).key
    assert_nil Nav.current_setting("/configuracoes/desconhecida"), "Visão geral owns only its own address"
    assert_nil Nav.current_setting("/configuracoesx")
    assert_nil Nav.current_setting("/")
  end
end
