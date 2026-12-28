module Brain
  module Extensions
    # A record's one-pager on the owner's Drive as an extension reaches it (J-05, spec/06 §7): a Google Doc in the record's folder, by the folder's own
    # door, run by the Core (Doors::OnePager), each one made with his yes to exactly that text. The extension says what is in it; how it is written, what
    # he is shown and whether it goes are the Core's. Nothing here opens a door or gives a yes.
    module OnePagers
      # What Brain knows of a record's one-pager: `state` (`there`, `empty`, `many`, `moved` or `none`), whether Brain created it (`mine`), whether one was
      # asked for and nothing says if it was made (`unsure`), whether he approved a Detalhamento for it (`detailed`), whether the last look read there the text
      # he approved (`same`), whether Brain may still write in one that is empty (`writable`),
      # whether it was sent to and nothing says if the text went in (`unsettled`), when an agent last looked, and its address.
      Page = Data.define(:state, :id, :mine, :unsure, :detailed, :same, :writable, :unsettled, :seen_at, :url) do
        def there? = state == "there"
      end

      ADDRESS = "https://docs.google.com/document/d/%s/edit"

      class << self
        include OwnDoor

        # The one-pager as the door hands it over, to be made: `head` and `body` are the rows of its two tables (`[key, label, text]`), and `detail` the
        # Detalhamento in simple Markdown, or nil for the one he last approved. nil with no folder that is there, no Detalhamento, or a title with nothing to see.
        def making(door, code:, title:, head:, body:, detail: nil)
          setting, known = setting_of(door), standing(door, code)
          folder = ::Doors::Folder::Standing.of(door, setting.root, code) if setting.root
          return unless folder&.there? && (named = ::Doors::OnePager.titles_for(code, title))

          rows, lines = laid(head, body), layout.lines(detail)
          spelling = ::Doors::OnePager::Spelling.new([ *rows.flatten(1).map(&:last), *lines.map(&:last) ])
          head, body = rows.map { |table| table.map { |key, label, text| [ key, label, spelling.of(text) ] } }
          lines = lines.map { |kind, text| [ kind, spelling.of(text) ] }.presence || known.detail or return

          { "kind" => ::Doors::OnePager::KIND, "act" => ::Doors::OnePager::MAKE, "agent" => ::Doors::AgentRun.agent&.slug, "root" => setting.root, "folder" => folder.id,
            "code" => code, **named, "head" => head, "body" => body, "detail" => lines, "doc" => known.id, "unsure" => (true if known.unsure?), "unsettled" => (true if known.unsettled?), **came_back(code, known.known_at) }.compact
        end

        # The one Brain created, to put in the trash as Brain left it, or nil for any other.
        def trashing(door, code:)
          known = standing(door, code)
          return unless known.mine?

          { "kind" => ::Doors::OnePager::KIND, "act" => ::Doors::OnePager::TRASH, "agent" => ::Doors::AgentRun.agent&.slug, **known.place, "code" => code, "doc" => known.id, "seal" => known.seal, "unsettled" => (true if known.unsettled?) }.compact
        end

        # Each record's one-pager, by the record's code: of those the door ever had to do with.
        def pages(door)
          setting_of(door)
          ::Doors::OnePager::Standing.all(door).transform_values do |known|
            Page.new(state: known.state, id: known.id, mine: known.mine?, unsure: known.unsure?, detailed: known.detail.present?, same: known.same?, writable: known.writable?, unsettled: known.unsettled?, seen_at: known.seen_at,
              url: (format(ADDRESS, known.id) if known.there? || known.empty?))
          end
        end

        # The last send of each record's one-pager, by the record's code.
        def last(door)
          setting_of(door)
          sending.runs(door).includes(:steps).order(:id).index_by { it.arguments.dig("payload", "code") }.transform_values { Drive::Sending.of(it) }
        end

        # The payload in words, for whoever shows it to him: what happens, and to be made the whole text.
        def lines(payload)
          sheet = ::Doors::OnePager::Sheet.new(payload)
          sheet.make? ? sheet.lines + ::Gate::Line.payload(sheet.text) : sheet.lines
        end

        private
          def sending = ::Doors::OnePager::Sending
          def layout = ::Doors::OnePager::Layout
          def standing(door, code) = ::Doors::OnePager::Standing.of(door, code)

          # A row with nothing to read in it says so.
          def laid(*tables) = tables.map { |table| table.map { |key, label, text| [ key, layout.plain(label), layout.cell(text) || ::I18n.t("doors.one_pager.layout.none") ] } }

          # Whoever relays him has to show him this very text: the refusal carries it, since a page asked for by its address would leave it in the log.
          def unseen(payload) = { digest: digest(payload), shows: lines(payload).map(&:to_s) }
      end
    end
  end
end
