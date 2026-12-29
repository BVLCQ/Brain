require "application_system_test_case"

# The activity drawer's line for every command family (E-10, P3-15's Done-when), in a real browser. The families are the
# areas of the command catalog's writes, read from the catalog as served, so a new command that writes takes this test
# with no edit here: its example runs through the JSON face, and every event it records must show in the drawer in its
# own words, never in the generic verb an undeclared action falls back to. An undo reads as what it took back.
class ActivityLinesSystemTest < ApplicationSystemTestCase
  include CatalogSamples

  # The writes that record no event, each with its reason. The list only shrinks: a command on it that records one fails.
  NO_EVENT = {
    "probes.create" => "the command layer's probe keeps its items in memory, outside the domain, and records no event",
    "settings.update_check" => "a look for a newer version changes nothing of his: what it found is kept in a file, and Atualização shows it",
    "health.recheck" => "the checks only look, and Saúde shows what they saw now"
  }.freeze

  setup do
    reduce_motion
    CommandProbeStore.reset!
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "gives each command family a line in the drawer, in its own words" do
    families = writes.group_by { it.name.split(".").first }
    assert_operator families.size, :>=, 5

    lines = families.to_h do |family, entries|
      [ family, entries.flat_map { |entry| run_command(entry).map { [ entry.name, it ] } } ]
    end

    visit root_path
    open_activity
    within("#activity") do
      lines.each_value do |recorded|
        recorded.each do |name, event|
          assert worded?(event), "#{name}: #{event.action} has no line of its own in activities.actions"
          within("tbody tr#event_#{event.id}") do
            assert_selector "[data-activity-who]", text: helpers.activity_actor(event), exact_text: true
            assert_selector "[data-activity-what]", text: helpers.activity_summary(event), exact_text: true
          end
        end
      end
    end
  end

  private
    # Every write the catalog serves, whoever owns it. The official extensions are installed and off in the fixtures, so
    # the catalog serves none of theirs here; their events' lines are held by test/static/activity_lines_test.rb, which
    # reads each manifest's exported events. The test-only extension (`batches`) is the loader's fixture, never shipped.
    def writes
      Brain::Commands::Catalog.entries.reject { it.declaration.read? }
    end

    def helpers
      ApplicationController.helpers
    end

    include SweepMemoryRuns

    # Runs the command's own example as the presence it serves — the owner by his session for most; an agent-only
    # command (P4-10: questions.applied) with the agent's bearer, whose token the owner issues, the cookie giving way
    # to it — and answers the events it recorded. A Memória job the example starts is cancelled after, under the
    # sweep's four bounds (SweepMemoryRuns), so the next owner act is not refused busy.
    def run_command(entry)
      path = path_for(entry)
      before = Event.maximum(:id).to_i
      runs_before = Run.maximum(:id).to_i
      if entry.declaration.agent_only?
        token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write ]).token }
        session.process entry.verb.downcase.to_sym, "#{path}.json", params: example_for(entry).to_json,
          headers: { "Content-Type" => "application/json", "Authorization" => "Bearer #{token}" }
      else
        # The gate's two posts answer on the same payload: the ticket's digest is minted from the body the act will
        # carry, which for a command whose example names this machine's things is the test's own sample (P3-12c).
        body = entry.gate == "none" ? example_for(entry) : example_for(entry).merge(gate_answer(entry, path, example_for(entry)).deep_stringify_keys)
        session.process entry.verb.downcase.to_sym, "#{path}.json", params: body.to_json, headers: { "Content-Type" => "application/json" }
      end
      assert_includes 200..299, session.response.status, "#{entry.name}: #{session.response.body}"

      recorded = Event.where(id: (before + 1)..).order(:id).to_a
      drain_memory_runs(runs_before)
      if NO_EVENT.key?(entry.name)
        assert_empty recorded, "#{entry.name} records events now: take it off NO_EVENT"
        []
      else
        assert_not_empty recorded, "#{entry.name} wrote and recorded no event: none of its lines can reach the drawer"
        recorded
      end
    end

    # What the owner answers a gated command's gate with, as catalog_parity_test does: the ticket of the dialog his page
    # gets for the same call, the typed "ok" and a reason.
    def gate_answer(entry, path, mint_with)
      session.process entry.verb.downcase.to_sym, path, params: mint_with, headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
      ticket = session.response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
      # A batch's dialog carries one ticket per item (P3-08), each under its code.
      tickets = session.response.body.scan(/name="gate\[tickets\]\[([^\]]+)\]" value="([^"]+)"/).to_h
      assert ticket || tickets.any?, "#{entry.name}: the gate's dialog carries no ticket"

      { gate: { ticket:, tickets:, typed: Gate::TYPED_CONSENT }.compact_blank }.tap { it[:reason] = "conferido com o dono" if Gate::REASONED.include?(entry.gate) }
    end

    def worded?(event)
      I18n.exists?("activities.actions.#{(event.undoes_event || event).action}")
    end

    # The owner's session outside the browser, in the test's own process and database, signed in the way the browser is.
    def session
      @session ||= ActionDispatch::Integration::Session.new(Rails.application).tap do
        it.host! "127.0.0.1"
        it.get "/dev/session"
      end
    end

    def open_activity
      click_button "Atividade"
      assert_selector "#activity h2", text: "Atividade", visible: true
    end
end
