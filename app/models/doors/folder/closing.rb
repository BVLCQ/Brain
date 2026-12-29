# The closing of the folder of an opportunity that ended (J-08, spec/06 §7): what is handed over, and what a look says for it. The payload is what he approves:
#
#   { "kind" => Doors::Folder::KIND, "act" => LIST | CLOSE | DONE | REOPEN, "agent" => …, "root" => …, "code" => "OPP-0001", "folder" => its id, "moved" => the id of the
#     last event that moved its record's stage,
#     to CLOSE, "name" => the folder's, and "items" => all that is inside, at every level, as the last LIST found it (`{ "id", "name", "parent", "folder", "modified" }`), and "made" => the ids,
#     the folder's too, of what Brain recorded as it created it; to DONE and REOPEN, "things" => the ids of the folder and of its one-pager }
#
# To the trash goes the folder, once, with all that is in it: so he reads each thing before his yes, by its name, and a look right before the act stops it when
# anything came, left or changed since. A yes is to one ending: after the record moved, even back to the same stage, it no longer counts (`moved`). A name is changed only by what is put before it, whatever it is now.
module Doors::Folder::Closing
  ACTS = [ Doors::Folder::LIST, Doors::Folder::CLOSE, Doors::Folder::DONE, Doors::Folder::REOPEN ].freeze
  NAMES = [ Doors::Folder::DONE, Doors::Folder::REOPEN ].freeze
  MARK = "[Done] "
  PLACE = %w[ kind act agent root code folder moved ].freeze
  FIELDS = { Doors::Folder::LIST => PLACE, Doors::Folder::CLOSE => [ *PLACE, "name", "items", "made" ], Doors::Folder::DONE => [ *PLACE, "things" ], Doors::Folder::REOPEN => [ *PLACE, "things" ] }.freeze
  # What has to be the same still, when the agent is about to act. Fewer names to change than he approved are for the look to say.
  STANDS = FIELDS.merge(Doors::Folder::DONE => PLACE, Doors::Folder::REOPEN => PLACE).transform_values { it - [ "agent" ] }.freeze
  ITEM = %w[ id name parent folder modified ].freeze
  # With more than this inside, nobody reads them all before a yes: he puts it in the trash himself.
  INSIDE_MAX = 50
  WHEN = /\A\d{4}-\d{2}-\d{2}T[\d:.]{5,20}(Z|[+-]\d{2}:\d{2})\z/

  class << self
    def act?(act) = act.in?(ACTS)

    # Whether a name has the mark of a closed one, however it is written.
    def marked?(name) = name.to_s.match?(/\A\s*\[done\]/i)

    def shaped?(payload)
      root, code, folder, moved = payload.values_at("root", "code", "folder", "moved")
      return false unless moved.is_a?(Integer) && moved >= 0
      return false unless (payload.keys - FIELDS.fetch(payload["act"])).empty? && [ root, folder ].all? { id?(it) } && root != folder && code.to_s.match?(Doors::Folder::CODE)

      case payload["act"]
      when Doors::Folder::LIST then true
      when Doors::Folder::CLOSE then said?(payload["name"]) && listed?(payload["items"], folder) && payload["made"].is_a?(Array) && (payload["made"] - [ folder, *payload["items"].pluck("id") ]).empty?
      else payload["things"].then { it.is_a?(Array) && it.size.between?(1, 2) && it.uniq.size == it.size && it.all? { |id| id?(id) && id != root } }
      end
    end

    # To look: where, for which code, and the one-pager whose name is to change. To act: the folder, with what may be inside it, or the things to rename.
    def handed(payload, look:)
      if look then payload.slice("root", "code", "folder").merge({ "doc" => page_of(payload) }.compact)
      elsif payload["act"] == Doors::Folder::CLOSE then payload.slice("act", "root", "folder").merge("inside" => payload["items"].to_h { it.values_at("id", "modified") })
      else payload.slice("act", "things")
      end
    end

    # What the look is asked besides: the one-pager's name, or what is inside.
    def asks(payload) = payload["act"].in?(NAMES) ? ("names" if page_of(payload)) : "inside"

    # What a look adds to the report: `inside`, with the `name` of the folder, or `names`, each thing's mark and the digest of the rest of its name. Why nothing is known, in a word, when it
    # says less than it was asked. A folder that is not there any more has nothing to be said of.
    def read(document, payload, folders)
      folder = folders.find { it["id"] == payload["folder"] }
      return {} unless folder && folder["here"] && !folder["trashed"]
      return names(document, payload) if payload["act"].in?(NAMES)

      found, inside = document.values_at("found_inside", "inside")
      return :inside_many if found.is_a?(Integer) && found > INSIDE_MAX
      return :inside_unsaid unless inside.is_a?(Array) && inside.size == found && inside.all?(Hash)

      items = inside.map { |item| item.slice(*ITEM).merge("name" => shown(item["name"]), "modified" => (item["modified"] unless item["folder"])) }
      return :inside_unsaid unless listed?(items, payload["folder"]) && [ folder, *inside.select { it["folder"] } ].all? { |one| one["items"] == items.count { it["parent"] == one["id"] } }

      { "name" => shown(document["folders"].find { it["id"] == payload["folder"] }["name"]), "inside" => items.sort_by { it["id"] } }
    end

    # Each thing's mark by its id: whether it is there, or nil for one that is no longer in its place.
    def marks(report) = report["names"].to_h.transform_values { it["done"] if it["here"] }
    def bare(report) = report["names"].to_h.transform_values { it["bare"] }

    # Whether the folder is out: `trashed`, `gone` for one that is nowhere, or nil.
    def out(report, id)
      folder = report["folders"].find { it["id"] == id }
      folder ? ("trashed" if folder["trashed"]) : "gone"
    end

    # A name as he reads it, on one line and with nothing nobody sees: his own words, kept only so that he can say yes to them.
    def shown(name) = name.is_a?(String) ? AgentText::Cleaning.line(name).unicode_normalize(:nfc).truncate(Doors::Folder::NAME_MAX) : nil
    def said?(name) = name.is_a?(String) && name == shown(name)

    # The folder, and the one-pager when there is one to say something of, each as the agent read it and whether it is in its place; `:unsaid` when it left the one-pager out.
    def things_in(document, payload, page)
      doc, folder = document["doc"], document["folders"].find { it["id"] == payload["folder"] }
      there = { payload["folder"] => [ folder, folder["parent"] == payload["root"] ] }
      return there unless page
      return :unsaid unless document.key?("doc") && (doc.nil? || (doc.is_a?(Hash) && doc["id"] == page && doc["name"].is_a?(String) && doc.key?("parent") && doc["trashed"].in?([ true, false ])))

      there.merge(page => [ doc, doc.present? && doc["parent"] == payload["folder"] && !doc["trashed"] ])
    end

    private
      def id?(value) = Doors::Folder.id?(value)
      def page_of(payload) = payload["things"]&.without(payload["folder"])&.first

      def listed?(items, folder)
        return false unless items.is_a?(Array) && items.size <= INSIDE_MAX && items.all? { whole?(it) }

        ids = items.pluck("id")
        ids.uniq.size == ids.size && ids.exclude?(folder) && items.all? { it["parent"].in?([ folder, *items.select { |one| one["folder"] }.pluck("id") ] - [ it["id"] ]) }
      end

      def whole?(item)
        item.is_a?(Hash) && item.keys.sort == ITEM.sort && id?(item["id"]) && said?(item["name"]) && item["folder"].in?([ true, false ]) &&
          (item["folder"] ? item["modified"].nil? : item["modified"].is_a?(String) && item["modified"].match?(WHEN))
      end

      def names(document, payload)
        there = things_in(document, payload, page_of(payload))
        there.is_a?(Symbol) ? there : { "names" => there.slice(*payload["things"]).transform_values { |item, here| item ? name(item, here) : { "here" => false } } }
      end

      def name(item, here)
        { "here" => here, "done" => marked?(item["name"]), "bare" => Approval.digest(item["name"].unicode_normalize(:nfc).sub(/\A\s*\[done\]\s*/i, "")) }
      end
  end
end
