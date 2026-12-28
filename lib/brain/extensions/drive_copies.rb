module Brain
  module Extensions
    # The copies of a record's documents on the owner's Drive as an extension reaches them (J-05, spec/06 §7): each in the `Fontes` of the record's folder,
    # by the folder's own door, run by the Core (Doors::Copy), with his yes to exactly that document. The extension says which originals are the record's;
    # which of them may go, what he is shown and whether it goes are the Core's. Nothing here opens a door or gives a yes.
    module DriveCopies
      # One original of a record: its code, its file's name, why it does not go up, in words (`refusal`), and what Brain knows of its copy: `state` (`there`,
      # `many`, `moved` or `none`), whether Brain made it (`mine`), whether it is as Brain left it (`as_left`, nil when nobody could say), whether the agent wrote
      # another text than the one he approved (`differs`), whether one was asked for and nothing says if it was made (`unsure`), of a file that turned up after
      # one was asked for and that nobody confirmed the agent made, whether its text is the one he approved (`unconfirmed`: `unconfirmed_same`,
      # `unconfirmed_differs` or `unconfirmed_unread`, nil for any other), when an agent last looked, and its address.
      Copy = Data.define(:original, :label, :refusal, :state, :mine, :as_left, :differs, :unsure, :unconfirmed, :seen_at, :url) do
        def there? = state == "there"
      end
      # Those of one record. `state` is why Brain cannot tell its `Fontes` (`many_shelves`, `shelf_moved`), or nil; `kept` the codes of the originals that never go up.
      Shelf = Data.define(:state, :url, :copies, :kept)

      FILE = "https://drive.google.com/file/d/%s/view"

      class << self
        include OwnDoor

        # Of each record's folder, by its id, the originals among these (`{ folder => refs }`; what is no original's code is left out), with what stands of each
        # copy, and of the ones Brain copied before. They are read together: a list of them costs what one does.
        def of_each(door, asked)
          setting_of(door)
          standings = ::Doors::Copy::Standing.all(door)
          codes = asked.to_h { |folder, refs| [ folder, codes_in(refs) | standings[folder]&.originals.to_a ] }
          originals = ::Original.where(code: codes.values.flatten.uniq).includes(file_attachment: :blob).index_by(&:code)

          codes.to_h { |folder, refs| [ folder, shelf(standings[folder] || ::Doors::Copy::Standing.new([]), refs.filter_map { originals[it] }) ] }
        end

        # The copy as the door hands it over, to be made. nil with no folder that is there, or for a document that does not go.
        def making(door, code:, original:)
          setting, folder, known = known_of(door, code)
          document = ::Doors::Copy::Document.of(original)
          return if !folder&.there? || document.refusal

          copy = known.copy(original)
          { "kind" => ::Doors::Copy::KIND, "act" => ::Doors::Copy::COPY, "agent" => ::Doors::AgentRun.agent&.slug, "root" => setting.root, "folder" => folder.id, "code" => code,
            **document.fields, "shelf" => known.shelf, "file" => copy.id, "unsure" => (true if copy.unsure? || known.shelf_unsure?), **came_back(code, copy.known_at) }.compact
        end

        # The copy Brain made, to put in the trash as Brain left it, or nil for any other. It rests on nothing of the original's: one that was discarded since has its undo too.
        def trashing(door, code:, original:)
          copy = known_of(door, code).last.copy(original)
          return unless copy.mine?

          { "kind" => ::Doors::Copy::KIND, "act" => ::Doors::Copy::TRASH, "agent" => ::Doors::AgentRun.agent&.slug, **copy.place, "code" => code, "original" => original, "file" => copy.id, "seal" => copy.left_seal }.compact
        end

        # The last send of each copy, by the folder it went to and the original's code.
        def last(door)
          setting_of(door)
          sending.runs(door).includes(:steps).order(:id).index_by { it.arguments["payload"].values_at("folder", "original") }.transform_values { Drive::Sending.of(it) }
        end

        # The payload in words, for whoever shows it to him: what happens, and to be made the whole text.
        def lines(payload)
          lines = ::Doors::Copy.sheet(payload).lines
          payload["text"] ? lines + ::Gate::Line.payload(payload["text"]) : lines
        end

        private
          def sending = ::Doors::Copy::Sending

          # The door's setting, the record's folder in the root of now, and what is known of the copies in that very folder.
          def known_of(door, code)
            setting = setting_of(door)
            folder = ::Doors::Folder::Standing.of(door, setting.root, code) if setting.root
            [ setting, folder, ::Doors::Copy::Standing.of(door, code, folder&.id) ]
          end

          def codes_in(refs) = refs.filter_map { ::Codes.parse(it) if it.to_s.strip.match?(/\ASRC-\d+\z/i) }.uniq

          def shelf(known, originals)
            # One discarded, or that is no document any more, is listed while there may be a copy of it.
            originals = originals.reject { it.status == "descartado" && untold?(known.copy(it.code)) }
            kept, documents = originals.partition { ::Doors::Copy::Document.new(it).never? && untold?(known.copy(it.code)) }
            Shelf.new(state: known.shelf_state, url: ("#{Drive::ADDRESS}#{known.shelf}" if known.shelf && known.shelf_state.nil?), kept: kept.map(&:code), copies: documents.map { copy_of(it, known) })
          end

          def untold?(copy) = copy.state == "none" && !copy.unsure?

          def copy_of(original, known)
            document, copy = ::Doors::Copy::Document.new(original), known.copy(original.code)
            Copy.new(original: original.code, label: document.title.truncate(::DocLink::LABEL_MAX), refusal: document.refusal&.then { ::I18n.t(it, scope: "doors.copy.refusals") }, state: copy.state, mine: copy.mine?,
              as_left: copy.as_left?, differs: copy.differs?, unsure: copy.unsure?, unconfirmed: copy.unconfirmed, seen_at: copy.seen_at, url: (format(FILE, copy.id) if copy.there?))
          end

          # Whoever relays him has to show him this very text: the refusal carries it, since a page asked for by its address would leave it in the log.
          def unseen(payload) = { digest: digest(payload), shows: lines(payload).map(&:to_s) }
      end
    end
  end
end
