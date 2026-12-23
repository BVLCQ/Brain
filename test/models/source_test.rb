require "test_helper"

# A source's reads (G-03, spec/07 §7, ADR-0019; Brain 2's `watch since` and the pull record `snapshot` kept, the cases of
# test_watch.py and test_watch_sources.py): where each read starts, worked out by Brain, and how the agent's report of a
# read moves the source's history. What is read, and how, stays the present owner's (test/models/settings_writes_b_test.rb).
class SourceTest < ActiveSupport::TestCase
  setup do
    travel_to Time.utc(2026, 12, 18, 10)
    Extension.create!(name: "slack", version: "1.0.0", enabled: true)
    @slack = acting_as(:owner) { Source.add(kind: "slack", key: "slack-padaria", window: "2d") }
  end

  # -- where a read starts ----------------------------------------------------------------------------------------------

  test "starts the first read the window back, a week when the source names none" do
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

    jira = acting_as(:owner) { Source.add(kind: "jira", key: "jira-reforma") }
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
    acting_as(:owner) { DoorSetting.of([ "opportunity_drive" ]).sole.turn_on }

    folder = acting_as(:unattended) { Source.list_for_door("opportunity_drive", kind: "drive", key: "pasta-oportunidades", extension: "opportunity_drive") }
    doc = acting_as(:agent) { Source.list_for_door("opportunity_drive", kind: "drive-doc", key: "opp-0001-forno", extension: "opportunity_drive") }

    assert_equal [ [ "drive", "7d", true ], [ "drive-doc", nil, true ] ], [ folder, doc ].map { [ it.kind, it.window, it.enabled ] }
    event = Event.where(action: "source_listed").order(:id).first
    assert_equal [ "unattended", "sistema", "opportunity_drive", "opportunity_drive" ], [ event.presence, event.prov, event.source, event.particulars["door"] ]

    acting_as(:owner) { event.undo }
    assert_not Source.exists?(folder.id)
  end

  test "lets the door only list, never re-point or turn back on a source, and only its own kinds while it is open" do
    off = acting_as(:owner) { Source.add(kind: "drive-doc", key: "opp-0002-vitrine").tap { it.revise(enabled: false) } }
    attempt = ->(kind: "drive-doc", key: "opp-0002-vitrine", extension: "opportunity_drive") do
      acting_as(:unattended) { Source.list_for_door("opportunity_drive", kind:, key:, extension:) }
    end

    error = assert_raises(Brain::Error::Validation) { attempt.call }
    assert_match "só a porta opportunity_drive, ligada", error.message

    acting_as(:owner) { DoorSetting.of([ "opportunity_drive" ]).sole.turn_on }
    assert_no_difference -> { Event.count } do
      assert_equal [ off.id, false ], attempt.call.then { [ it.id, it.enabled ] }
    end
    [ { kind: "gmail", key: "caixa" }, { extension: "opportunities" }, { extension: nil } ].each do |other|
      assert_raises(Brain::Error::Validation, other.inspect) { attempt.call(**other) }
    end
    assert_equal 1, Source.where(kind: "drive-doc").count
  end

  test "takes for the door the source only a link had put there, so an unlink leaves it" do
    acting_as(:owner) { DoorSetting.of([ "opportunity_drive" ]).sole.turn_on; extensions(:processes).turn_on }
    document = "receita-do-levain"
    link = acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "playbook", ref: document, watch: true) }

    2.times { acting_as(:unattended) { Source.list_for_door("opportunity_drive", kind: "drive-doc", key: document, extension: "opportunity_drive") } }
    assert_equal %w[ source_added source_listed ], link.watched_source.events.order(:id).pluck(:action), "claimed once"

    acting_as(:owner) { link.unlink }
    assert_equal document, Source.find_by!(kind: "drive-doc").key
  end

  test "lists a door's source through the public extension API only as the door's extension, inside a command of its own" do
    acting_as(:owner) { DoorSetting.of([ "opportunity_drive" ]).sole.turn_on }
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

    jira = acting_as(:owner) { Source.add(kind: "jira", key: "slack-padaria") }
    error = assert_raises(Brain::Error::Validation) { Source.for_key("slack-padaria") }
    assert_equal [ "kind", true ], [ error.details[:field], error.message.include?("jira, slack") ]
    assert_equal jira, Source.for_key("slack-padaria", kind: "jira")
  end

  # -- the kinds an extension registers (P4-12, N-02) -------------------------------------------------------------------

  test "takes a source of a kind a loaded extension registered, starting with the kind's read tools" do
    registry = Brain::Extensions.registry
    registry.register(:source_kind, extension: "caderno", key: "caderno_loja", read_tools: %w[ caderno_read ].freeze,
      signal: "owner_said", on_change: false)
    Extension.create!(name: "caderno", version: "1.0.0", enabled: true)

    source = acting_as(:owner) { Source.add(kind: "caderno_loja", key: "caderno-da-loja") }

    assert_includes Source.kinds, "caderno_loja"
    assert_equal [ "caderno", %w[ caderno_read ] ], [ source.extension, source.read_tools ]
    assert source.extension_on?, "the kind's extension is on, so the source is read"
    assert_equal "7d", source.window, "a kind of its own is windowed like the Core's"

    clean = acting_as(:owner) { Source.add(kind: "caderno_loja", key: "caderno-outro", read_tools: %w[ own_tool ]) }
    assert_equal %w[ own_tool ], clean.read_tools, "what the listing gives wins over the kind's default"
  ensure
    Brain::Extensions.registry.forget("caderno")
  end

  test "keeps a source of a registered kind valid while its extension is off, and leaves it out of the read" do
    registry = Brain::Extensions.registry
    registry.register(:source_kind, extension: "caderno", key: "caderno_loja", read_tools: [].freeze, signal: nil, on_change: false)
    Extension.create!(name: "caderno", version: "1.0.0")
    source = acting_as(:owner) { Source.add(kind: "caderno_loja", key: "caderno-da-loja") }

    error = assert_raises(Brain::Error::Validation) do
      source.report(outcome: "novidades")
    end
    assert error.message.include?("caderno"), "an off extension's source is not read"

    acting_as(:owner) { Extension.find_by!(name: "caderno").update!(enabled: true) }
    acting_as(:owner) { source.report(outcome: "novidades") }
    assert source.reload.last_pulled_at
  ensure
    Brain::Extensions.registry.forget("caderno")
  end

  test "offers only the kinds of the extensions that are on, and keeps an off one's kind known" do
    registry = Brain::Extensions.registry
    registry.register(:source_kind, extension: "caderno", key: "caderno_loja", read_tools: [].freeze, signal: nil, on_change: false)
    Extension.create!(name: "caderno", version: "1.0.0", enabled: true)

    assert_includes Source.offered_kinds, "caderno_loja"

    acting_as(:owner) { Extension.find_by!(name: "caderno").turn_off }

    assert_includes Source.kinds, "caderno_loja", "the kind stays known for the rows it has (R14)"
    assert_not_includes Source.offered_kinds, "caderno_loja", "an off extension's kind leaves the form's list (O-05)"
  ensure
    Brain::Extensions.registry.forget("caderno")
  end

  test "refuses a kind no loaded extension reads, whatever its window" do
    error = assert_raises(Brain::Error::Validation) do
      acting_as(:owner) { Source.add(kind: "balcao", key: "balcao-padaria") }
    end

    assert_equal "kind", error.details[:field]
    assert error.message.include?("gmail"), "the words name the kinds there are"
  end

  test "names a registered kind where a read is reported, and reads it on change when the kind says so" do
    registry = Brain::Extensions.registry
    registry.register(:source_kind, extension: "caderno", key: "caderno_vivo", read_tools: [].freeze, signal: "meeting_happened", on_change: true)

    source = acting_as(:owner) { Source.add(kind: "caderno_vivo", key: "caderno-vivo") }
    assert source.read_on_change?
    assert_nil source.since
    assert_equal "meeting_happened", Brain::Extensions.registry.entries(:source_kind).sole.attributes[:signal]
  ensure
    Brain::Extensions.registry.forget("caderno")
  end
end
