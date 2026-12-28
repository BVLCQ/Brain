# A copy of one document of an opportunity's, in the `Fontes` subfolder of its folder on the owner's Google Drive, made or put in the trash by his agent
# (J-05, spec/06 §7): what a door hands over, the tools each turn needs, and what the agent's answer says. The payload is what he approves:
#
#   { "kind" => KIND, "act" => "copy" | "trash", "agent" => …, "root" => the folder he gave, "folder" => the opportunity's, "code" => "OPP-0001",
#     "original" => "SRC-0042", "title" => its file's name, "name" => "SRC-0042 — …", "type" => its MIME type, "text" => all of it, "shelf" => the id of the
#     `Fontes` Brain knows, "file" => of the copy it knows, "unsure" => true, "restored" and "imported" => as a folder's say; and, to the trash, "seal" =>
#     the digest of the text Brain left in it, in place of the type and the text }
#
# Only documents go up, and of those only the ones that are text: what goes through his connector passes through the agent, which writes text and no
# other file (P0-07). `Document` says which may go. Nothing is cut or converted.
#
# It takes turns under one yes. `LOOK` only reads. `SHELF` creates the empty `Fontes`, when there is none. `KIND` creates the one file, or puts one in the
# trash. A file in `Fontes` whose name begins with the document's code, or is its file's own name, is its copy, whoever put it there: Brain makes no other.
#
# What comes back is kept as ids, digests and answers to Brain's questions, never a name or a text.
module Doors::Copy
  KIND, SHELF, LOOK = "source_copy", "source_copy_shelf", "source_copy_look"
  COPY, TRASH = "copy", "trash"
  READS = %w[ get_file_metadata search_files download_file_content ].freeze
  CREATES, TRASHES = "create_file", "trash_file"
  FINDS = %w[ get_file_metadata search_files ].freeze
  # What each kind of turn needs in the door's list, by operation, with the look after it, which reads the copy back.
  KINDS = { KIND => [ *READS, CREATES, TRASHES ], SHELF => [ *READS, CREATES ], LOOK => READS }.freeze

  # The subfolder's name (J-05), and the MIME types of the files that go up, by their extension.
  SHELF_NAME = "Fontes"
  TYPES = { ".txt" => "text/plain", ".md" => "text/markdown", ".markdown" => "text/markdown", ".csv" => "text/csv" }.freeze

  PLACE = %w[ kind act agent root folder code original title name shelf file ].freeze
  # What may make it a second one, said before his yes, as a folder's.
  WARNINGS = %w[ restored imported ].freeze
  FIELDS = { COPY => [ *PLACE, "type", "text", "unsure", *WARNINGS ], TRASH => [ *PLACE, "seal" ] }.freeze
  ORIGINAL = /\ASRC-\d+\z/
  ITEMS_MAX = 50

  # Where the copy is, by a look: `there` (with its `id`), `many`, `moved` or `none`, and `many_shelves` or `shelf_moved` when it is `Fontes` that Brain
  # cannot tell; the id of `Fontes`; and the digest of what is in the copy (`seal`), nil when nobody could read it whole.
  Place = Data.define(:state, :id, :shelf, :seal) do
    def initialize(state:, id: nil, shelf: nil, seal: nil) = super

    def there? = state == "there"
  end

  class << self
    def kind?(kind) = KINDS.key?(kind)
    def sheet(payload) = Sheet.new(payload)

    # Whether Brain can hand this over: one act on one copy, in the opportunity's folder, and nothing else.
    def shaped?(payload)
      return false unless FIELDS.key?(payload["act"]) && (payload.keys - FIELDS[payload["act"]]).empty? && payload.values_at("root", "folder").all? { id?(it) }
      return false unless payload["code"].to_s.match?(Doors::Folder::CODE) && payload["original"].to_s.match?(ORIGINAL)
      return false unless line?(payload["title"]) && line?(payload["name"]) && payload["name"].length <= Doors::Folder::NAME_MAX && payload["name"].start_with?("#{payload["original"]} — ")

      ids = payload.values_at("root", "folder", "shelf", "file").compact
      return false unless ids.all? { id?(it) } && ids.uniq.size == ids.size
      return payload.values_at("shelf", "file").all? && payload["seal"].to_s.match?(/\A\h{64}\z/) if payload["act"] == TRASH

      return false unless payload.values_at(*WARNINGS).compact.all? { it.is_a?(String) && it.match?(Doors::Folder::MOMENT) } && payload["unsure"].in?([ nil, true ])
      payload["type"].in?(TYPES.values) && payload["text"].is_a?(String) && Document.plain?(payload["text"])
    end

    # The tools of the door's list this turn needs, and no other: one that creates is not given the one that trashes, and only a look reads what is in a file.
    def tools(listed, payload, kind: KIND)
      needed = case kind
      when LOOK then READS
      when SHELF then [ *FINDS, CREATES ]
      else [ *FINDS, payload["act"] == COPY ? CREATES : TRASHES ]
      end
      listed.select { it.to_s.split("__").last.in?(needed) }
    end

    # What the agent is handed: to look, where and for which document; to create, that, the name and the text; to put in the trash, the one file.
    def handed(payload, kind: KIND)
      case kind
      when LOOK then payload.slice("root", "folder", "original", "title", "shelf", "file")
      when SHELF then payload.slice("folder").merge("name" => SHELF_NAME)
      else payload.slice("act", "shelf", "original", "title", "name", *(payload["act"] == COPY ? %w[ type text ] : %w[ file size ]))
      end
    end

    # The words an agent is given for a turn.
    def prompt(payload, kind:) = kind == KIND ? "#{KIND}.#{payload["act"]}" : kind

    # The digest of a text, whatever its line ends and those at its end: what a file is read back with is not always what it was written with.
    def seal(text) = Approval.digest(text.gsub(/\r\n?/, "\n").sub(/\n+\z/, ""))

    # The attempt's fields for an answer, `document` being nil when it cannot be read. `known` says which of some ids a look of the door read already.
    def judge(document, payload, kind: KIND, known: ->(_ids) { [] })
      if kind == LOOK then looked(document, payload)
      elsif document.nil? then failed(:unreadable)
      elsif document["status"] != "ok" then failed(document["reason"].in?(%w[ existe mudou ]) ? document["reason"] : :stopped)
      elsif kind == SHELF then made(document["file"], payload, known, name: SHELF_NAME, parent: payload["folder"], folder: true)
      elsif payload["act"] == COPY then made(document["file"], payload, known, name: payload["name"], parent: payload["shelf"], folder: false)
      else document["trashed"] == payload["file"] ? done({ "trashed" => payload["file"] }) : failed(:beyond)
      end
    end

    def failed(reason, report: {}, read_back: {}, **values)
      { status: "falhou", message: I18n.t(reason, scope: "doors.copy.failures", **values), report:, read_back: }
    end

    # The copy Brain knew (`file`) that is somewhere else, or lost its name, is his now: it is `moved`, not gone. So is a `Fontes` (`shelf`).
    def place(report, shelf:, file:)
      shelves = report["shelves"].select { it["here"] && it["named"] && !it["trashed"] }
      return Place.new(state: "many_shelves") if shelves.many?
      return Place.new(state: "shelf_moved", shelf:) if shelves.none? && report["shelves"].any? { it["id"] == shelf && !it["trashed"] }

      shelf = shelves.first&.fetch("id")
      copies = report["files"].select { shelf && it["shelf"] == shelf && it["coded"] && !it["trashed"] }
      return Place.new(state: "many", shelf:) if copies.many?
      return Place.new(state: "there", shelf:, **copies.sole.slice("id", "seal").symbolize_keys) if copies.any?

      report["files"].any? { it["id"] == file && !it["trashed"] } ? Place.new(state: "moved", shelf:, id: file) : Place.new(state: "none", shelf:)
    end

    # Why a copy to put in the trash stays, by a look, or nil: `gone` is there no more, and the others are his now.
    def staying(report, payload)
      file = report["files"].find { it["id"] == payload["file"] }
      if file.nil? || file["trashed"] then :gone
      elsif file["shelf"] != payload["shelf"] || report["shelves"].none? { it["id"] == file["shelf"] && it["here"] } then :moved
      elsif !file["same_name"] then :renamed
      elsif file["seal"].nil? then :unread
      elsif file["seal"] != payload["seal"] then :edited
      end
    end

    private
      def id?(value) = value.is_a?(String) && value.match?(Doors::Attempt::DOC_ID)
      def line?(value) = value.is_a?(String) && value.present? && value == AgentText::Cleaning.line(value)
      def done(report, read_back: { "same" => true }) = { status: "ok", message: nil, report: { "status" => "ok", **report }, read_back: }

      # Nothing is known from a look that did not find the folder in the root, that counted more than it listed, or that left out what it was asked for.
      def looked(document, payload)
        folder, shelves, files = document&.values_at("folder", "shelves", "files")
        return failed(:look_unreadable) unless document && document["status"] == "ok" && folder.is_a?(Hash) && [ shelves, files ].all? { listed?(it) } && document.values_at("found_shelves", "found_files").all?(Integer)
        return failed(:no_folder) unless folder["id"] == payload["folder"] && folder["parent"] == payload["root"] && folder["folder"] == true && folder["trashed"] == false

        # A file called Fontes is no folder, and a folder with the document's name is no copy. The very ones it was asked for are what they were, or nothing is known.
        gone = Array(document["gone"])
        unsaid = { "shelf" => shelves.select { it["folder"] }, "file" => files.reject { it["folder"] } }.any? { |key, list| payload[key] && list.pluck("id").exclude?(payload[key]) && gone.exclude?(payload[key]) }
        return failed(:unsaid) if unsaid || document["found_shelves"] > shelves.count { shelf?(it, payload) } || document["found_files"] > files.count { coded?(it["name"], payload) && !it["trashed"] }

        done({ "shelves" => shelves.select { it["folder"] }.map { { "id" => it["id"], "here" => it["parent"] == payload["folder"], "named" => shelf_name?(it["name"]), "trashed" => it["trashed"] } },
          "files" => files.reject { it["folder"] }.map { answered(it, payload) } }, read_back: {})
      end

      def listed?(list) = list.is_a?(Array) && list.size <= ITEMS_MAX && list.all? { whole?(it) } && list.pluck("id").uniq.size == list.size

      def whole?(item)
        item.is_a?(Hash) && id?(item["id"]) && item["name"].is_a?(String) && item.key?("parent") && (item["parent"].nil? || item["parent"].is_a?(String)) && item["trashed"].in?([ true, false ]) && item["folder"].in?([ true, false ])
      end

      def shelf?(item, payload) = shelf_name?(item["name"]) && item["parent"] == payload["folder"] && !item["trashed"]
      # A Mac writes an accent apart from its letter, and what comes back may have them as one.
      def same_name?(one, other) = one.unicode_normalize(:nfc) == other.unicode_normalize(:nfc)
      def shelf_name?(name) = AgentText::Cleaning.line(name).casecmp?(SHELF_NAME)

      # Whether a file's name is of this document's copy: it begins with its code, however it is written, or is its own.
      def coded?(name, payload)
        AgentText::Cleaning.line(name).unicode_normalize(:nfc).casecmp?(payload["title"].unicode_normalize(:nfc)) || name.match?(/\A\s*SRC[\W_]{0,3}0*#{payload["original"][/\d+/].to_i}(?!\d)/i)
      end

      # A file as the agent read it, in answers and not in words. A text of another size than Drive says of the file is no reading of it.
      def answered(file, payload)
        text, size = file["text"], Integer(file["size"].to_s, exception: false)
        read = text.is_a?(String) && size == text.bytesize

        { "id" => file["id"], "shelf" => (file["parent"] if id?(file["parent"])), "trashed" => file["trashed"], "coded" => coded?(file["name"], payload), "same_name" => same_name?(file["name"], payload["name"]),
          "size" => size, "seal" => (seal(text) if read) }
      end

      # The one thing it created, read back. An id a look read before is of something that was there.
      def made(file, payload, known, name:, parent:, folder:)
        return failed(:unreadable) unless whole?(file)
        return failed(:not_new, id: file["id"]) if file["id"].in?(payload.values_at("root", "folder", "shelf", "file")) || known.([ file["id"] ]).any?
        return failed(:other, id: file["id"]) unless same_name?(file["name"], name) && file["parent"] == parent && file["folder"] == folder && file["trashed"] == false

        done({ "written" => [ file["id"] ] })
      end
  end
end
