# One opportunity's one-pager on the owner's Google Drive, a Google Doc in the opportunity's folder, made once or put in the trash by his
# agent (J-05, spec/06 §7): what a door hands over, the tools each turn needs, and what the agent's answer says. The payload is what he approves:
#
#   { "kind" => KIND, "act" => "make" | "trash", "agent" => …, "root" => the folder he gave, "folder" => the opportunity's, "code" => "OPP-0001",
#     "name" => "One-pager — OPP-0001: …", "title" => "OPP-0001: …", "head" and "body" => the Resumo, rows of [key, label, text],
#     "detail" => the Detalhamento, lines of [kind, text], "doc" => the id of the one Brain knows, if any, "unsure" => true, "unsettled" => true, "restored" and "imported" =>
#     as a folder's say; and, to the trash, "seal" => the digest of the text Brain left in it, in place of the texts }
#
# The Resumo of one that is there is kept in step by an act of its own, `sync`: in place of the texts, "rows" => every line Brain wrote there, `[key, label, [what
# Brain left there, one or two], what Brain has now]`, and "watched" => the keys of those that are only read.
#
# The rows a version of Brain brought after it was written are put there by another, `upgrade`: a sync's payload where every line is only read, with "body" => the keys of the second table, in its
# order, and "adds" => the new rows, `[key, label, text, the key of the row above, or nil]`; and "sent" => true when they were sent already and nobody saw if they went in: then it only looks.
#
# The Detalhamento is the editors' after it was written: there the agent only leaves a suggestion (J-05), by another act of its own, `suggest`: in place of the texts, "suggestion" => the
# lines of it, as they are written, "watched" => the ones left before that are not in the text, each its lines, which are only read, "unsure" => true when this very one was sent and nobody saw it there, and "restored" as above.
# With no "suggestion" it only looks.
#
# It takes turns under one yes. `LOOK` only reads. `KIND` creates an empty Doc, or puts one in the trash. `TEXT` writes in the empty Doc Brain
# created, all at once: the Docs API applies the whole list of requests or none of it, so a Doc is empty or whole, and the requests are Brain's own
# (Doors::OnePager::Layout), never the agent's. `ROWS` puts a new text in the places Brain named, and nowhere else, by the revision the look read. `SUGGESTION` puts one at the end
# of the Doc in the Docs API's suggest mode, by that revision too: Brain names no place in it, and the look after tells a suggestion from a text that went straight in.
#
# A Doc in the opportunity's folder that is called a one-pager and has its code is its one-pager, whoever made it: Brain makes no other, and
# writes nothing in it.
#
# What comes back is kept as ids and answers to Brain's questions, never a title or a text: what is in his documents is not Brain's to keep.
module Doors::OnePager
  KIND, TEXT, ROWS, SUGGESTION, LOOK = "one_pager", "one_pager_text", "one_pager_rows", "one_pager_suggestion", "one_pager_look"
  MAKE, SYNC, UPGRADE, SUGGEST, TRASH = "make", "sync", "upgrade", "suggest", "trash"
  READS = %w[ get_file_metadata search_files read_doc ].freeze
  CREATES, WRITES, TRASHES = "create_file", "update_doc", "trash_file"
  # What each kind of turn needs in the door's list, by operation.
  KINDS = { KIND => [ *READS, CREATES, WRITES, TRASHES ], TEXT => [ *READS, WRITES ], ROWS => [ *READS, WRITES ], SUGGESTION => [ *READS, WRITES ], LOOK => READS }.freeze

  PLACE = %w[ kind act agent root folder code name doc ].freeze
  CONTENT = %w[ title head body detail ].freeze
  # What may make it a second one, said before his yes, as a folder's.
  WARNINGS = %w[ restored imported ].freeze
  FIELDS = { MAKE => [ *PLACE, *CONTENT, "unsure", "unsettled", *WARNINGS ], SYNC => [ *PLACE, "rows", "watched" ], UPGRADE => [ *PLACE, "rows", "watched", "body", "adds", "sent" ],
    SUGGEST => [ *PLACE, "suggestion", "watched", "unsure", "restored" ], TRASH => [ *PLACE, "seal", "unsettled" ] }.freeze
  # Every range Brain names in the Doc, so that it can find there what is its own.
  RANGE = "brain:"
  TITLE = "titulo"
  KEY = /\A[a-z]{2,20}\z/
  LINES = %w[ h3 h4 p ul ol ].freeze
  # The first columns are one table and the rest another: a Doc's page has room for this many.
  HEAD_MAX, BODY_MAX = 3, 12
  # Why a line of the Resumo is his now, by a look. `UNREAD` is none of these: nobody knows.
  APART = %w[ edited misplaced unmarked remarked ].freeze
  UNREAD = "unread"
  # Why Brain leaves alone a line that is as it left it: he left that very line as it is, while it was his, and has not said since that Brain may take it up again.
  RESUMED = "resumed"
  DOCS_MAX = 50
  # What the Docs API calls a state of a Doc's text, and nothing reads but the agent that compares it.
  REVISION = /\A[[:graph:]]{1,200}\z/

  # Where the one-pager is, by a look: `there` (with its `id`), `empty`, `many`, `moved` or `none`; whether what is in it is what Brain left (`same`), and
  # whether anybody commented on it or suggested something (`remarks`, nil when nobody could say).
  Place = Data.define(:state, :id, :same, :remarks) do
    def initialize(state:, id: nil, same: nil, remarks: nil) = super

    def there? = state == "there"
  end

  class << self
    def kind?(kind) = KINDS.key?(kind)
    def sheet(payload) = Sheet.new(payload)

    # What the Doc is called, and the title in it: one line each. nil for a title with nothing to see.
    def titles_for(code, title)
      Doors::Folder.name_for(code, Layout.plain(title))&.then { { "name" => "One-pager — #{it}".truncate(Doors::Folder::NAME_MAX), "title" => it } }
    end

    # Whether Brain can hand this over: one act on one Doc, in the opportunity's folder, and nothing else.
    def shaped?(payload)
      return false unless FIELDS.key?(payload["act"]) && (payload.keys - FIELDS[payload["act"]]).empty? && payload.values_at("root", "folder").all? { id?(it) }
      return false unless payload["code"].to_s.match?(Doors::Folder::CODE) && payload["name"].is_a?(String) && payload["name"].length <= Doors::Folder::NAME_MAX && paged?(payload["name"], payload["code"])
      return false unless !payload.key?("doc") || (id?(payload["doc"]) && payload.values_at("root", "folder").exclude?(payload["doc"]))
      return false unless !payload.key?("unsettled") || payload["unsettled"] == true
      return payload.key?("doc") && payload["seal"].to_s.match?(/\A\h{64}\z/) if payload["act"] == TRASH
      return payload.key?("doc") && steps?(payload["rows"], payload["watched"]) if payload["act"] == SYNC
      return payload.key?("doc") && steps?(payload["rows"], payload["watched"]) && added?(*payload.values_at("rows", "watched", "body", "adds", "sent")) if payload["act"] == UPGRADE
      return payload.key?("doc") && left?(*payload.values_at("suggestion", "watched", "unsure", "restored")) if payload["act"] == SUGGEST

      return false unless payload.values_at(*WARNINGS).compact.all? { it.is_a?(String) && it.match?(Doors::Folder::MOMENT) } && payload["unsure"].in?([ nil, true ])
      text?(payload["title"]) && rows?(payload["head"], HEAD_MAX) && rows?(payload["body"], BODY_MAX) && (payload["head"] + payload["body"]).map(&:first).uniq!.nil? && lines?(payload["detail"])
    end

    # The tools of the door's list this turn needs, and no other: the one that creates does not write, and the one that writes creates nothing.
    def tools(listed, payload, kind: KIND)
      needed = case kind
      when LOOK then READS
      when TEXT, ROWS, SUGGESTION then [ *READS, WRITES ]
      else [ *READS, payload["act"] == MAKE ? CREATES : TRASHES ]
      end
      listed.select { it.to_s.split("__").last.in?(needed) }
    end

    # What the agent is handed: to look, where and for which code; to create, that and the name; to write, the Doc and Brain's own requests.
    def handed(payload, kind: KIND)
      case kind
      when LOOK then payload.slice("root", "folder", "code", "doc").merge(payload["act"].in?([ SYNC, UPGRADE ]) ? { "ranges" => read_rows(payload).map { "#{RANGE}#{it[0]}" } } : {})
      when TEXT then payload.slice("doc", "name").merge("requests" => Layout.new(payload).requests)
      when ROWS then payload.slice("doc", "revision").merge("requests" => payload["act"] == UPGRADE ? new_rows(payload) : written(payload).map { |key, _, _, now| { "replaceNamedRangeContent" => { "namedRangeName" => "#{RANGE}#{key}", "text" => now } } })
      when SUGGESTION then payload.slice("doc", "revision").merge("requests" => [ { "insertText" => { "endOfSegmentLocation" => {}, "text" => "\n#{payload["suggestion"].join("\n")}" } } ])
      else payload.slice("act", "folder", "code", "name", *(%w[ doc revision ] if payload["act"] == TRASH))
      end
    end

    # The words an agent is given for a turn.
    def prompt(payload, kind:)
      case kind
      when KIND then "#{KIND}.#{payload["act"]}"
      when LOOK then { SYNC => "one_pager_rows_look", UPGRADE => "one_pager_rows_look", SUGGEST => "one_pager_suggestions_look" }.fetch(payload["act"], LOOK)
      else kind
      end
    end

    # The lines a sync writes.
    def written(payload) = payload["rows"].reject { it[0].in?(payload["watched"]) }

    # The lines a look is asked for: the ones Brain wrote, and the new ones, which are there once they went in.
    def read_rows(payload) = payload["rows"] + payload["adds"].to_a.map { |key, label, text, _| [ key, label, [ text ], text ] }

    # Why no row goes in a Doc now, in words (Doors::OnePager::Standing#barred).
    def barred(reason) = I18n.t("doors.one_pager.barred.why", why: I18n.t(reason, scope: "doors.one_pager.barred"))

    # The digest of all the text in a Doc, its spacing apart: how a table is read back line by line is the agent's to choose.
    def seal(text) = Approval.digest(bare(text))
    def empty_seal = seal("")

    # The attempt's fields for an answer, `document` being nil when it cannot be read. `known` says which of some ids a look of the door read already.
    def judge(document, payload, kind: KIND, known: ->(_ids) { [] })
      if kind == LOOK then looked(document, payload)
      elsif document.nil? then failed(:unreadable)
      elsif document["status"] != "ok" then failed(document["reason"].in?(%w[ existe mudou sem_sugestao ]) ? document["reason"] : :stopped)
      elsif kind == TEXT then document["doc"] == payload["doc"] ? done({ "filled" => payload["doc"] }) : failed(:beyond_text)
      elsif kind == ROWS then document["doc"] == payload["doc"] ? done({ "synced" => payload["doc"] }) : failed(:beyond_text)
      elsif kind == SUGGESTION then document["doc"] == payload["doc"] ? done({ "suggested" => payload["doc"] }) : failed(:beyond_text)
      elsif payload["act"] == MAKE then made(document["file"], payload, known)
      else document["trashed"] == payload["doc"] ? done({ "trashed" => payload["doc"] }) : failed(:beyond)
      end
    end

    def failed(reason, report: {}, read_back: {}, **values)
      { status: "falhou", message: I18n.t(reason, scope: "doors.one_pager.failures", **values), report:, read_back: }
    end

    # The Doc Brain knew (`id`) that is somewhere else, or is called a one-pager no more, is his now: it is `moved`, not gone.
    def place(report, id)
      there = report["docs"].select { it["here"] && it["paged"] && !it["trashed"] }
      return Place.new("many") if there.many?
      return there.sole.then { Place.new(it["empty"] ? "empty" : "there", *it.values_at("id", "same", "remarks")) } if there.any?

      report["docs"].any? { it["id"] == id && !it["trashed"] } ? Place.new("moved", id) : Place.new("none")
    end

    # Why a Doc to put in the trash stays, by a look, or nil: `gone` is there no more, and the others are his now.
    def staying(report, id)
      doc = report["docs"].find { it["id"] == id }
      if doc.nil? || doc["trashed"] then :gone
      elsif !doc["here"] then :moved
      elsif !doc["named"] then :renamed
      elsif !doc["same"] || doc["revision"].nil? then :edited
      elsif doc["remarks"].nil? then :uncounted
      elsif doc["remarks"] then :remarked
      end
    end

    # Whether a name is of this opportunity's one-pager, however it is written: `One-pager — OPP-0001: …`, `one_pager_opp_1`, `[Done] One-pager…`.
    def paged?(name, code)
      prefix, number = code.split("-")
      name.to_s.match?(/one[\W_]{0,3}pager/i) && name.to_s.match?(/(?<!\p{Alnum})#{prefix}[\W_]{0,3}0*#{number.to_i}(?!\d)/i)
    end

    private
      def bare(text) = AgentText::Cleaning.text(text).unicode_normalize(:nfc).gsub(AgentText::Cleaning::SPACES, "")
      def id?(value) = value.is_a?(String) && value.match?(Doors::Attempt::DOC_ID)
      # What goes in the Doc goes as it is read: one line with something in it, and nothing nobody sees.
      def text?(value) = value.is_a?(String) && value.present? && value == Layout.plain(value)
      def rows?(rows, max) = rows.is_a?(Array) && rows.size.between?(1, max) && rows.all? { |row| row.is_a?(Array) && row.size == 3 && row[0].to_s.match?(KEY) && row[0] != TITLE && text?(row[1]) && cell?(row[2]) }
      def steps?(rows, watched)
        return false unless rows.is_a?(Array) && rows.size.between?(1, 1 + HEAD_MAX + BODY_MAX) && watched.is_a?(Array)
        return false unless rows.all? { |row| row.is_a?(Array) && row.size == 4 && row[0].to_s.match?(KEY) && text?(row[1]) && row[2].is_a?(Array) && row[2].size.between?(1, 2) && [ *row[2], row[3] ].all? { row[0] == TITLE ? text?(it) : cell?(it) } }
        keys = rows.map(&:first)
        keys.uniq.size == keys.size && watched.uniq.size == watched.size && (watched - keys).empty?
      end

      def added?(rows, watched, body, adds, sent)
        return false unless sent.in?([ nil, true ]) && watched.size == rows.size && rows.all? { it[2].one? } && [ body, adds ].all? { it.is_a?(Array) && it.any? } && body.uniq.size == body.size && (body - rows.map(&:first)).empty?
        return false unless adds.all? { it.is_a?(Array) && it.size == 4 } && body.size + adds.size <= BODY_MAX && rows?(adds.map { it.first(3) }, BODY_MAX)

        there = body.dup
        (adds.map(&:first) & rows.map(&:first)).empty? && [ adds.map(&:first), adds.map(&:last) ].all? { it.uniq.size == adds.size } && adds.all? { |key, _, _, above| (above.nil? || above.in?(there)).tap { there << key } }
      end

      # The second table as it is, and what puts the new rows in it, from where the look found that it begins.
      def new_rows(payload)
        body = payload["body"].map { payload["rows"].assoc(it) }.map { |key, label, left, _| [ key, label, left.sole ] }
        Layout.new("body" => body).adding(payload["adds"], table: payload["table"])
      end

      def left?(suggestion, watched, unsure, restored)
        return false unless watched.is_a?(Array) && [ suggestion, *watched ].compact.all? { |lines| lines.is_a?(Array) && lines.any? && lines.all? { text?(it) } }
        return watched.any? && unsure.nil? && restored.nil? unless suggestion

        unsure.in?([ nil, true ]) && (restored.nil? || (restored.is_a?(String) && restored.match?(Doors::Folder::MOMENT)))
      end

      def cell?(value) = value.is_a?(String) && value.present? && value.split("\n", -1).all? { text?(it) }
      def lines?(lines) = lines.is_a?(Array) && lines.any? && lines.all? { |line| line.is_a?(Array) && line.size == 2 && line[0].in?(LINES) && text?(line[1]) }

      def done(report, read_back: { "same" => true }) = { status: "ok", message: nil, report: { "status" => "ok", **report }, read_back: }

      # Nothing is known from a look that did not find the folder in the root, that counted more Docs than it listed, or that left out the one it was asked for.
      def looked(document, payload)
        folder, list = document&.dig("folder"), document&.dig("docs")
        return failed(:look_unreadable) unless document && document["status"] == "ok" && folder.is_a?(Hash) && document["found"].is_a?(Integer) && list.is_a?(Array) && list.size <= DOCS_MAX
        return failed(:look_unreadable) unless list.all? { whole?(it) } && list.pluck("id").uniq.size == list.size
        return failed(:no_folder) unless folder["id"] == payload["folder"] && folder["parent"] == payload["root"] && folder["folder"] == true && folder["trashed"] == false

        # A file that only has the name is nobody's one-pager. The very one it was asked for is a Doc, or nothing is known.
        files, docs = list.partition { !it["doc"] }
        return failed(:not_doc) if files.any? { it["id"] == payload["doc"] }

        docs = docs.map { answered(it, payload) }
        return failed(:unsaid) if payload["act"].in?([ SYNC, UPGRADE ]) && docs.any? { it["id"] == payload["doc"] && !it["trashed"] && it["rows"].nil? }
        # One that says nothing of the rest of the Doc, or of where its lines are, is no look at whether rows may go in, nor at whether they did.
        return failed(:unsaid) if payload["act"] == UPGRADE && docs.any? { it["id"] == payload["doc"] && !it["trashed"] && !it.key?("grid") }
        return failed(:unsaid) if payload["act"] == SUGGEST && docs.any? { it["id"] == payload["doc"] && !it["trashed"] && it["suggestions"].nil? }
        unsaid = payload["doc"] && docs.pluck("id").exclude?(payload["doc"]) && document["gone"] != payload["doc"]
        return failed(:unsaid) if unsaid || document["found"] > files.size + docs.count { it["here"] && it["paged"] && !it["trashed"] }

        done({ "docs" => docs }, read_back: {})
      end

      def whole?(doc)
        doc.is_a?(Hash) && id?(doc["id"]) && doc["name"].is_a?(String) && (doc["parent"].nil? || doc["parent"].is_a?(String)) && doc.key?("parent") && doc["trashed"].in?([ true, false ]) && doc["doc"].in?([ true, false ])
      end

      # One Doc as the agent read it, in answers and not in words. What it could not read is in no answer: nobody says that it is empty, nor that it has a text.
      def answered(doc, payload)
        text, ranges = doc["text"], doc["ranges"]
        left = payload["seal"] || seal(Layout.new(payload).text)
        same = payload["act"].in?([ MAKE, TRASH ]) && text.is_a?(String) && seal(text) == left && ranges.is_a?(Array) && (ranges_of(payload) - ranges).empty?
        remarks = doc["comments"].is_a?(Integer) && doc["suggestions"].in?([ true, false ]) ? doc["comments"] != 0 || doc["suggestions"] : nil

        { "id" => doc["id"], "here" => doc["parent"] == payload["folder"], "trashed" => doc["trashed"], "paged" => paged?(doc["name"], payload["code"]), "named" => Doors::Folder.same_name?(doc["name"], payload["name"]),
          "empty" => (seal(text) == empty_seal if text.is_a?(String)), "same" => same, "remarks" => remarks, "revision" => revision(doc), **(doc["id"] == payload["doc"] ? asked_of(doc, payload) : {}) }
      end

      def asked_of(doc, payload)
        case payload["act"]
        when SYNC, UPGRADE then { "rows" => lines_of(doc, payload), **whole_of(doc, payload) }
        when SUGGEST then suggestions_of(doc, payload)
        else {}
        end
      end

      # What a look says of the suggestions: of each it was asked for, by the digest of its text, where it is (`found_in`), and a digest of all the text of the Doc (`settled`), of all that is only
      # suggested in it (`suggested`) and of all that is suggested to go (`struck`). nil for each when the agent did not tell them apart.
      def suggestions_of(doc, payload)
        digests = digests_of(doc) or return { "suggestions" => nil }
        text, suggested = doc["text"], doc["suggested"].join("\n")
        { **digests,
          "suggestions" => [ payload["suggestion"], *payload["watched"] ].compact.to_h { |lines| [ Suggestions.seal(lines), found_in(text, suggested, lines) ] } }
      end

      def digests_of(doc)
        text, *lists = doc.values_at("text", "suggested", "struck")
        { "settled" => seal(text), **%w[ suggested struck ].zip(lists.map { seal(it.join("\n")) }).to_h } if text.is_a?(String) && lists.all? { |list| list.is_a?(Array) && list.all?(String) }
      end

      # What says if rows may go in, and if they did: the digests of the text of the Doc; where each line is (`grid`: where its table, its row and its text begin, and where the table ends); and
      # whether nobody has a comment or a suggestion open on the Resumo, the names of its rows included (`clear`). Nothing when the agent left any of it out.
      def whole_of(doc, payload)
        digests, marks, open = digests_of(doc), *doc.values_at("marked", "resumo")
        return {} unless digests && marks.is_a?(Array) && doc["unplaced"].is_a?(Integer) && marks.all? { placed?(it) }
        return {} unless open.is_a?(Hash) && open["comments"].is_a?(Integer) && open["suggestions"].in?([ true, false ])

        { **digests, "grid" => marks.to_h { [ it["name"].to_s.delete_prefix(RANGE), it.values_at("table", "row", "start", "table_end") ] }.slice(*read_rows(payload).map(&:first)),
          "clear" => doc["unplaced"].zero? && [ open, *marks ].all? { it["comments"] == 0 && it["suggestions"] == false } }
      end

      def placed?(mark) = mark.is_a?(Hash) && mark["start"].is_a?(Integer) && %w[ table row table_end ].all? { mark.key?(it) && (mark[it].nil? || mark[it].is_a?(Integer)) }

      # `at` is "suggested", "text" or "out", and `whole` whether it is so in lines of its own, and not only inside a longer text. Of one that is suggested, `rests` has the digest of what is suggested
      # besides it, for each place it may be taken from: Google may join two that are side by side.
      def found_in(text, suggested, lines)
        one = bare(lines.join("\n"))
        all = bare(suggested)
        at = all.include?(one) ? "suggested" : (bare(text).include?(one) ? "text" : "out")
        { "at" => at, "whole" => (own_lines?(at == "suggested" ? suggested : text, lines) unless at == "out"),
          "rests" => (all.enum_for(:scan, /(?=#{Regexp.escape(one)})/).map { Regexp.last_match.begin(0) }.map { Approval.digest(all[0...it] + all[(it + one.size)..]) }.uniq if at == "suggested") }.compact
      end

      def own_lines?(text, lines) = [ AgentText::Cleaning.text(text).split("\n"), lines ].map { |each| each.map { bare(it) }.compact_blank }.then { |all, own| all.each_cons(own.size).include?(own) }

      # Each line of the Resumo by its key: the place of its text among those Brain left there and the one it has now, or why it is not Brain's to change. nil when
      # the agent said nothing of them. A comment nobody could place may be on any of them.
      def lines_of(doc, payload)
        marked = doc["marked"]
        return unless marked.is_a?(Array) && marked.all? { it.is_a?(Hash) && it["name"].is_a?(String) }

        read_rows(payload).to_h { |row| [ row[0], line_of(marked.select { it["name"] == "#{RANGE}#{row[0]}" }, *row, placed: doc["unplaced"] == 0) ] }
      end

      def line_of(marks, key, label, left, now, placed:)
        return "unmarked" if marks.empty?
        return "misplaced" if marks.many?

        text, whole, beside, comments, suggestions = marks.sole.values_at("text", "whole", "label", "comments", "suggestions")
        return UNREAD unless text.is_a?(String) && whole.in?([ true, false ]) && comments.is_a?(Integer) && suggestions.in?([ true, false ])
        return "misplaced" unless whole && (key == TITLE || seal(beside.to_s) == seal(label))
        return left.size if seal(text) == seal(now)

        found = left.index { seal(it) == seal(text) } or return "edited"
        if comments != 0 || suggestions then "remarked"
        else placed ? found : UNREAD
        end
      end

      # To the trash goes what Brain left, by its seal alone: a mark somebody took out is told by no text.
      def ranges_of(payload) = payload["act"] == MAKE ? Layout.new(payload).ranges : []

      # The one Doc it created, read back. An id a look read before is a Doc that was there.
      def made(file, payload, known)
        return failed(:unreadable) unless whole?(file)
        return failed(:not_new, id: file["id"]) if file["id"].in?([ payload["root"], payload["folder"], payload["doc"] ]) || known.([ file["id"] ]).any?
        return failed(:made_file, id: file["id"]) unless file["doc"]
        return failed(:other, id: file["id"]) unless Doors::Folder.same_name?(file["name"], payload["name"]) && file["parent"] == payload["folder"] && file["trashed"] == false

        done({ "written" => [ file["id"] ], "revision" => revision(file) }.compact)
      end

      def revision(doc) = (doc["revision"] if doc["revision"].is_a?(String) && doc["revision"].match?(REVISION))
  end
end
