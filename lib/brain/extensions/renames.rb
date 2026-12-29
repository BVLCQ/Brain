module Brain
  module Extensions
    # The new name of a record's folder and of its one-pager, after its title changed, as an extension reaches it (J-08, spec/06 §7): by the folder's own door, run by the Core
    # (Doors::Folder::Renaming), each time at a press of his, or by his words. The extension says what each record is called now; what the two are called on his Drive, what he is
    # shown and what stands of it are the Core's. The names Brain gave change with no yes to them apart; one somebody else gave, only with his yes to that very one. The yes that stays
    # (Drive.let) covers no rename.
    module Renames
      # What stands of one: `payload` is what his next press would do, or nil with nothing to rename; `whose` is `brain` when the names it changes are Brain's, `his` when somebody gave
      # them, and `unread` when nobody read them yet, which that press would do; `back` what puts back the names of before; and `unshown` whether one of them has a name
      # Brain cannot show him whole.
      Rename = Data.define(:payload, :whose, :back, :unshown) do
        # Whether Brain made all that has a name somebody gave: that name was changed. One Brain only found has the name it always had.
        def renamed_since? = whose == "his" && (payload["things"].pluck("id") - payload["made"]).empty?
        # Whether one of them has the mark of a closed one, which stays before the new name.
        def marked? = payload.present? && payload["done"].any?
      end

      class << self
        include OwnDoor

        # Of each record with a folder that is there, by its code; `titles` are what they are called now. `moves` are the events that change a record's title or its stage: a press, or a yes, from
        # before the last one no longer counts. Those whose names are Brain's come first: one somebody gave is left alone, and only another yes, to it, puts Brain's over it.
        def of_each(door, titles, moves: [])
          setting = setting_of(door)
          root = setting.root or return {}

          standings, pages = ::Doors::Folder::Standing.all(door, root).slice(*titles.keys).select { |_, known| known.there? }, ::Doors::OnePager::Standing.all(door)
          made = ::Doors::Attempt.written_there(door, standings.flat_map { |code, known| [ known.id, pages[code]&.id ] }.compact)
          moved, agent = ::Event.where(action: moves, code: standings.keys).group(:code).maximum(:id), ::Doors::AgentRun.agent&.slug

          standings.to_h do |code, known|
            place = { "kind" => ::Doors::Folder::KIND, "act" => ::Doors::Folder::RENAME, "agent" => agent, "root" => root, "code" => code, "folder" => known.id, "moved" => moved[code].to_i }.compact
            named = named(known, pages[code], code, titles[code])
            whose, things = next_of(known.names, named)
            [ code, Rename.new(payload: (payload(place, things, known, made) if things.any?), whose:, back: way_back(place, known, named, made), unshown: named.any? { known.names.unshown?(it["id"]) }) ]
          end
        end

        def lines(payload) = ::Doors::Folder::Renaming::Sheet.new(payload).lines
        # What of those lines says the names, and whose they are, and nothing else.
        def changes(payload) = ::Doors::Folder::Renaming::Sheet.new(payload).changes
        def destination(payload) = ::Doors::Folder::Renaming::Sheet.new(payload).destination

        private
          def sending = ::Doors::Folder::Sending
          def free?(payload) = ::Doors::Folder::Renaming.free?(payload)

          # The folder, and the one-pager Brain made in it, each with the name it has (nil for one nobody read) and the one its title gives.
          def named(known, page, code, title)
            return [] unless (name = ::Doors::Folder.name_for(code, title))

            folder = { "id" => known.id, "was" => known.names.called(known.id) { nil }, "name" => name }
            doc = { "id" => page.id, "was" => known.names.called(page.id) { page.place["name"] }, "name" => ::Doors::OnePager.titles_for(code, title)["name"] } if page&.mine? && !known.names.away?(page.id, page.seen_at)
            [ folder, doc ].compact.map { it.transform_values { |value| value && ::Doors::Folder::Renaming.bare(value) } }
          end

          def next_of(names, named)
            read, unread = named.reject { it["was"] == it["name"] || names.unshown?(it["id"]) }.partition { it["was"] }
            brains, his = read.partition { given?(names, it) }

            [ [ "brain", brains ], [ "his", his ], [ "unread", unread.map { it.except("was") } ] ].find { |_, things| things.any? } || [ nil, [] ]
          end

          # The name a one-pager was made with, which no run of the folder's says anything of, is Brain's.
          def given?(names, thing) = names.called(thing["id"]) { return true } && names.given?(thing["id"])

          def way_back(place, known, named, made)
            things = named.filter_map { |thing| known.names.before(thing["id"])&.then { { "id" => thing["id"], "was" => thing["was"], "name" => it } } }
            { **payload(place, things, known, made), "back" => true } if things.any?
          end

          def payload(place, things, known, made)
            ids = things.pluck("id")
            { **place, "things" => things, "made" => ids & made, "given" => things.select { it["was"] && given?(known.names, it) }.pluck("id"), "done" => ids.select { known.marked?(it) } }
          end
      end
    end
  end
end
