module Brain
  module Extensions
    # The owner's Drive as an extension reaches it (J-05, spec/06 §7): one folder at a time, in the folder he named, by its own door, run by
    # the Core (Doors::Folder), and only with his yes to that very folder. Nothing here opens a door or gives a yes.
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

        def at_work? = ::Run.at_work(::Doors::Folder::Sending::RUN).present?

        # The last send of each record's folder in the root of now, by the record's code: what one said of another root is not of this one.
        def last(door)
          root = setting_of(door).root or return {}
          sending.runs(door, root:).includes(:steps).order(:id).index_by { it.arguments.dig("payload", "code") }.transform_values do |run|
            Sending.new(state: run.state, words: run.steps.first&.message.presence, path: ::Rails.application.routes.url_helpers.run_path(run))
          end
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

          # What may make it a second folder: one in the root of before, and one this Brain may not know, since it came back from a copy, or from
          # Brain 2, after it last knew of any. A record made here since has none that it does not know.
          def warnings(door, root, code, known)
            since = known.known_at || born_at(code)
            { "elsewhere" => ::Doors::Folder::Standing.elsewhere(door, root, code), "restored" => ::Backup::Restore.came_back_from(since:), "imported" => ::Brain2::Import.came_since(since) }
          end

          def born_at(code) = ::Brain::Extensions.registry.record_type_with_prefix(::Codes.split(code).first)&.attributes&.fetch(:model)&.constantize&.find_by(code:)&.created_at
      end
    end
  end
end
