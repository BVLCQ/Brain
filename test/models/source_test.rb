require "test_helper"

# A source's reads (G-03, spec/07 §7, ADR-0019; Brain 2's `watch since` and the pull record `snapshot` kept, the cases of
# test_watch.py and test_watch_sources.py): where each read starts, worked out by Brain, and how the agent's report of a
# read moves the source's history. What is read, and how, stays the present owner's (test/models/settings_writes_b_test.rb).
class SourceTest < ActiveSupport::TestCase
  setup do
    travel_to Time.utc(2026, 12, 18, 10)
    turn_on "slack"
    @slack = acting_as(:owner) { Source.add(kind: "slack", key: "slack-padaria", window: "2d", read_tools: [ "mcp__conector__ler_canal" ]) }
  end

  # -- where a read starts ----------------------------------------------------------------------------------------------

  test "starts the first read the window back, a week when the source names none" do
    turn_on "google"
    week = acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-da-padaria") }

    assert_equal 2.days.ago, @slack.since
    assert_equal 7.days.ago, week.since
    assert_equal [ :first, :first ], [ @slack.since_reason, week.since_reason ]
  end

  test "starts every later read two hours before the last good one, however long the window" do
    @slack.update_columns(last_pulled_at: 3.hours.ago)
    assert_equal 5.hours.ago, @slack.since
    assert_equal :since_last, @slack.since_reason

    @slack.update_columns(last_pulled_at: 5.days.ago)
    assert_equal 5.days.ago - 2.hours, @slack.since, "a missed run widens the next read past the window on its own"
  end

  test "never reaches back past 14 days, and never starts after now" do
    @slack.update_columns(last_pulled_at: 20.days.ago)
    assert_equal 14.days.ago, @slack.since
    assert_equal :capped, @slack.since_reason

    @slack.update_columns(last_pulled_at: 14.days.ago + 2.hours)
    assert_equal 14.days.ago, @slack.since
    assert_equal :since_last, @slack.since_reason, "exactly at the cap is still since the last read"

    @slack.update_columns(last_pulled_at: 1.day.from_now)
    assert_equal Time.current, @slack.since, "a clock that ran ahead never starts a read in the future"
  end

  test "gives no start to a source read on change" do
    turn_on "google"
    doc = acting_as(:owner) { Source.add(kind: "drive-doc", key: "receita-do-pao") }

    assert_nil doc.since
    assert_equal :on_change, doc.since_reason
  end

  # -- the agent's report ---------------------------------------------------------------------------------------------

  test "moves the last read and clears the failures on a good read, with news or none" do
    @slack.update_columns(consecutive_failures: 3, last_error: "timeout")

    acting_as(:agent) { @slack.report(outcome: "sem_novidade", prov: "observado", source: "slack-padaria") }

    assert_equal [ Time.current, 0, nil ], @slack.reload.then { [ it.last_pulled_at, it.consecutive_failures, it.last_error ] }
    event = Event.where(action: "source_read").sole
    assert_equal [ "sem_novidade", 3, "agent", "observado", "slack-padaria" ],
      [ event.particulars["outcome"], event.particulars["after_failures"], event.presence, event.prov, event.source ]
    assert_equal 2.hours.ago, @slack.since, "the next read starts at this one, less the overlap"
  end

  test "counts a failure and keeps its message, moving nothing else, so the next read reaches back further" do
    acting_as(:unattended) { @slack.report(outcome: "novidades", prov: "observado", source: "slack-padaria") }
    travel 1.day

    2.times { acting_as(:unattended) { @slack.report(outcome: "falhou", error: "o conector não respondeu", prov: "observado", source: "slack-padaria") } }

    assert_equal [ 1.day.ago, 2, "o conector não respondeu" ], @slack.reload.then { [ it.last_pulled_at, it.consecutive_failures, it.last_error ] }
    assert @slack.failing?
    assert_equal [ 1, 2 ], Event.where(action: "source_failed").order(:id).map { it.particulars["failures"] }
    assert_equal 1.day.ago - 2.hours, @slack.since
  end

  test "keeps an error as one plain line: no escapes, controls, line breaks or credentials, and capped" do
    error = "\e[31mfalhou\e[0m em https://heitor-demo:segredo-demo@slack.example/api tente\u0085de novo‮\n#{"x" * 900}"

    acting_as(:agent) { @slack.report(outcome: "falhou", error:, prov: "observado", source: "slack-padaria") }

    kept = @slack.reload.last_error
    assert kept.start_with?("falhou em https://slack.example/api tente de novo x"), kept
    assert_no_match(/[\e \u0085‮\n]|segredo/, kept)
    assert_equal Source::ERROR_LIMIT, kept.length
    assert_equal kept, Event.where(action: "source_failed").sole.particulars["error"]
  end

  # PR #347's review: a password with an `@` in it, a bearer, a token or key named in the message, and a Slack token.
  test "keeps no credential a connector names in its error" do
    error = "401 em https://heitor-demo:p@ss@slack.example/api · Authorization: Bearer abc.def-ghi · ?token=tok-demo&canal=pao · " \
      "api_key: chave-demo · password=senha-demo · xoxb-1234-demo · token expirado"

    acting_as(:agent) { @slack.report(outcome: "falhou", error:, prov: "observado", source: "slack-padaria") }

    kept = @slack.reload.last_error
    assert_no_match(/p@ss|ss@|abc\.def|tok-demo|chave-demo|senha-demo|xoxb/, kept)
    assert_includes kept, "https://slack.example/api"
    assert_includes kept, "Bearer ***"
    assert_includes kept, "&canal=pao", "what follows the token stays"
    assert_includes kept, "token expirado", "a word after the name with no value is no secret"
  end

  test "refuses a failure without its message, and a report for a source that is off or whose extension is off" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { @slack.report(outcome: "falhou", error: " \e[0m ", prov: "observado", source: "x") } }
    assert_equal "error", error.details[:field]

    acting_as(:owner) { @slack.revise(enabled: false) }
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { @slack.report(outcome: "novidades", prov: "observado", source: "x") } }
    assert_match "está desligada", error.message

    turn_on "jira"
    jira = acting_as(:owner) { Source.add(kind: "jira", key: "jira-reforma") }
    turn_off "jira"
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { jira.report(outcome: "novidades", prov: "observado", source: "x") } }
    assert_match "extensão jira está desligada", error.message

    assert_equal [ 0, nil ], [ Source.sum(:consecutive_failures), Source.maximum(:last_pulled_at) ]
    assert_empty Event.where(action: %w[ source_read source_failed ])
  end

  test "takes a report from every presence, an agent's stated with its provenance" do
    %i[ owner relay agent unattended ].each do |who|
      acting_as(who) { @slack.report(outcome: "novidades", **provenance_of(who)) }
    end

    assert_equal %w[ owner agent agent unattended ], Event.where(action: "source_read").order(:id).pluck(:presence)
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { @slack.report(outcome: "novidades") } }
    assert_equal "prov", error.details[:field]
  end

  # spec/06 §7: the door's own two sources, which it creates and never re-points.
  test "lists the opportunity door's own sources in any presence while the door is open, and its owner takes one off" do
    acting_as(:owner) { Extension.turn_on("opportunity_drive", consent: %w[ opportunity_drive ]) }

    folder = acting_as(:unattended) { Source.list_for_door("opportunity_drive", kind: "drive", key: "pasta-oportunidades", extension: "opportunity_drive") }
    doc = acting_as(:agent) { Source.list_for_door("opportunity_drive", kind: "drive-doc", key: "opp-0001-forno", extension: "opportunity_drive") }

    assert_equal [ [ "drive", "7d", true ], [ "drive-doc", nil, true ] ], [ folder, doc ].map { [ it.kind, it.window, it.enabled ] }
    event = Event.where(action: "source_listed").order(:id).first
    assert_equal [ "unattended", "sistema", "opportunity_drive", "opportunity_drive" ], [ event.presence, event.prov, event.source, event.particulars["door"] ]

    acting_as(:owner) { event.undo }
    assert_not Source.exists?(folder.id)
  end

  test "lets the door only list, never re-point or turn back on a source, and only its own kinds while it is open" do
    turn_on "google"
    off = acting_as(:owner) { Source.add(kind: "drive-doc", key: "opp-0002-vitrine").tap { it.revise(enabled: false) } }
    attempt = ->(kind: "drive-doc", key: "opp-0002-vitrine", extension: "opportunity_drive") do
      acting_as(:unattended) { Source.list_for_door("opportunity_drive", kind:, key:, extension:) }
    end

    error = assert_raises(Brain::Error::Validation) { attempt.call }
    assert_match "só a porta opportunity_drive, ligada", error.message

    acting_as(:owner) { Extension.turn_on("opportunity_drive", consent: %w[ opportunity_drive ]) }
    assert_no_difference -> { Event.count } do
      assert_equal [ off.id, false ], attempt.call.then { [ it.id, it.enabled ] }
    end
    [ { kind: "gmail", key: "caixa" }, { extension: "opportunities" }, { extension: nil } ].each do |other|
      assert_raises(Brain::Error::Validation, other.inspect) { attempt.call(**other) }
    end
    assert_equal 1, Source.where(kind: "drive-doc").count
  end

  test "takes for the door the source only a link had put there, so an unlink leaves it" do
    acting_as(:owner) { Extension.turn_on("opportunity_drive", consent: %w[ opportunity_drive ]); extensions(:processes).turn_on }
    document = "receita-do-levain"
    link = acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "playbook", ref: document, watch: true) }

    2.times { acting_as(:unattended) { Source.list_for_door("opportunity_drive", kind: "drive-doc", key: document, extension: "opportunity_drive") } }
    assert_equal %w[ source_added source_listed ], link.watched_source.events.order(:id).pluck(:action), "claimed once"

    acting_as(:owner) { link.unlink }
    assert_equal document, Source.find_by!(kind: "drive-doc").key
  end

  test "lists a door's source through the public extension API only as the door's extension, inside a command of its own" do
    acting_as(:owner) { Extension.turn_on("opportunity_drive", consent: %w[ opportunity_drive ]) }
    list = -> { Brain::Extensions::Sources.list_for_door("opportunity_drive", kind: "drive", key: "pasta-oportunidades") }

    acting_as(:unattended) do
      assert_raises(Brain::Error::Validation, "the Core is no door's extension") { list.call }
      error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions.acting_as("opportunity_drive") { list.call } }
      assert_equal :write_outside_command, error.reason
    end
    assert_not Source.exists?(kind: "drive")
  end

  test "finds a source by its key, by its kind too when two kinds share the key" do
    assert_equal @slack, Source.for_key("slack-padaria")
    assert_nil Source.for_key("slack-outra")

    turn_on "jira"
    jira = acting_as(:owner) { Source.add(kind: "jira", key: "slack-padaria") }
    error = assert_raises(Brain::Error::Validation) { Source.for_key("slack-padaria") }
    assert_equal [ "kind", true ], [ error.details[:field], error.message.include?("jira, slack") ]
    assert_equal jira, Source.for_key("slack-padaria", kind: "jira")
  end

  # -- the kinds an extension registers (P4-12, P4-13, N-02, spec/11 §3) ------------------------------------------------

  test "knows a kind only through its extension: google's four, and one of each of the others, with none the Core's" do
    assert_equal({ "gmail" => "google", "gcal" => "google", "drive" => "google", "drive-doc" => "google", "github" => "git_repos",
      "slack" => "slack", "jira" => "jira", "granola" => "granola" }, Source::Kind.all.to_h { [ it.key, it.extension ] })
  end

  test "offers only the kinds of the extensions that are on, by name, and takes nothing new of one that is off" do
    turn_off "slack"
    assert_empty Source.offered_kinds, "the Core brings no kind of its own"
    turn_on "google", "granola", "jira", "slack"
    assert_equal [ "Agenda · Google", "Documento do Drive · Google", "Drive · Google", "Gmail · Google", "Granola", "Jira", "Slack" ], Source.offers.map(&:option)
    source = acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-da-padaria", window: "2d") }

    turn_off "google"
    assert_not_includes Source.offered_kinds, "gmail"
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-nova") } }
    assert_equal [ "kind", "source_added: a extensão Google, que lê fontes do tipo Gmail, está desligada; ligue-a em Extensões antes" ],
      [ error.details[:field], error.message ]
    assert source.reload.valid?, "the row it has stays valid (R14)"
    acting_as(:owner) { source.revise(window: "3d") }
    assert_equal "3d", source.reload.window
  end

  test "keeps a source through its extension turned off and on again: its row and events untouched, only its reads stopped" do
    turn_on "google"
    source = acting_as(:owner) { Source.add(kind: "drive-doc", key: "receita-do-pao", read_tools: [ "mcp__conector__ler_documento" ]) }
    acting_as(:agent) { source.report(outcome: "falhou", error: "timeout", prov: "observado") }
    before = [ source.reload.attributes, source.events.pluck(:id, :action) ]

    turn_off "google"
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { source.report(outcome: "novidades", prov: "observado") } }
    assert_match "extensão google está desligada", error.message
    assert_equal before, [ source.reload.attributes, source.events.pluck(:id, :action) ]

    turn_on "google"
    acting_as(:agent) { source.report(outcome: "novidades", prov: "observado") }
    assert_equal 0, source.reload.consecutive_failures
  end

  # The review of P4-13b: Saúde and Visão geral warned for ever of a source nothing reads.
  test "warns of a source that keeps failing only while it is read: not with its extension off, again when it is back, until a good read" do
    turn_on "google"
    source = acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-da-padaria") }
    2.times { acting_as(:agent) { source.report(outcome: "falhou", error: "timeout", prov: "observado") } }
    levels = -> { [ Health::Checks.sources.level, Configurations::Overview.new.lines.find { it.setting.key == "sources" }.level ] }
    assert_equal %w[ aviso aviso ], levels.call

    turn_off "google"
    assert_equal %w[ ok ok ], levels.call
    turn_on "google"
    assert_equal %w[ aviso aviso ], levels.call
    acting_as(:owner) { source.revise(enabled: false) }
    assert_equal %w[ ok ok ], levels.call
    acting_as(:owner) { source.revise(enabled: true) }

    acting_as(:agent) { source.report(outcome: "sem_novidade", prov: "observado") }
    assert_equal %w[ ok ok ], levels.call
  end

  test "brings back a source taken off, as it was, though its extension went off meanwhile" do
    turn_on "google"
    source = acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-da-padaria", window: "2d", read_tools: [ "mcp__conector__ler_caixa" ]) }
    before = source.reload.attributes.except("created_at", "updated_at")
    acting_as(:owner) { source.remove }
    turn_off "google"

    acting_as(:owner) { Event.where(action: "source_removed").sole.undo }
    assert_equal before, Source.find(source.id).attributes.except("created_at", "updated_at")
  end

  test "reads with the owner's list, else with the kind's own tools for the agent that asks" do
    turn_on "google"
    source = acting_as(:owner) { Source.add(kind: "gcal", key: "agenda-da-padaria") }

    assert_empty source.read_tools, "the row keeps only what the owner named"
    assert_equal %w[ mcp__claude_ai_Google_Calendar__list_events ], source.tools_for("claude-code")
    assert_equal [ [], [] ], [ source.tools_for("codex"), source.tools_for(nil) ], "no agent but the proven one has a list"

    acting_as(:owner) { source.revise(read_tools: [ "mcp__conector__listar_agenda" ]) }
    assert_equal [ %w[ mcp__conector__listar_agenda ] ] * 2, [ source.tools_for("claude-code"), source.tools_for("codex") ]
  end

  test "refuses a kind no loaded extension reads, naming the ones offered, or what to turn on when there is none" do
    turn_on "jira"
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Source.add(kind: "balcao", key: "balcao-padaria") } }

    assert_equal [ "kind", "source_added: tipo de fonte 'balcao' não existe — use jira, slack" ], [ error.details[:field], error.message ]

    turn_off "jira", "slack"
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Source.add(kind: "balcao", key: "balcao-padaria") } }
    assert_equal "source_added: tipo de fonte 'balcao' não existe, e nenhuma extensão que lê fontes está ligada; ligue uma em Extensões antes", error.message
  end

  test "keeps a source whose kind no extension here reads: never read, still switched, taken off and brought back as it was" do
    source = Source.new(kind: "balcao", key: "Caderno da loja", window: "3w").tap { it.save!(validate: false) }

    assert_equal [ nil, nil, false, false ], [ source.registered_kind, source.extension, source.extension_on?, source.read_on_change? ]
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { source.report(outcome: "novidades", prov: "observado") } }
    assert_match "nenhuma extensão deste Brain lê fontes do tipo 'balcao'", error.message

    acting_as(:owner) { source.revise(enabled: false) }
    acting_as(:owner) { source.remove }
    acting_as(:owner) { Event.where(action: "source_removed").sole.undo }
    assert_equal [ source.id, "balcao", "Caderno da loja", "3w", false ],
      Source.find_by!(kind: "balcao").then { [ it.id, it.kind, it.key, it.window, it.enabled ] }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Source.find(source.id).revise(window: "4w") } }

    on_change = Source.new(kind: "balcao", key: "avisos-da-loja").tap { it.save!(validate: false) }
    acting_as(:owner) { on_change.remove }
    acting_as(:owner) { Event.where(action: "source_removed").order(:id).last.undo }
    assert_nil Source.find(on_change.id).window, "no window is made up for a source that had none"
  end
end
