require "test_helper"

# The activity drawer's lines (E-10, #273): each action in its own words, from the event's own fields, escaped.
class ActivityDrawerTest < ActionDispatch::IntegrationTest
  include QueryCounting

  setup { get dev_session_path }

  test "words each of the updater's events in its own line" do
    update_event "update_started", presence: "owner", actor_kind: "owner", particulars: { from: "3.0.1", to: "3.0.2" }
    update_event "update_applied", particulars: { from: "3.0.1", to: "3.0.2" }
    update_event "update_rolled_back", particulars: { from: "3.0.1", to: "3.0.3", reason: "health" }
    update_event "update_failed", particulars: { from: "3.0.1", to: "3.0.4", reason: "download", rollback: "none" }

    assert_equal [
      "Sistema · Não conseguiu atualizar o Brain para a 3.0.4; nada mudou",
      "Sistema · Viu a 3.0.3 não passar e voltou o Brain para a 3.0.1",
      "Sistema · Atualizou o Brain para a 3.0.2",
      "Você · Começou a atualizar o Brain para a 3.0.2"
    ], drawer_lines.first(4)
  end

  test "words a failed update by how far it got back, and claims nothing for one recorded without it" do
    Update.job.start({ "version" => "3.0.4", "from" => "3.0.1" })
    Update.job.finish(:failed, reason: :interrupted, rollback: "incomplete", journal: "refused")
    Update::Outcome.settle
    assert_equal "incomplete", Event.where(action: "update_failed").sole.particulars["rollback"]

    update_event "update_failed", particulars: { to: "3.0.5", rollback: "start_failed" }
    update_event "update_failed", particulars: { to: "3.0.6" }
    update_event "update_failed", particulars: { to: "3.0.7", rollback: "something new" }

    assert_equal [
      "Sistema · Não conseguiu atualizar o Brain para a 3.0.7",
      "Sistema · Não conseguiu atualizar o Brain para a 3.0.6",
      "Sistema · Não conseguiu atualizar o Brain para a 3.0.5; nada mudou",
      "Sistema · Não conseguiu atualizar o Brain para a 3.0.4 nem voltar sozinho; seus dados estão guardados nas pastas da atualização"
    ], drawer_lines.first(4)
  end

  test "records a failure the updater refused before touching anything as changing nothing" do
    Update.job.start({ "version" => "3.0.4", "from" => "3.0.1" })
    Update.job.finish(:failed, reason: :unexpected)
    Update::Outcome.settle

    assert_equal "none", Event.where(action: "update_failed").sole.particulars["rollback"]
    assert_equal "Sistema · Não conseguiu atualizar o Brain para a 3.0.4; nada mudou", drawer_lines.first
  end

  test "words a particular an older event lacks by what it means in that action" do
    Event.create!(action: "task_unmerged", eventable: tasks(:forno), code: tasks(:forno).code, presence: "owner", actor_kind: "owner",
      occurred_on: Current.today, prov: "declarado", particulars: {})

    assert_equal "Você · Desfez a unificação de outra tarefa em TASK-0901", drawer_lines.first
  end

  test "words an older event that lacks a particular its line names, with no blank and no raw key" do
    update_event "update_rolled_back", particulars: {}
    update_event "update_started", presence: "owner", actor_kind: "owner", particulars: { to: { "nested" => "x" } }

    assert_equal [ "Você · Começou a atualizar o Brain para a versão nova", "Sistema · Viu a versão nova não passar e voltou o Brain para a versão anterior" ],
      drawer_lines.first(2)
  end

  test "escapes what the event holds and keeps it to one short line" do
    Event.create!(action: "task_involved", eventable: tasks(:forno), code: tasks(:forno).code, presence: "agent", actor_kind: "agent",
      actor_name: "<b>claude</b>", occurred_on: Current.today, prov: "doc", particulars: { person: "<img src=x onerror=alert(1)> #{"a" * 200}" })

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }

    row = css_select("tbody tr").first
    what = row.at_css("[data-activity-what]").text
    assert_empty row.css("img, b")
    assert_equal "Agente “<b>claude</b>”", row.at_css("[data-activity-who]").text
    assert_match "Envolveu <img src=x onerror=alert(1)> aaa", what
    assert_operator what.size, :<, 150
    assert_no_match(/ /, what)
  end

  test "links each entry to its record and says the signal an autonomous change rested on, reading every signal at once" do
    acting_as(:agent) { tasks(:forno).close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904") }
    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }

    assert_select "tbody tr:first-child" do
      assert_select "td:nth-child(4) a.b-code[href=?]", "/tarefas/TASK-0901", text: "TASK-0901"
      assert_select "[data-activity-who]", "Agente claude-code"
      assert_select "[data-activity-what]", "Fechou TASK-0901"
      assert_select "[data-activity-evidence]", "evidência: card movido para Concluído"
    end
    few = queries_in { get activity_path, headers: { "Turbo-Frame" => "activity_entries" } }

    acting_as(:unattended) { [ tasks(:centeio), tasks(:cardapio) ].each { it.close(evidence: evidences(:reuniao_obra), prov: "observado", source: "SRC-0901") } }
    many = queries_in { get activity_path, headers: { "Turbo-Frame" => "activity_entries" } }

    assert_select "[data-activity-evidence]", 3
    assert_equal few, many
  end

  test "opens the frame's links on the page, and links the day's autonomous changes at its foot" do
    get root_path

    assert_select "#activity turbo-frame#activity_entries[target=_top]"
    assert_select "#activity a[href=?]", activity_done_alone_path, text: "O que o agente fez sozinho hoje"
  end

  private
    def update_event(action, presence: "system", actor_kind: "system", particulars:)
      Event.create!(action:, eventable_type: "Update::Apply", presence:, actor_kind:, occurred_on: Current.today, prov: "sistema", particulars:)
    end

    # Each row's who and what, "Sistema · Atualizou o Brain para a 3.0.2".
    def drawer_lines
      get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
      css_select("tbody tr").map { |row| row.css("[data-activity-who], [data-activity-what]").map { it.text.squish }.join(" · ") }
    end
end
