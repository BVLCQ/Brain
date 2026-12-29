module Opportunities
  # What Brain 2 recorded of an opportunity (`v2_opportunity_*`, Brain2::History), told in the names and the shape of Brain's own events, so that one
  # reading serves both: the opportunity's page, and whoever reads its history through the public API (Brain::Extensions.histories).
  module Opportunity::Retold
    V2 = "v2_opportunity_"
    # Brain 2's event types (docs/reference/v2/A-event-types.md, 56–61) as the verbs of Brain's own events; any other reads as "other".
    VERBS = { "added" => "added", "updated" => "revised", "status" => "status_changed", "scored" => "scored", "evidence" => "evidenced", "promoted" => "promoted" }.freeze
    # Brain 2's names for the fields Brain names otherwise (Opportunities::Importer).
    FIELDS = { "people_add" => "people" }.freeze

    extend self

    def brain2?(event) = event.action.start_with?(V2)
    def verb(event) = VERBS.fetch(event.action.delete_prefix(V2), "other")
    def data(event) = event.particulars.dig("v2", "data").to_h

    # A Brain 2 event's data in the shape of Brain's own particulars.
    def particulars(event)
      data = data(event)

      case verb(event)
      when "added" then { "after" => data.slice("title", "status") }
      when "revised" then { "after" => data.transform_keys { FIELDS.fetch(it, it) } }
      when "status_changed" then { "after" => data["status"], "reason" => data["reason"] }.compact
      when "scored" then { "after" => data.slice("impact", "confidence", "ease") }
      when "evidenced" then { "evidence" => data["source"] }
      when "promoted" then { "node" => data.values_at("deliverable", "project", "goal").compact_blank.first, **data.slice("project", "goal") }
      else {}
      end
    end

    # The same, as the events Brain would have recorded, each `[action, particulars]`: a revision that gave another title is a rename too, and the note the
    # owner left with it, which Brain 2 alone has, goes with the revision.
    def events(event)
      return [] unless brain2?(event) && VERBS.value?(verb(event))
      return [ [ "opportunity_#{verb(event)}", particulars(event) ] ] unless verb(event) == "revised"

      title, note = data(event).values_at("title", "note")
      revised = { "after" => particulars(event)["after"].except("title", "note"), "note" => (note.presence if event.particulars.dig("v2", "by") == "owner") }.compact
      [ ([ "opportunity_renamed", { "after" => title } ] if title.present?), [ "opportunity_revised", revised ] ].compact
    end
  end
end
