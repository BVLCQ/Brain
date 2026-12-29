# The name of an opportunity's folder, and of its one-pager, after the title changed (J-08, spec/06 §7): what is handed over, and what a look says for it. The payload is
# what he is shown before he presses:
#
#   { "kind" => Doors::Folder::KIND, "act" => RENAME, "agent" => …, "root" => …, "code" => "OPP-0001", "folder" => its id, "moved" => the id of the last event that changed its
#     record's title or stage, "things" => [ { "id", "was" => the name it has now, as last known, "name" => the new one } ], "made" => the ids of what Brain recorded as it
#     created it, "given" => of those whose name now is one Brain gave, "done" => of those that have the mark of a closed one, as last seen, "back" => true when it puts a name of before back }
#
# To change the names Brain gave has no gate of its own, for it keeps what Brain created (`free?`); over a name somebody gave, his yes to that very one is needed. With no `was`, nobody
# read the name yet: that press only sends the agent to read it (`reading?`), and has no gate either. A name is compared, and given, without the [Done] of a closed one, which stays.
# What has another name than `was` when the agent looks is left alone, and so is all that was asked with it. That name is kept, the one exception a LIST is too: he has to read it
# before he says that Brain's goes over it.
module Doors::Folder::Renaming
  RENAME = Doors::Folder::RENAME
  FIELDS = %w[ kind act agent root code folder moved things made given done back ].freeze
  # A mark he put, or took, meanwhile stops nothing: whichever it is, it stays.
  STANDS = (FIELDS - %w[ agent done ]).freeze
  WAS, NEW, OTHER = "was", "name", "other"
  DONE = /\A\s*\[done\]\s*/i

  class << self
    def act?(act) = act == RENAME
    def reading?(payload) = payload["things"].any? { !it.key?("was") }
    # Whether it goes with no yes: it only reads, or every name it changes is one Brain gave.
    def free?(payload) = act?(payload["act"]) && (reading?(payload) || (payload["things"].pluck("id") - payload["given"]).empty?)

    def shaped?(payload)
      root, folder, things = payload.values_at("root", "folder", "things")
      return false unless (payload.keys - FIELDS).empty? && payload["moved"].is_a?(Integer) && payload["moved"] >= 0 && payload["code"].to_s.match?(Doors::Folder::CODE)
      return false unless [ root, folder ].all? { Doors::Folder.id?(it) } && root != folder && things.is_a?(Array) && things.size.between?(1, 2) && things.all? { thing?(it, root) }

      ids = things.pluck("id")
      return false unless ids.uniq.size == ids.size && (ids.size == 1 || ids.include?(folder)) && things.map { it.key?("was") }.uniq.size == 1
      return false unless payload.values_at("made", "given", "done").all? { it.is_a?(Array) && (it - ids).empty? }

      !payload.key?("back") || (payload["back"] == true && !reading?(payload))
    end

    # To look: where, for which code, and the one-pager. To act: each thing, its name now and the new one.
    def handed(payload, look:)
      look ? payload.slice("root", "code", "folder").merge({ "doc" => page_of(payload) }.compact) : payload.slice("act", "things")
    end

    def asks(payload) = ("names" if page_of(payload))
    def page_of(payload) = payload["things"].pluck("id").without(payload["folder"]).first

    # What a look adds to the report: of each thing whether it is in its place, whether it has the mark, and which name it has: `was`, `name`, or another, which is said when it can be
    # shown whole. In a word, why nothing is known, when it says less than it was asked.
    def read(document, payload, folders)
      folder = folders.find { it["id"] == payload["folder"] }
      return {} unless folder && folder["here"] && !folder["trashed"]

      there = Doors::Folder::Closing.things_in(document, payload, page_of(payload))
      there.is_a?(Symbol) ? there : { "names" => payload["things"].to_h { |thing| [ thing["id"], named(thing, *there.fetch(thing["id"])) ] } }
    end

    # A name as it is given and compared: without the mark, its accents in one way.
    def bare(name) = name.unicode_normalize(:nfc).sub(DONE, "")

    private
      def thing?(thing, root)
        thing.is_a?(Hash) && (thing.keys - %w[ id was name ]).empty? && Doors::Folder.id?(thing["id"]) && thing["id"] != root && thing.except("id").values.all? { Doors::Folder::Closing.said?(it) && it.present? } &&
          thing["name"].present? && thing["name"] != thing["was"]
      end

      def named(thing, item, here)
        return { "here" => false } unless here

        name = bare(item["name"])
        is = { thing["was"] => WAS, thing["name"] => NEW }.fetch(name, OTHER)
        { "here" => true, "done" => Doors::Folder::Closing.marked?(item["name"]), "is" => is, **(is == OTHER && name.present? && Doors::Folder::Closing.said?(name) ? { "name" => name } : {}) }
      end
  end
end
