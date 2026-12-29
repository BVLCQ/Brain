module Brain
  module Extensions
    # A record's one-pager on the owner's Drive as an extension reaches it (J-05, spec/06 §7): a Google Doc in the record's folder, by the folder's own
    # door, run by the Core (Doors::OnePager), each one made with his yes to exactly that text. The extension says what is in it; how it is written, what
    # he is shown and whether it goes are the Core's. Nothing here opens a door or gives a yes.
    module OnePagers
      # What Brain knows of a record's one-pager: `state` (`there`, `empty`, `many`, `moved` or `none`), whether Brain created it (`mine`), whether one was
      # asked for and nothing says if it was made (`unsure`), whether he approved a Detalhamento for it (`detailed`), whether the last look read there the text
      # he approved (`same`), whether Brain may still write in one that is empty (`writable`),
      # whether it was sent to and nothing says if the text went in (`unsettled`), whether it was sent to change the Resumo and nothing says if it did (`in_doubt`), the lines of the Resumo that are his now, by their keys, each with why (`apart`), the suggestions Brain left in it, the oldest first (`suggestions`),
      # when an agent last looked, its address, and when Brain wrote it (`written_at`), nil for one it did not. `known` is the Core's own, read once and handed back whole: an extension reads nothing in it.
      Page = Data.define(:state, :id, :mine, :unsure, :detailed, :same, :writable, :unsettled, :in_doubt, :apart, :suggestions, :seen_at, :url, :written_at, :known) do
        def there? = state == "there"
      end

      # Why a line is his: the reason (`edited`, `misplaced`, `unmarked` or `remarked`), and the same in words. He may leave it as it is, and Brain asks no more about it while
      # its text in Brain, and why it is his, are the same (`question`, `left`). One that is then as Brain left it again is `resumed`: Brain leaves it alone until he says otherwise.
      Why = Data.define(:reason, :words)

      # One text Brain was sent to leave as a suggestion, with his yes to it, and what became of it (`state`, of Doors::OnePager::Suggestions): `asked`, `waiting`, `missing`, `in`, `direct`, `removed` or
      # `refused`; `apart` is what else a look found changed then (`text`, `others`). `earlier` is of one refused in another one-pager of the record's. `open` is whether there is something for him to do about it, and
      # `watched` whether a look still asks for it. What it says is what he approved: of the document Brain keeps no text.
      Suggestion = Data.define(:text, :state, :apart, :at, :earlier, :open, :watched) do
        def open? = open
        def watched? = watched
      end

      ADDRESS = "https://docs.google.com/document/d/%s/edit"

      class << self
        include OwnDoor

        # The one-pager as the door hands it over, to be made: `head` and `body` are the rows of its two tables (`[key, label, text]`), and `detail` the
        # Detalhamento in simple Markdown, or nil for the one he last approved. nil with no folder that is there, no Detalhamento, or a title with nothing to see.
        # `addresses` answers, for the codes its texts name, `{ code => address }` of the ones that have a one-pager to lead to.
        def making(door, code:, title:, head:, body:, detail: nil, addresses: nil)
          setting, known = setting_of(door), standing(door, code)
          folder = ::Doors::Folder::Standing.of(door, setting.root, code) if setting.root
          return unless folder&.there? && (named = ::Doors::OnePager.titles_for(code, title))

          lines = layout.lines(detail)
          ((head, body)), spelling = laid([ { code:, head:, body: } ], beside: lines.map(&:last), addresses:)
          lines = lines.map { |kind, text| [ kind, spelling.of(text, within: code) ] }.presence || known.detail or return

          { "kind" => ::Doors::OnePager::KIND, "act" => ::Doors::OnePager::MAKE, "agent" => ::Doors::AgentRun.agent&.slug, "root" => setting.root, "folder" => folder.id,
            "code" => code, **named, "head" => head, "body" => body, "detail" => lines, "doc" => known.id, "unsure" => (true if known.unsure?), "unsettled" => (true if known.unsettled?), **came_back(code, known.known_at) }.compact
        end

        # The Resumos of the ones Brain created and wrote, to keep in step with what Brain has now, by the record's code: every line it left there, and of those the ones that
        # change. A line that is his now is only read, and so is every line of one asked to be only looked at (`look`). Each is asked for with its Page, `{ page:, code:, title:,
        # head:, body:, look: }`, and any other one-pager is left out. They are read together: a list of them costs what one does. `addresses` as in `making`.
        def syncing(asked, addresses: nil)
          asked = asked.select { it[:page].known&.lines.present? }
          tables, = laid(asked, addresses:)
          agent = ::Doors::AgentRun.agent&.slug if asked.any?

          asked.zip(tables).to_h { |one, laid| [ one[:code], in_step(one, laid, agent) ] }.compact
        end

        # The lines a sync would write, `[label, what Brain has now]`.
        def changes(payload) = ::Doors::OnePager.written(payload).map { it.values_at(1, 3) }

        # The rows that a version of Brain brought after it wrote a one-pager, to be put there (P6-06k): asked for as in `syncing`, for many at once, by the record's code. Only for one that lacks some, and where
        # nothing Brain knows is in the way (`barred`); each row goes below the one it follows in `body`.
        def upgrading(asked, addresses: nil)
          asked = asked.select { |one| one[:page].then { lacking(it, one[:body]).any? && barred(it).nil? } }
          return {} if asked.empty?

          tables, = laid(asked, addresses:)
          agent = ::Doors::AgentRun.agent&.slug
          asked.zip(tables).to_h { |one, laid| [ one[:code], with_new_rows(one, laid, agent) ] }
        end

        # The names of the rows of `body` that the one Brain created and wrote does not have, and why Brain puts none there now, in words, or nil.
        def lacking(page, body)
          there = page.known&.tables&.values&.flatten(1)&.map(&:first)
          there.blank? ? [] : body.reject { it.first.in?(there) }.map { layout.plain(it[1]) }
        end
        def barred(page) = page.known.barred&.then { ::Doors::OnePager.barred(it) }

        # A text for the Detalhamento of the one Brain created and wrote, to be left there as a suggestion, in the simple Markdown of the Detalhamento, and the ones left before, which are only read. With a
        # blank text it is only a look at those. nil with neither, and for any other one-pager. `addresses` as in `making`.
        def suggesting(page, code:, text:, addresses: nil)
          known = page.known
          return if known.nil? || known.lines.empty?

          lines = layout.lines(text)
          spelling = ::Doors::OnePager::Spelling.new(lines.map(&:last), addresses:)
          suggestion = layout.typed(lines.map { |kind, line| [ kind, spelling.of(line, within: code) ] }).presence
          watched = known.suggestions.of(known.id).select(&:watched?).map(&:lines) - [ suggestion ]
          return if suggestion.nil? && watched.empty?

          { "kind" => ::Doors::OnePager::KIND, "act" => ::Doors::OnePager::SUGGEST, "agent" => ::Doors::AgentRun.agent&.slug, **known.place, "code" => code, "doc" => known.id, "suggestion" => suggestion, "watched" => watched,
            **(suggestion ? { "unsure" => (true if known.suggestions.one(known.id, suggestion)&.state == "asked"), "restored" => came_back(code, nil)["restored"] } : {}) }.compact
        end

        # The one Brain created, to put in the trash as Brain left it, or nil for any other.
        def trashing(page, code:)
          known = page.known
          return unless known&.mine?

          { "kind" => ::Doors::OnePager::KIND, "act" => ::Doors::OnePager::TRASH, "agent" => ::Doors::AgentRun.agent&.slug, **known.place, "code" => code, "doc" => known.id, "seal" => known.seal, "unsettled" => (true if known.unsettled?) }.compact
        end

        # Each record's one-pager, by the record's code: of those the door ever had to do with.
        def pages(door)
          left = setting_of(door).lines_left
          ::Doors::OnePager::Standing.all(door).to_h do |code, known|
            his = known.apart.merge(known.resumed(code, left).transform_values { ::Doors::OnePager::RESUMED })
            [ code, Page.new(state: known.state, id: known.id, mine: known.mine?, unsure: known.unsure?, detailed: known.detail.present?, same: known.same?, writable: known.writable?, unsettled: known.unsettled?, in_doubt: known.in_doubt?,
              apart: his.transform_values { Why.new(reason: it, words: ::I18n.t(it, scope: "doors.one_pager.apart")) },
              suggestions: [ *known.suggestions.refused_before(known.id), *known.suggestions.of(known.id) ].map { said_of(it, known.id) }, seen_at: known.seen_at, url: (format(ADDRESS, known.id) if known.there? || known.empty?), written_at: known.written_at, known:) ]
          end
        end

        # What identifies a line that is his, with the text Brain has for it now; the ones he left as they are, `{ [code, line] => question }`; and his word to leave one (`label` is
        # what the history calls it), or to be asked about it again: for the extension's own command, in the voice of whoever called it. Nothing goes to Drive.
        def question(page, line, now) = page.known.question(line, now)
        def left(door) = setting_of(door).lines_left.transform_values { it["question"] }
        def leave!(door, page:, code:, line:, label:, question:)
          answer = { "question" => question, "kept" => page.known.resumed(code, setting_of(door).lines_left)[line], "label" => layout.plain(label) }
          as_told(door) { |setting, told| setting.leave_line(code, line, answer, **told) }
        end
        def bring_back!(door, code:, line:) = as_told(door) { |setting, told| setting.bring_line_back(code, line, **told) }

        # The last send of each record's one-pager, by the record's code.
        def last(door)
          setting_of(door)
          sending.runs(door).includes(:steps).order(:id).index_by { it.arguments.dig("payload", "code") }.transform_values { Drive::Sending.of(it) }
        end

        # The payload in words, for whoever shows it to him: what happens, and to be made the whole text.
        def lines(payload)
          sheet = ::Doors::OnePager::Sheet.new(payload)
          sheet.text? ? sheet.lines + ::Gate::Line.payload(sheet.text) : sheet.lines
        end

        private
          def sending = ::Doors::OnePager::Sending
          def layout = ::Doors::OnePager::Layout
          def standing(door, code) = ::Doors::OnePager::Standing.of(door, code)

          def said_of(one, doc)
            earlier = one.doc != doc
            Suggestion.new(text: one.lines.join("\n"), state: earlier ? "refused" : one.state, apart: one.apart.to_a, at: one.at, earlier:, open: !earlier && one.open?, watched: !earlier && one.watched?)
          end

          def in_step(asked, tables, agent)
            page, code, title, look = asked.values_at(:page, :code, :title, :look)
            known, named = page.known, ::Doors::OnePager.titles_for(code, title)
            return unless named
            # Rows Brain was sent to put there, and nobody saw since: until a look says if they went in, that is all there is to ask.
            return upgrade_of(known, code, agent, tables, adds: known.upgrade.rows, sent: true) if known.adding?

            rows = [ [ ::Doors::OnePager::TITLE, ::I18n.t("doors.one_pager.layout.title"), named["title"] ], *tables.flatten(1) ].filter_map { |key, label, now| [ key, label, known.lines[key], now ] if known.lines[key] }
            watched = rows.select { |key, _, left, now| look || left == [ now ] || page.apart.key?(key) }.map(&:first)

            { "kind" => ::Doors::OnePager::KIND, "act" => ::Doors::OnePager::SYNC, "agent" => agent, **known.place, "code" => code, "doc" => known.id, "rows" => rows, "watched" => watched }.compact
          end

          def with_new_rows(asked, tables, agent)
            known, keys = asked[:page].known, tables.last.map(&:first)
            there = known.tables["body"].map(&:first)
            news = tables.last.reject { it.first.in?(known.lines.keys) }
            adds = news.map { |row| [ *row, keys.first(keys.index(row.first)).reverse.find { it.in?(there) || news.assoc(it) } ] }

            upgrade_of(known, asked[:code], agent, tables, adds:)
          end

          # Every line that is there is only read, in the order of the document and by the name it has there.
          def upgrade_of(known, code, agent, tables, adds:, sent: nil)
            has = tables.flatten(1).to_h { |key, _, now| [ key, now ] }
            rows = known.tables.values.flatten(1).map { |key, label, text| [ key, label, [ text ], has[key] || text ] }
            rows.unshift([ ::Doors::OnePager::TITLE, ::I18n.t("doors.one_pager.layout.title"), known.lines[::Doors::OnePager::TITLE], known.lines[::Doors::OnePager::TITLE].last ])

            { "kind" => ::Doors::OnePager::KIND, "act" => ::Doors::OnePager::UPGRADE, "agent" => agent, **known.place, "code" => code, "doc" => known.id,
              "rows" => rows, "watched" => rows.map(&:first), "body" => known.tables["body"].map(&:first), "adds" => adds, "sent" => sent }.compact
          end

          # The two tables of each, as they are written, and what spelled their codes: a row with nothing to read in it says so. `beside` are the other texts that go with them.
          def laid(asked, beside: [], addresses: nil)
            pairs = asked.map { |one| one.values_at(:head, :body).map { |table| table.map { |key, label, text| [ key, layout.plain(label), layout.cell(text) || ::I18n.t("doors.one_pager.layout.none") ] } } }
            spelling = ::Doors::OnePager::Spelling.new([ *pairs.flatten(2).map(&:last), *beside ], addresses:)
            [ asked.zip(pairs).map { |one, pair| pair.map { |table| table.map { |key, label, text| [ key, label, spelling.of(text, within: one[:code]) ] } } }, spelling ]
          end

          # Whoever relays him has to show him this very text: the refusal carries it, since a page asked for by its address would leave it in the log.
          def unseen(payload) = { digest: digest(payload), shows: lines(payload).map(&:to_s) }
      end
    end
  end
end
