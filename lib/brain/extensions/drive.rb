module Brain
  module Extensions
    # The owner's Drive as an extension reaches it (J-05, spec/06 §7): one folder at a time, in the folder he named, by its own door, run by
    # the Core (Doors::Folder), and only with his yes to that very folder, or, in a round of Auto-sync, under the one yes of his that stays
    # (J-05, Doors::Folder::StandingYes). Nothing here opens a door or gives a yes.
    module Drive
      # Where the door works: the folder's id and its address.
      Root = Data.define(:id, :url)
      # What Brain knows of a record's folder: `state` (`there`, `many`, `moved` or `none`), whether Brain made it (`mine`), whether one was
      # asked for and nothing says if it was made (`unsure`), when an agent last looked, and its address.
      Folder = Data.define(:state, :id, :mine, :unsure, :seen_at, :url) do
        def there? = state == "there"
      end
      # The last send of a record's folder: its state (Run#state), what it ended with, in words, and its page. One this computer cut
      # (`cut?`) ended with none.
      Sending = Data.define(:state, :words, :path) do
        def cut? = state == ::Run::INTERRUPTED

        def self.of(run) = new(state: run.state, words: run.steps.first&.message.presence, path: ::Rails.application.routes.url_helpers.run_path(run))
      end

      # His standing yes: `state` is `on`, `ended` (`why`, a word of Doors::Folder::StandingYes's) or `none`, when he gave the last one, and whether rounds come by themselves.
      Standing = Data.define(:state, :why, :since, :rounds) do
        def on? = state == "on"
      end

      ADDRESS = "https://drive.google.com/drive/folders/"

      class << self
        include OwnDoor

        def root(door)
          setting_of(door).root&.then { Root.new(id: it, url: "#{ADDRESS}#{it}") }
        end

        # He names the folder, in person, for the extension's own command. Answers it.
        def set_root(door, folder)
          setting, caller = setting_of(door), ::Brain::Extensions.command_caller
          raise Refused.new(:door_unshown, field: "command", extension: setting.extension, command: ::Current.command.to_s) unless caller

          as_the_caller(caller) { setting.set_root(folder) }
          root(door)
        end

        # The record's folder as the door hands it over: to make it, or to put in the trash the one Brain made. It is worked out from what Brain
        # knows, never from what the extension says, but for the record's title. nil when there is no root, a title with nothing to see, a root that
        # is the record's own folder, or none of Brain's to take out.
        def making(door, code:, title:) = payload(door, ::Doors::Folder::MAKE, code) { ::Doors::Folder.name_for(code, title) unless inside_itself?(door, code:) }
        def trashing(door, code:) = payload(door, ::Doors::Folder::TRASH, code, &:name)

        # Whether the root he named is the folder Brain made for this very record.
        def inside_itself?(door, code:) = setting_of(door).root.then { it.present? && ::Doors::Folder::Standing.made?(door, code, it) }

        # The payload in words, for a page of the extension's. The gate's are the Core's own, written from the payload.
        def lines(payload) = ::Doors::Folder::Sheet.new(payload).lines
        def destination(payload) = ::Doors::Folder::Sheet.new(payload).destination

        # Each record's folder in the root of now, by the record's code: of those the door ever had to do with.
        def folders(door)
          standings(door).transform_values do |known|
            Folder.new(state: known.state, id: known.id, mine: known.mine?, unsure: known.unsure?, seen_at: known.seen_at, url: ("#{ADDRESS}#{known.id}" if known.there?))
          end
        end

        # What his standing yes would be to, as the door hands it over, or nil with no root or no agent; and what stands of it.
        def standing_payload(door) = ::Doors::Folder::StandingYes.payload(setting_of(door))

        def standing(door)
          yes = ::Doors::Folder::StandingYes.of(setting_of(door))
          state = yes.in_force? ? "on" : (yes.given? ? "ended" : "none")
          Standing.new(state:, why: yes.ended, since: yes.approval&.created_at, rounds: ::AutoSync::Settings.current.enabled?)
        end

        # His standing yes, given in person by the extension's own command, on the sheet the Core wrote (`exact_payload`); and taken back.
        def let(door, payload:, params:)
          setting = setting_of(door)
          caller = refuse_unshown(setting, payload, params)
          as_the_caller(caller) { setting.let_folders(payload, **provenance_of(caller)) }
        end

        def stop(door)
          setting, caller = setting_of(door), ::Brain::Extensions.command_caller
          raise Refused.new(:door_unshown, field: "command", extension: setting.extension, command: ::Current.command.to_s) unless caller

          yes = ::Doors::Folder::StandingYes.of(setting)
          raise ::Brain::Error::Validation.new(::Doors::Folder::Round.words(yes.given? ? :ended : :not_given)) unless yes.in_force?
          as_the_caller(caller) { yes.approval.withdraw(**provenance_of(caller)) }
        end

        # Why a round could make none now, in words, or nil: said before he gives the yes.
        def standing_trouble(door)
          ::Doors::AgentRun.refuse_unready(setting_of(door), ::Doors::Folder::KIND)
          nil
        rescue ::Brain::Error => refused
          refused.message
        end

        # Why no round makes one for now, in words, or nil: Brain does not hand his connector yet to an agent with nobody present.
        def hidden(door) = (::Doors::Folder::Round.words(:hidden) if ::Doors::AgentRun.hidden?(setting_of(door)))

        # Whether Brain hands his connector to the agent of a round: until it does (P4-13i), nobody may promise him what a round would make.
        def in_rounds? = ::Doors::AgentRun.connectors_alone?

        def per_round = ::Doors::Folder::StandingYes::PER_ROUND

        # Of these records (`{ code:, title: }`), the codes of those a round would make a folder for, in its order.
        def missing(door, listed) = ::Doors::Folder::Round.missing(setting_of(door), listed) { making(door, **it) }.pluck("code")

        # Of these records, the codes of those nobody knows the end of: while there is one, no round makes a folder.
        def held(door, listed) = ::Doors::Folder::Round.unsure(setting_of(door), listed)

        # For the routine of a round of Auto-sync: makes the folders that are missing under his standing yes, and answers how it ended, in words. `listed`
        # answers the records that may have one now (`{ code:, title: }`), and is asked again before each; `command` makes one with his yes to it.
        def make_missing(door, command:, listed:)
          setting, extension, running = setting_of(door), ::Current.acting_extension, ::Current.command
          asking = ->(&block) { ::Current.set(actor_kind: EXTENSION_ACTOR_KIND, actor_name: extension, command: running, &block) }

          ::Current.set(actor_kind: nil, actor_name: nil, command: nil) do
            ::Doors::Folder::Round.new(::Current.run, setting, command:, listed: -> { asking.call { listed.call } }, making: ->(record) { making(door, **record) }).make
          end
        end

        # A folder's send or a one-pager's: they go one at a time.
        def at_work? = ::Run.at_work([ ::Doors::Folder::Sending::RUN, ::Doors::OnePager::Sending::RUN ]).present?

        # The last send of each record's folder in the root of now, by the record's code: what one said of another root is not of this one.
        def last(door)
          root = setting_of(door).root or return {}
          sending.runs(door, root:).includes(:steps).order(:id).index_by { it.arguments.dig("payload", "code") }.transform_values { Sending.of(it) }
        end

        private
          def sending = ::Doors::Folder::Sending
          def standings(door) = setting_of(door).root&.then { ::Doors::Folder::Standing.all(door, it) } || {}

          def payload(door, act, code)
            root = setting_of(door).root or return
            known = ::Doors::Folder::Standing.of(door, root, code)
            name = yield(known) or return

            { "kind" => ::Doors::Folder::KIND, "act" => act, "agent" => ::Doors::AgentRun.agent&.slug, "root" => root, "code" => code, "name" => name,
              "folder" => known.id, "unsure" => (true if act == ::Doors::Folder::MAKE && known.unsure?),
              **(act == ::Doors::Folder::MAKE ? warnings(door, root, code, known) : {}) }.compact
          end

          # What may make it a second folder, said before his yes: one in the root of before, and what this Brain may not know of (`came_back`).
          def warnings(door, root, code, known) = { "elsewhere" => ::Doors::Folder::Standing.elsewhere(door, root, code), **came_back(code, known.known_at) }
      end
    end
  end
end
