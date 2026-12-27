# Brain 2's fold of the ledger (state.apply, the oracle), ported once for the importer (ADR-0001, spec/09 §2) and run
# only by it: the Core's records, from people to doc links, as they stand after the last event. It reads the frozen
# ImportRecords the importer hands over and writes nothing; Brain2::Writer turns its result into rows. Legacy codes in
# the envelope and in the fields that name records are read as the current ones (schema.normalize_event, C-04). An
# event whose id Brain 2 would not fold (state._event_id_ok) is skipped here too, kept as history, and named (`passed_over`).
class Brain2::Fold
  REF_FIELDS = %w[ project deliverable goal ref link target blocked_by unblocks supersedes by process projects context not_dup not_dup_add
    duplicate_of ].freeze
  ID_ENTITIES = %w[ action decision delivery proposal message share focus process opportunity question progress deliverable doc feedback ].freeze
  LONG_PREFIXES = %w[ TASK DEC WIN PROP MSG PUB FOCUS PROC OPP ASK FB ].freeze

  attr_reader :people, :merged, :actions, :decisions, :deliveries, :artifacts, :proposals, :progress, :plan_changes, :questions, :areas,
    :doc_links, :passed_over, :due_unread, :notes

  def initialize(records)
    @people, @merged, @actions, @decisions, @deliveries, @artifacts = {}, {}, {}, {}, {}, {}
    @proposals, @progress, @plan_changes, @questions, @areas, @doc_links = {}, [], [], {}, {}, {}
    @due_unread, @notes = Set.new, []

    folded, passed = records.partition { foldable?(it) }
    folded.each { fold(it) }
    @passed_over = passed.map { it.id.to_s }.uniq
  end

  # The current form of a code, or the value as it came (ids.normalize).
  def self.code(value)
    value.is_a?(String) ? (Codes.parse(value) || value) : value
  end

  # One action's state before any of its events and after each of them, from the envelopes its history keeps
  # (Brain2::History): what an edit changed, the defaults of its opening included. Whoever reads it changes nothing.
  def self.action_states(envelopes)
    fold = new([])
    [ {}, *envelopes.map { fold.action_after(it) } ]
  end

  def action_after(envelope)
    event = normalized(envelope)
    return {} unless event["type"] == "action.opened" || @actions.key?(event["id"])

    apply(event)
    @actions.fetch(event["id"]).deep_dup
  end

  # The day an event happened: its `date`, or the day it was recorded.
  def self.day_of(record)
    Brain2::Value.date(record["date"]) || Brain2::Value.date(record["ts"])
  end

  private
    # state.build: an event that names a record the ledger never created stops the fold, as it stops Brain 2's.
    def fold(record)
      apply(normalized(record.to_h.transform_keys(&:to_s)))
    rescue KeyError, TypeError, NoMethodError
      Brain::Extensions::CoreImport.refuse_broken(record)
    end

    def foldable?(record)
      id = record.id
      return true if id.nil?
      return false unless id.is_a?(String) && !id.match?(/[<>'`"]/)

      head = id.split("-", 2).first
      LONG_PREFIXES.include?(head) || head.in?(%w[ GOAL PROJ ]) ? Codes.parse(id).present? : true
    end

    def normalized(envelope)
      data = envelope["data"].to_h { |key, value| [ key, REF_FIELDS.include?(key) ? normalize(value) : value ] }
      id = ID_ENTITIES.include?(envelope["type"].to_s.split(".").first) ? self.class.code(envelope["id"]) : envelope["id"]

      envelope.merge("id" => id, "data" => data, "when" => self.class.day_of(envelope))
    end

    def normalize(value)
      value.is_a?(Array) ? value.map { self.class.code(it) } : self.class.code(value)
    end

    def apply(event)
      type, id, data, on = event.values_at("type", "id", "data", "when")

      case type.split(".").first
      when "person" then apply_person(type, id, data, event)
      when "action" then apply_action(type, id, data, on, event)
      when "decision" then apply_decision(type, id, data, on, event)
      when "delivery"
        @deliveries[id] = { "id" => id, "title" => data["title"], "date" => on, "ref" => data["ref"], "result" => data["result"].to_s,
          "evidence" => data["evidence"].to_s, "impact" => data["impact"].to_s, "source" => event["source"].to_s, "prov" => event["prov"].to_s }
      when "artifact" then apply_artifact(id, data, on, event)
      when "proposal" then apply_proposal(type, id, data, on, event)
      when "progress" then @progress << { "node" => id, "pct" => data["pct"], "note" => data["note"].to_s, "date" => on }
      when "plan" then @plan_changes << data.merge("date" => on, "seq" => event["seq"], "by" => event["by"])
      when "question" then apply_question(type, id, data, on, event)
      when "area" then apply_area(type, id, data, event)
      when "doc" then apply_doc(type, data, on)
      end
    end

    def apply_person(type, id, data, event)
      case type
      when "person.added"
        @people[id] = { "id" => id, "name" => data["name"], "aliases" => Array(data["aliases"]).dup, "role" => data["role"].to_s,
          "relation" => data["relation"].to_s, "email" => data["email"].to_s, "added" => event["date"].to_s, "demo" => data["demo"].present? }
      when "person.updated"
        person = @people.fetch(id)
        Array(data["aliases_add"]).each { person["aliases"] << it unless person["aliases"].include?(it) }
        %w[ name role relation email ].each { person[it] = data[it] if data[it].present? }
        person["demo"] = data["demo"].present? if data.key?("demo")
      when "person.merged"
        merge_person(id, data["into"], reason: data["reason"])
      end
    end

    # state._merge_person: the old record's names become the survivor's aliases, its empty fields fill the survivor's,
    # and every reference moves to the survivor.
    def merge_person(old_id, into, reason:)
      old, survivor = @people.delete(old_id), @people.fetch(into)
      [ old["id"], old["name"], old["email"], *old["aliases"] ].each do |name|
        survivor["aliases"] << name if name.present? && names_of(survivor).exclude?(name)
      end
      %w[ role relation email ].each { survivor[it] = old[it] if survivor[it].blank? && old[it].present? }
      @merged[old_id] = old.merge("into" => into, "said" => reason.present? || %w[ role relation ].any? { old[it].present? && old[it] != survivor[it] })

      @actions.each_value do |action|
        action["owner"] = into if action["owner"] == old_id
        swap(action["people"], old_id, into)
      end
      @decisions.each_value { swap(it["decided_by"], old_id, into) }
      @artifacts.each_value { swap(it["people"], old_id, into) }
    end

    def names_of(person)
      [ person["name"], person["id"], *person["aliases"], person["email"].presence ].compact
    end

    def swap(list, old_id, into)
      list.map! { it == old_id ? into : it }.uniq!
    end

    def apply_action(type, id, data, on, event)
      if type == "action.opened"
        suggested = on?(data["due_suggested"]) && data["due"].present?
        @actions[id] = { "id" => id, "title" => data["title"], "owner" => data["owner"], "list" => data["list"] || "mine", "status" => "aberta",
          "due" => due(id, data["due"]), "due_suggested" => suggested, "due_reason" => (on?(data["due_suggested"]) ? data["due_reason"].to_s : ""),
          "effort_min" => data["effort_min"], "project" => data["project"], "deliverable" => data["deliverable"],
          "blocked_by" => Array(data["blocked_by"]).dup, "unblocks" => Array(data["unblocks"]).dup, "people" => Array(data["people"]).dup,
          "priority" => data["priority"] || "normal", "parked" => false, "link" => data["link"].to_s, "origin" => data["origin"].to_s,
          "source" => event["source"].to_s, "prov" => event["prov"].to_s, "not_dup" => Array(data["not_dup"]).dup, "opened" => on,
          "closed" => nil, "how" => "", "outcome" => "", "duplicate_of" => "" }
      end

      action = @actions.fetch(id)
      note(id, data["note"], on, event) if data["note"].present?
      case type
      when "action.updated" then update_action(action, data)
      when "action.closed" then action.merge!("status" => "fechada", "closed" => on, "how" => data["how"], "outcome" => data["outcome"].to_s)
      when "action.dropped"
        action.merge!("status" => "descartada", "closed" => on, "how" => data["reason"], "duplicate_of" => data["duplicate_of"].to_s)
      when "action.reopened" then action.merge!("status" => "aberta", "closed" => nil, "how" => "", "outcome" => "", "duplicate_of" => "")
      end
    end

    # A task's notes are its history in Brain 2, each signed by who recorded it; here they are records of their own.
    def note(id, body, on, event)
      @notes << { "task" => id, "body" => body.to_s, "author" => event["by"].presence_in(%w[ owner agent system ]) || "import", "date" => on, "ts" => event["ts"] }
    end

    def update_action(action, data)
      %w[ title owner list status priority link project deliverable ].each { action[it] = data[it] if data[it].present? }
      if data.key?("due")
        action["due"] = due(action["id"], data["due"])
        action["due_suggested"] = on?(data["due_suggested"]) && action["due"].present?
        action["due_reason"] = action["due_suggested"] ? data["due_reason"].to_s : ""
      end
      action.merge!("due_suggested" => false, "due_reason" => "") if on?(data["due_confirmed"])
      action["parked"] = on?(data["parked"]) if data.key?("parked")
      Array(data["clear"]).each do |field|
        action[field == "due" ? "due" : field] = nil if field.in?(%w[ due effort_min project deliverable ])
        next unless field == "due"

        action.merge!("due_suggested" => false, "due_reason" => "")
        @due_unread.delete(action["id"])
      end
      action["effort_min"] = data["effort_min"] if data["effort_min"].present?
      action["blocked_by"] = Array(data["blocked_by"]).dup if data.key?("blocked_by")
      action["unblocks"] = Array(data["unblocks"]).dup if data.key?("unblocks")
      Array(data["people_add"]).each { action["people"] << it unless action["people"].include?(it) }
      Array(data["not_dup_add"]).each { action["not_dup"] << it unless action["not_dup"].include?(it) }
    end

    def apply_decision(type, id, data, on, event)
      if type == "decision.made"
        @decisions[id] = { "id" => id, "title" => data["title"], "decided_by" => Array(data["decided_by"]).dup, "date" => on,
          "project" => data["project"], "context" => data["context"].to_s, "rationale" => data["rationale"].to_s,
          "supersedes" => data["supersedes"], "superseded" => false, "superseded_by" => nil, "superseded_on" => nil, "supersede_reason" => nil,
          "source" => event["source"].to_s, "prov" => event["prov"].to_s }
        if (old = @decisions[data["supersedes"]])
          old.merge!("superseded" => true, "superseded_by" => id, "superseded_on" => on)
        end
      else
        decision = @decisions.fetch(id)
        decision.merge!("superseded" => true, "superseded_by" => data["by"] || decision["superseded_by"], "superseded_on" => on, "supersede_reason" => data["reason"])
      end
    end

    def apply_artifact(id, data, on, event)
      @artifacts[id] = { "id" => id, "kind" => data["kind"], "title" => data["title"], "date" => on, "raw" => data["raw"].to_s,
        "people" => Array(data["people"]).dup, "projects" => Array(data["projects"]).dup, "summary" => data["summary"].to_s,
        "prov" => event["prov"].to_s, "link" => data["link"].to_s, "deliverable" => self.class.code(data["deliverable"].to_s) }
    end

    def apply_proposal(type, id, data, on, event)
      case type
      when "proposal.opened"
        @proposals[id] = { "id" => id, "kind" => data["kind"], "summary" => data["summary"], "target" => data["target"].to_s,
          "evidence" => data["evidence"].to_s, "status" => "aberta", "date" => on, "closed" => nil, "quote" => "", "seq" => event["seq"].to_i,
          "into" => data["into"].to_s, "issue_title" => data["issue_title"].to_s, "issue_body" => data["issue_body"].to_s,
          "source" => event["source"].to_s, "prov" => event["prov"].to_s }
      when "proposal.accepted", "proposal.rejected"
        @proposals.fetch(id).merge!("status" => type.end_with?("accepted") ? "aceita" : "rejeitada", "quote" => data["quote"], "closed" => on)
      when "proposal.superseded"
        @proposals.fetch(id).merge!("status" => data["outcome"].presence || "obsoleta", "quote" => data["reason"], "closed" => on)
      end
    end

    def apply_question(type, id, data, on, event)
      if type == "question.asked"
        @questions[id] = { "id" => id, "text" => data["text"], "options" => Array(data["options"]).dup, "context" => Array(data["context"]).dup,
          "run" => data["run"].to_s, "kind" => data["kind"] || "outro", "status" => "aberta", "answer" => "", "free" => false, "how" => "",
          "reason" => "", "source" => event["source"].to_s, "prov" => event["prov"].to_s, "asked" => on, "answered" => nil }
      end

      question = @questions.fetch(id)
      case type
      when "question.answered"
        question.merge!("status" => "respondida", "answer" => data["answer"], "free" => on?(data["free"]) || question["options"].empty?,
          "answered" => on)
      when "question.applied" then question.merge!("status" => "aplicada", "how" => data["how"])
      when "question.dropped" then question.merge!("status" => "descartada", "reason" => data["reason"])
      end
    end

    def apply_area(type, id, data, event)
      if type == "area.added"
        @areas[id] = { "id" => id, "name" => data["name"], "aliases" => Array(data["aliases"]).dup, "note" => data["note"].to_s,
          "added" => event["date"].to_s }
      else
        area = @areas.fetch(id)
        Array(data["aliases_add"]).each { area["aliases"] << it unless area["aliases"].include?(it) }
        %w[ name note ].each { area[it] = data[it] if data[it].present? }
      end
    end

    # The doc links of processes and opportunities, by target and ref, in the order they were linked.
    def apply_doc(type, data, on)
      key = [ data["target"], data["ref"] ]
      link = @doc_links[key]

      case type
      when "doc.linked"
        renamed = link && data.key?("renamed_from")
        @doc_links.delete(key)
        @doc_links[key] = { "target" => data["target"], "ref" => data["ref"], "kind" => data["kind"], "title" => data["title"].to_s,
          "date" => renamed ? link["date"] : on, "watch" => on?(data["watch"]), "closed" => link&.dig("closed").to_s }
      when "doc.unlinked" then @doc_links.delete(key)
      when "doc.closed" then link&.merge!("closed" => data["action"], "title" => data["name"].presence || link["title"])
      end
    end

    # The last due date said that does not read is blank, and named (`due_unread`).
    def due(id, value)
      day = Brain2::Value.date(value)
      day.nil? && value.present? ? @due_unread << id : @due_unread.delete(id)
      day
    end

    def on?(value) = Brain2::Value.on?(value)
end
