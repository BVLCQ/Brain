module Brain
  module Extensions
    # The closing of the folders of records that ended, as an extension reaches it (J-08, spec/06 §7): by the folder's own door, run by the Core
    # (Doors::Folder::Closing), each with his yes to that one. The extension says which records ended, and how; what would go, what he is shown and what stands of
    # it are the Core's. Nothing here opens a door or gives a yes.
    module Closings
      # What stands of one: `payload` is what his next yes would be to, or nil with nothing left to close; `back` what a yes to its way back would; `done` whether the
      # folder has [Done] in its name, `by_brain` since Brain asked for it, and `confirmed` when the agent said so; `out` the folder that went to the trash, if any, and
      # `aside` whether he put this very closing aside.
      Closing = Data.define(:payload, :back, :done, :by_brain, :confirmed, :out, :aside) do
        def waits? = payload.present? && !aside
      end
      # `until` is the last day Drive keeps it in the trash; `confirmed` when the agent said it was the one who put it there; `gone` when it is not there either.
      Out = Data.define(:until, :confirmed, :gone, :url)

      # How a record ended: its folder is marked, or goes to the trash.
      HOW = { "done" => ::Doors::Folder::DONE, "trash" => ::Doors::Folder::CLOSE }.freeze
      KEPT = 30.days
      TRASH = "https://drive.google.com/drive/trash"

      class << self
        include OwnDoor

        # Of each record with a folder the door had to do with, by its code; `ended` says how each one that ended did (`{ code => "done" | "trash" }`). `moves` are the
        # events of a record after which what he put aside before waits for him again.
        def of_each(door, ended, moves: [])
          setting = setting_of(door)
          root = setting.root or return {}

          standings, pages = ::Doors::Folder::Standing.all(door, root), ::Doors::OnePager::Standing.all(door)
          made = ::Doors::Attempt.written_there(door, standings.values.flat_map { [ it.id, *it.inside.to_a.pluck("id") ] }.compact)
          aside, agent = put_aside(setting, moves), ::Doors::AgentRun.agent&.slug

          standings.to_h do |code, known|
            place = { "kind" => ::Doors::Folder::KIND, "agent" => agent, "root" => root, "code" => code }.compact
            payload = next_of(known, pages[code], HOW[ended[code]], place, made)
            [ code, Closing.new(payload:, back: way_back(known, place), done: known.there? && known.marked?(known.id), by_brain: known.put.any?, confirmed: known.put.values.all?,
              out: (out(known.trashed) if known.trashed && !known.there?), aside: payload.present? && aside[code] == waiting(payload)) ]
          end
        end

        # He leaves this closing for later, or takes that back: for the extension's own command, in the voice of whoever called it.
        def put_aside!(door, code:, payload:) = as_told(door) { |setting, told| setting.put_closing_aside(code, waiting(payload), **told) }
        def bring_back!(door, code:) = as_told(door) { |setting, told| setting.bring_closing_back(code, **told) }

        def lines(payload) = ::Doors::Folder::Closing::Sheet.new(payload).lines
        def destination(payload) = ::Doors::Folder::Closing::Sheet.new(payload).destination

        private
          def sending = ::Doors::Folder::Sending

          # What identifies what waits, whichever agent would do it.
          def waiting(payload) = digest(payload.except("agent", "made"))

          def next_of(known, page, act, place, made)
            return unless act && known.there?

            place = { **place, "folder" => known.id }
            if act == ::Doors::Folder::DONE
              things = [ known.id, (page.id if page&.there? || page&.empty?) ].compact.reject { known.settled?(it) }
              { **place, "act" => act, "things" => things } if things.any?
            elsif known.inside.nil? then { **place, "act" => ::Doors::Folder::LIST }
            else { **place, "act" => act, "items" => known.inside, "made" => [ known.id, *known.inside.pluck("id") ] & made }
            end
          end

          # Off comes only the mark Brain put. What is in the trash only he restores: Brain looks whether he did.
          def way_back(known, place)
            if known.put.any? then { **place, "act" => ::Doors::Folder::REOPEN, "folder" => known.id, "things" => known.put.keys }
            elsif known.trashed && !known.trashed.gone && !known.there? then { **place, "act" => ::Doors::Folder::LIST, "folder" => known.trashed.id }
            end
          end

          def out(trashed) = Out.new(until: (trashed.at + KEPT).in_time_zone(::Current.time.time_zone).to_date, confirmed: trashed.confirmed, gone: trashed.gone, url: TRASH)

          # The digest of what he put aside, by the record's code, unless the record moved since.
          def put_aside(setting, moves)
            aside = setting.closings_aside
            moved = ::Event.where(action: moves, code: aside.keys).group(:code).maximum(:id)
            aside.reject { |code, event| moved[code].to_i > event.id }.transform_values { it.particulars["closing"] }
          end

          def as_told(door)
            setting, caller = setting_of(door), ::Brain::Extensions.command_caller
            raise Refused.new(:door_unshown, field: "command", extension: setting.extension, command: ::Current.command.to_s) unless caller

            as_the_caller(caller) { yield setting, provenance_of(caller) }
          end
      end
    end
  end
end
