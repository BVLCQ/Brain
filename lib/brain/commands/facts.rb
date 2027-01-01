module Brain
  module Commands
    # The facts an agent extracted from an original, written in the same call as its artifact (spec/07 §1 and §2 step 5,
    # `brain_inbox.artifact_write`; Brain 2's `add` batch, ADR-0018 item 7). Each fact is one command of the catalog with
    # its params, and runs as that command: its own controller action, judged by its own schema, with the caller's voice
    # and the model's refusals, as a call of its own would be. The caller runs them inside the artifact's transaction, so
    # the first refusal leaves nothing written: no artifact, no fact, no event, no text.
    #
    # Only the records an original yields: tasks, decisions, wins and a person's aliases. A command with a gate asks the
    # owner's yes, which no fact can carry; an owner act, an undo or another of the inbox's never rides in one.
    class Facts
      COMMANDS = %w[ actions.open actions.update decisions.add deliveries.record deliveries.revise people.alias ].freeze
      # Brain 2's dump wrote a few dozen events per original; past this, the agent writes in more than one call.
      MAX = 50

      # The param that carries them, in the type map of the command that takes them.
      PARAM = { type: :objects, max_items: MAX,
        fields: { command: { type: :string, required: true, enum: COMMANDS, max: 100 }, params: { type: :object } } }.freeze

      Result = Data.define(:command, :data, :summary, :warnings)

      # `source` is what each fact is sourced to when it says nothing (the original's code), and `prov` the provenance the
      # call gave, for a fact that gives none. `on` is the day the artifact is of, for a fact that says none of its own: a
      # decision was made in the meeting, not on the day it was read (P4-18). An artifact may be of a day to come, and no fact is.
      def initialize(facts, source:, prov: nil, on: Current.today)
        @facts, @source, @prov, @on = Array(facts), source, prov, [ on, Current.today ].min
      end

      # Runs each fact in order and answers what each one said; the first refusal raises, worded with where it is.
      def record
        @facts.each_with_index.map { |fact, index| run(fact, index) }
      end

      private
        def run(fact, index)
          entry = entries[fact["command"]] or raise Brain::Error::NotFound.new(field: "facts/#{index}/command")
          params = fact["params"].to_h
          # The owner's words come once, for the whole call (D-06), and no fact takes a gate's answer. Each fact's own switch says whether
          # they are heard (D-14), be the call's on or off.
          body = with_provenance(entry, params.except(*entry.path_params, *Commandable::RESERVED))
          body = body.merge("quote" => his_words) if his_words

          answer = BrainMcp::InternalDispatch.nested(method: entry.verb, path: entry.json_path(params), params: body)[:body]
          if answer["ok"] == true
            Result.new(command: entry.name, data: answer["data"], summary: answer["summary"], warnings: answer["warnings"])
          else
            keep_refused_yes(entry, answer["error"].to_h)
            raise refusal(answer["error"].to_h, entry, index)
          end
        rescue Brain::Error => error
          raise error if error.details[:field].to_s.start_with?("facts/")

          raise refusal(error.to_h.stringify_keys, entry, index)
        end

        def his_words = Current.unheard || Current.quote

        # A fact's own refusal by a switch of his (D-14) goes back with all the call wrote, so the call keeps it (Commandable).
        def keep_refused_yes(entry, error)
          Current.refused_yeses << { limit: Autonomy::Limits.find(error["limit"]), command: entry.name, words: his_words } if error.key?("limit")
        end

        # The catalog, read once for the call's facts.
        def entries
          @entries ||= Catalog.entries.select { COMMANDS.include?(it.name) }.index_by(&:name)
        end

        # A fact the agent sourced says so; one that says nothing came from the original, which is where the reader looks
        # for what came out of it (Original::Reading#facts).
        def with_provenance(entry, body)
          declared = entry.schema["properties"]
          body = body.reverse_merge("source" => @source) if declared.key?("source")
          body = body.reverse_merge("prov" => @prov) if @prov && declared.key?("prov")
          body = body.merge("on" => @on.iso8601) if declared.key?("on") && body["on"].blank?
          body
        end

        # A refusal is written with a full stop or without one, and another sentence follows it here.
        def sentence(message)
          message.to_s.match?(/[.!?…]["”»)]*\s*\z/) ? message.to_s.strip : "#{message.to_s.strip}."
        end

        # The fact's refusal, in its own code, with the fact it was and the field inside it.
        def refusal(error, entry, index)
          field = [ "facts/#{index}", error["field"].presence ].compact.join("/")
          message = I18n.t("brain.errors.fact_refused", position: index + 1, command: entry&.name || "?", message: sentence(error["message"]))
          details = error.except("code", "message", "field").symbolize_keys

          Brain::Error::CODES.fetch(error["code"].to_s, Brain::Error::Validation).new(message, **details, field:)
        end
    end
  end
end
