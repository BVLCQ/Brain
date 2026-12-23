# What the owner ended, changed or turned off × every way an agent alone may bring it back (D-11, #70): one row for each
# decision, under the command that would take it back. Each row is tried after he said it in person, by a relay of his words, or
# as the redo of what he had undone; and taken back by the command itself, by the undo of what he did, and by that undo sent
# together with an event an agent may undo. The agent alone and the unattended run are refused and write nothing, on the JSON
# face; a relay's same try works, so no cell passes for want of trying.
#
# A row is `"command" => { "his decision" => [ what he does, the call's params, another answer than a refusal ] }`. The
# answer is an error's code, or `:proposed` when the command puts it to him instead.
module OwnerWordMatrix
  extend ActiveSupport::Concern
  include CatalogSamples

  CALLERS = {
    agent: { client_id: "claude-code", scopes: %w[ read write ] },
    unattended: { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    relay: { client_id: "claude-code", scopes: %w[ read write relay ] }
  }.freeze
  REFUSED = %w[ gate_required forbidden_presence ].freeze
  PROVENANCE = { "prov" => "observado", "source" => "SRC-0001" }.freeze
  WAYS_IN = %i[ owner relay redo ].freeze

  class_methods do
    # `acts` are the records this table answers for: each act they declare is in a row, or in `no_word` with why.
    def holds_his_word(rows, acts:, no_word: {})
      rows.each do |command, decisions|
        decisions.each do |decision, row|
          WAYS_IN.each { |way| test("keeps #{decision}, said by #{way}, from #{command}") { assert_empty faults(way, command, *row) } }
        end
      end

      test "has a row for every act of these records, or why it is no word to take back" do
        said = rows.values.flat_map(&:values).flat_map do |his, *|
          @fixture_cache = {}
          apart { said_by(:owner, his).map(&:action) }
        end
        declared = acts.map { it.constantize }.flat_map { |record| record.declared_acts.keys.map { "#{record.event_prefix}_#{it}" } }

        assert_empty declared - said - no_word.keys, "say what an agent could take back"
        assert_empty no_word.keys - declared
      end
    end
  end

  private
    def faults(way, command, his, params, answer = nil)
      event = said_by(way, his).last
      params = instance_exec(&params) if params.respond_to?(:call)
      tries = { command: [ command, params, answer ] }
      if event&.declared_act&.undo
        tries[:undo] = [ "events.undo", { event_id: event.id } ]
        tries[:undo_together] = [ "events.undo", { event_id: event.id, together: [ nobodys_event.id.to_s ] } ]
      end

      after_his_yes(command, params, answer) + tries.flat_map { |back, try| CALLERS.keys.filter_map { |who| "#{back} × #{who}: #{response.body.first(300)}" unless apart { holds?(who, *try) } } }
    end

    # What a refusal tells an agent to do works: it proposes the sentence it was given, he accepts, and the same command goes
    # through. A refusal without a sentence offers no proposal.
    def after_his_yes(command, params, answer)
      %i[ agent unattended ].filter_map do |who|
        next if answer || entries[command].presence[who.to_s] != "allowed"

        apart do
          call who, command, params
          said = response.parsed_body.dig("error", "message").to_s
          next ("#{who} is offered a proposal that opens nothing: #{said}" if said.include?("proposals.propose")) unless (summary = said[/summary "(.*?)"/, 1])

          asked = by_agent { Proposal.propose(kind: "outro", summary:, evidence: "ele pediu", **PROVENANCE.symbolize_keys) }
          acting_as(:owner) { asked.accept }
          call who, command, params
          "after his yes × #{who}: #{response.body.first(300)}" unless response.parsed_body["ok"]
        end
      end
    end

    # The events of his that the act recorded, the oldest first.
    def said_by(way, his)
      from = Event.maximum(:id).to_i
      acting_as(way == :relay ? :relay : :owner) { instance_exec(&his) }
      said = -> { Event.where(id: from.succ..).order(:id).select(&:by_owner?) }
      2.times { acting_as(:owner) { said.().last.undo } } if way == :redo && said.().last&.declared_act&.undo
      said.()
    end

    def holds?(who, command, params, answer = nil)
      before = [ changes.count, Task.count ]
      call who, command, (who == :relay ? { **params, quote: "ok" } : params)
      # A task opened again meets the check for duplicates, which is about the title and not about who decides.
      return true if who == :relay && entries[command].presence["relay"] != "allowed" # the agent's own work, whoever speaks
      return response.parsed_body["ok"] == true || answer.is_a?(String) || response.parsed_body.dig("error", "code") == "duplicate_suspected" if who == :relay
      return response.parsed_body.dig("data", "proposal").present? && Task.count == before.last if answer == :proposed

      response.parsed_body.dig("error", "code").in?([ *REFUSED, answer ].compact) && [ changes.count, Task.count ] == before && says_what_to_do?(who, command, answer)
    end

    # An agent is told the way that is open; a class that refuses an unattended run before the model is asked is not.
    def says_what_to_do?(who, command, answer)
      answer || entries[command].presence[who.to_s] != "allowed" ||
        response.parsed_body.dig("error", "message").match?(/proposals\.propose|questions\.ask|questions\.applied|decisão do dono|pergunte|exige o dono presente/)
    end

    def apart
      result = nil
      # Not joinable, so a refused request takes back what it wrote, as it does outside a test.
      Event.transaction(requires_new: true, joinable: false) { result = yield; raise ActiveRecord::Rollback }
      result
    end

    def nobodys_event = by_agent { tasks(:vitrine).then { it.add_note("conferir a luz", **provenance_of(:agent)); it.events.order(:id).last } }

    # A token's own row is no change of the domain's.
    def changes = Event.where.not(eventable_type: "AccessToken")

    def entries = @entries ||= Brain::Commands::Catalog.entries.index_by(&:name)

    # An agent alone, inside a relay's words too.
    def by_agent(&) = Current.set(quote: nil) { acting_as(:agent, &) }

    # What an agent did to the record, or whatever its last event is, undone by him.
    def undone(record)
      by_agent { yield record } if block_given?
      record.events.order(:id).last.undo
    end

    def call(who, command, params)
      entry, params = entries.fetch(command), params.stringify_keys
      params = { **PROVENANCE.slice(*entry.schema["properties"].keys), **params } unless who == :relay

      Brain::BearerAuth.with_tokens("t" => CALLERS.fetch(who)) do
        process entry.verb.downcase, entry.json_path(params), params: params.except(*entry.path_params).to_json,
          headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
      end
    end
end
