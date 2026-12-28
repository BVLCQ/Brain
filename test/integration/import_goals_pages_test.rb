require "test_helper"
require_relative "../support/brain2_folder"
require_relative "../support/brain2_program"
require_relative "../support/empty_brain"

# Brain 2's own numbers for the goals on the import's report (P9-01d, Q-111 A), and the copy they came from when something differs.
class ImportGoalsPagesTest < ActionDispatch::IntegrationTest
  include Brain2Folder, Brain2Program, EmptyBrain, DiskFixtures

  REPORT = "/configuracoes/instancia/importar/relatorio"
  COPY = "/configuracoes/instancia/importar/copia"

  setup do
    empty_the_brain
    acting_as(:owner) { Extension.turn_on("brain2_import") }
    @folders = Pathname(Dir.mktmpdir("brain2-folder-"))
    @folder = write_program(write_bakery(@folders.join("padaria")))
    hand_python
    get dev_session_path
  end

  teardown { FileUtils.rm_rf(@folders) }

  test "says equal numbers are equal, folded, with no word of a copy" do
    import
    get REPORT

    assert_select "[data-import-verdict=left]", text: /Os registros batem/
    assert_equal [ [ "GOAL-1", "0% · em risco", "0% · em risco", "ok" ] ], goals_shown
    assert_select "[data-import-part=goals]:not([open]) summary .badge", 0
    assert_select "[data-import-part=goals] thead th:first-child", text: "Objetivo"
    assert_select "[data-import-part=goals]", text: /cópia temporária da pasta. A pasta não foi alterada\./
    assert_select "[data-import-copy]", 0
    assert_no_broken_text
  end

  test "marks the numbers that differ, says so first, and deletes the copy at one press" do
    write_program(@folder, goals: { "GOAL-1" => [ nil, "em-dia" ], "GOAL-7" => [ 100, "concluido" ] })
    import
    get REPORT

    assert_select "[data-import-verdict=differs]", text: /Os registros batem, mas 2 objetivos têm números diferentes nos dois Brains/
    assert_equal [ [ "GOAL-1", "– · em dia", "0% · em risco", "diferente" ], [ "GOAL-7", "100% · concluído", "–", "diferente" ] ], goals_shown
    assert_select "[data-import-part=goals][open] summary .badge", text: "diferente"
    assert_select "[data-import-part=goals] a", 1, "no page here for a goal that is only there"
    path = Brain2::Import::Copy.kept.path
    assert_select "[data-import-copy]", text: /#{Regexp.escape(path.to_s)}/
    assert_select "[data-import-copy] form[action='#{COPY}'] button[aria-keyshortcuts=x]", text: "Apagar a cópia"
    assert_not_includes response.body, "Título de GOAL"
    assert_no_broken_text

    assert_select "[data-import-copy]", text: /O programa do Brain 2 rodou nesta cópia/
    assert_difference -> { Event.where(action: "run_import_copy_deleted").count } do
      delete COPY
    end
    assert_redirected_to REPORT
    assert_not_predicate path, :exist?
    follow_redirect!
    assert_select "#toasts", text: /Cópia temporária apagada/
    assert_select "[data-import-copy]", 0
    assert_select "[data-import-part=goals][open]", 1, "what differs still does"
    assert_no_difference -> { Event.count } do
      delete COPY
    end
    assert_redirected_to REPORT, "a second tab's press finds nothing left to do"
  end

  test "says that some of the copy stayed, and goes on offering to delete it" do
    write_program(@folder, goals: {})
    import
    held = Brain2::Import::Copy.kept.path.join("instance/config").tap { it.chmod(0o500) }

    delete COPY
    follow_redirect!
    assert_select "#toasts", text: /1 arquivo da cópia não pôde ser apagado/
    assert_select "[data-import-copy]", 1
  ensure
    held&.chmod(0o700)
  end

  test "has words for every reason there are no numbers, and for an import of before" do
    import
    run = Run.find_by!(kind: Brain2::Import::KIND)
    whole = run.arguments["report"]

    { **Brain2::Import::Comparison::WHYS.index_with { { "why" => it } }, "never" => nil }.each do |why, brain2|
      run.update_columns(arguments: run.arguments.merge("report" => { **whole.except("brain2"), "brain2" => brain2 }.compact))
      get REPORT
      assert_select "[data-import-part=goals]:not([open]) [data-import-uncompared=#{why}]", text: /\AEstes são os números deste Brain/
      assert_select "[data-import-part=goals] summary .badge", text: "sem comparação"
      assert_select "[data-import-verdict=left] p:first-child", text: /Os registros batem; .*Os objetivos não foram comparados com os do Brain 2/
      assert_no_broken_text
    end
    assert_equal (Brain2::Import::Comparison::WHYS + %w[ never ]).sort, I18n.t("configurations.imports.report_body.uncompared").keys.map(&:to_s).sort
  end

  test "never says that everything matches, nor in green, when the goals were not compared" do
    import
    run = Run.find_by!(kind: Brain2::Import::KIND)
    whole = run.arguments["report"].merge("adjusted" => {})
    whole["files"] = whole["files"].merge("left_out" => {}, "missing" => { "count" => 0, "names" => [], "rest" => {} }, "found" => whole["files"]["copied"] + whole["files"]["repeated"]["count"])

    run.update_columns(arguments: run.arguments.merge("report" => whole))
    get REPORT
    assert_select ".alert-success[data-import-verdict=match] p:first-child", text: /\ATudo bate/

    run.update_columns(arguments: run.arguments.merge("report" => whole.merge("brain2" => { "why" => "no_python" })))
    get REPORT
    assert_select ".alert-warning[data-import-verdict=uncompared] p:first-child", text: /\AOs registros batem: \d+ de \d+ eventos\. Os objetivos não foram comparados com os do Brain 2/
    assert_select ".alert-success", 0
    assert_not_includes response.body, "Tudo bate"
    assert_no_broken_text
  end

  test "says first, in red, that his folder changed while the program ran, and never that it did not" do
    just_after(Brain2::Import::Comparison.machine, :run) { @folder.join("brainlib/core.py").open("a") { it.puts } }
    import
    get REPORT

    assert_select ".alert-error[data-import-verdict=altered] p:first-child", text: /\AA pasta do Brain 2 mudou enquanto o programa dele rodava/
    assert_select "[data-import-verdict] p:nth-child(2)", text: /Os registros batem/
    assert_select "[data-import-copy]", text: /Só a apague depois de conferir a pasta/
    assert_not_includes response.body, "não foi alterada"
    assert_no_broken_text
  end

  test "gives no verdict while the numbers are on their way, and once that was cut tells what came and offers to go on" do
    run = start
    just_before(Brain2::Import::Comparison.machine, :run) do
      get REPORT
      raise RunKinds::Crash
    end
    assert_raises(RunKinds::Crash) { run.execute_now }
    assert_select "#run_#{run.id}", text: /Tudo já entrou. Falta comparar/
    assert_select "[data-import-verdict]", 0
    assert_not_includes response.body, "Nada entrou"

    get REPORT
    assert_select "#run_#{run.id}", text: /parou no meio. O que veio está inteiro aqui/
    assert_select "[data-command=run-resume][aria-keyshortcuts=t]"
    assert_select "[data-import-verdict=left]"
    assert_not_includes response.body, "Nada entrou"
    assert_equal shortcuts.uniq, shortcuts, "a key has one control"

    post run_resumption_path(run)
    Run.find(run.id).execute_now
    get REPORT
    assert_select "#run_#{run.id}", 0
    assert_equal "ok", goals_shown.sole.last
  end

  test "is no agent's to delete" do
    write_program(@folder, goals: {})
    import
    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write relay ]) }.token
    reset!

    delete COPY, params: { quote: "pode apagar" }, headers: { "Authorization" => "Bearer #{token}", "Accept" => "application/json" }
    assert_includes [ 401, 403, 404, 406, 422 ], response.status
    delete COPY
    assert_predicate Brain2::Import::Copy.kept, :present?, "nor somebody's with no session"
  end

  private
    def start
      looked = acting_as(:owner) { Brain2::Import.look(@folder.to_s).symbolize_keys }
      acting_as(:owner) { Brain2::Import.start(**looked) }.then { Run.find(it.id) }
    end

    def import = start.execute_now
    def goals_shown = css_select("[data-import-part=goals] tbody tr").map { |row| row.css("td").map { it.text.strip } }
    def shortcuts = css_select("main [aria-keyshortcuts]").map { it["aria-keyshortcuts"] }
end
