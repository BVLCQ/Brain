# One opportunity's folder on the owner's Google Drive, made or put in the trash by his agent (J-05, spec/06 §7): what a door hands
# over, the tools each turn needs, and what the agent's answer says. The payload is what he approves:
#
#   { "kind" => KIND, "act" => "make" | "trash", "agent" => …, "root" => the id of the folder he gave, "code" => "OPP-0001",
#     "name" => "OPP-0001: …", "folder" => the id of the one Brain knows, if any, "unsure" => true,
#     "elsewhere" => the id of the one Brain made in the root of before, if any, "restored" and "imported" => when this Brain came back from
#     a copy, or from Brain 2, after it last knew of a folder, "round" => the round of Auto-sync that asks for it, under his standing yes }
#
# `unsure` says that an earlier send asked for this folder and nothing tells whether it was made. He reads it, and the other three, before his
# yes. The agent is handed none of them.
#
# A turn looks (`LOOK`: it only reads) or acts (`KIND`: one creation, or one folder to the trash). A folder in the root whose name begins
# with the opportunity's code is its folder, whoever made it, so Brain makes no other. It puts in the trash only one it recorded as it
# made it (`written`, in the report of that turn), as it left it, and with nothing inside.
#
# The same folder is closed once its opportunity ended, each time with his yes to that one (J-08, Doors::Folder::Closing): the acts LIST, CLOSE, DONE and REOPEN.
#
# After its title changed, the folder and its one-pager take the new name at one press of his, and with his yes over a name somebody else gave (J-08, Doors::Folder::Renaming): the act RENAME.
#
# What comes back is kept as ids and answers to Brain's questions, never a title: his folders' names are not Brain's to keep. The two exceptions are what
# a LIST finds, the folder's name and what is inside, and the name somebody gave to what a RENAME was to change: he has to read them before he says yes.
module Doors::Folder
  # `NAME` is the turn that changes a name Brain gave, which has no yes of its own (J-08, Doors::AgentRun.interactive).
  KIND, LOOK, NAME = "drive_folder", "drive_folder_look", "drive_folder_name"
  MAKE, TRASH = "make", "trash"
  # What only an interactive run does, to a folder whose opportunity ended: say what is inside, put it all in the trash, and put [Done] before the name or take it off.
  LIST, CLOSE, DONE, REOPEN = "list", "close", "done", "reopen"
  RENAME = "rename"
  READS = %w[ get_file_metadata search_files ].freeze
  WRITES = { MAKE => "create_file", TRASH => "trash_file", CLOSE => "trash_file", DONE => "update_file", REOPEN => "update_file", RENAME => "update_file" }.freeze
  # What each kind of turn needs in the door's list, by operation.
  KINDS = { KIND => READS + WRITES.values.uniq, LOOK => READS, NAME => [ *READS, WRITES[RENAME] ] }.freeze

  FIELDS = %w[ kind act agent root code name folder unsure elsewhere restored imported round ].freeze
  # What may make a new folder a second one, said before his yes.
  WARNINGS = %w[ elsewhere restored imported ].freeze
  CODE = /\A[A-Z]+-\d+\z/
  NAME_MAX = 200
  # A day and its hour, as Backup::Restore and Brain2::Import say them.
  MOMENT = %r{\A\d{2}/\d{2}/\d{4} \d{2}:\d{2}\z}
  # More folders with one code than this are no answer Brain reads.
  FOLDERS_MAX = 50

  # Where the opportunity's folder is, by a look: `there` (with its `id`), `many`, `moved` or `none`.
  Place = Data.define(:state, :id)

  class << self
    def kind?(kind) = KINDS.key?(kind)
    def sheet(payload)
      if payload["kind"] == StandingYes::KIND then StandingYes::Sheet.new(payload)
      elsif Closing.act?(payload["act"]) then Closing::Sheet.new(payload)
      else Renaming.act?(payload["act"]) ? Renaming::Sheet.new(payload) : Sheet.new(payload)
      end
    end

    # What the folder is called: one line, with nothing in it that nobody sees. nil for a title with nothing to see.
    def name_for(code, title) = AgentText::Cleaning.line(title).presence&.then { "#{code}: #{it}".truncate(NAME_MAX) }

    # Whether Brain can hand this over: one act on one folder, in the root, by its code and name, and nothing else.
    def shaped?(payload)
      return Closing.shaped?(payload) if Closing.act?(payload["act"])
      return Renaming.shaped?(payload) if Renaming.act?(payload["act"])

      root, code, name, folder = payload.values_at("root", "code", "name", "folder")
      return false unless (payload.keys - FIELDS).empty? && payload["act"].in?([ MAKE, TRASH ]) && [ root, code, name ].all?(String)
      return false unless id?(root) && code.match?(CODE) && name.start_with?("#{code}: ") && name.length <= NAME_MAX && name == AgentText::Cleaning.line(name)
      return false unless payload.key?("folder") ? id?(folder) && folder != root : payload["act"] == MAKE

      return false unless payload["act"] == MAKE || (payload.keys & WARNINGS).empty?
      return false unless !payload.key?("round") || (payload["round"].to_s.match?(Question::RUN) && payload["act"] == MAKE && (payload.keys & [ "folder", "unsure", *WARNINGS ]).empty?)
      return false unless !payload.key?("elsewhere") || (id?(payload["elsewhere"]) && payload["elsewhere"] != root)
      return false unless payload.values_at("restored", "imported").compact.all? { it.is_a?(String) && it.match?(MOMENT) }

      !payload.key?("unsure") || (payload["unsure"] == true && payload["act"] == MAKE)
    end

    # The tools of the door's list this turn needs, and no other: one that makes a folder is not given the one that trashes.
    def tools(listed, payload, kind: KIND)
      needed = kind == LOOK ? READS : [ *READS, WRITES.fetch(payload["act"]) ]
      listed.select { it.to_s.split("__").last.in?(needed) }
    end

    # What the agent is handed: to look, where and for which code; to act, that and the name.
    def handed(payload, kind: KIND)
      return Closing.handed(payload, look: kind == LOOK) if Closing.act?(payload["act"])
      return Renaming.handed(payload, look: kind == LOOK) if Renaming.act?(payload["act"])

      payload.slice("root", "code", "folder", *(%w[ act name ] unless kind == LOOK))
    end

    # The words an agent is given for a turn, and what a look says besides, for a folder that is to be closed or renamed.
    def prompt(payload, kind:) = kind == LOOK ? kind : "#{KIND}.#{payload["act"]}"
    def also(payload)
      asks = if Closing.act?(payload["act"]) then Closing.asks(payload)
      elsif Renaming.act?(payload["act"]) then Renaming.asks(payload)
      end
      asks ? "\n\n#{I18n.t(asks, scope: "doors.folder.closing.also", max: Closing::INSIDE_MAX)}" : ""
    end

    # What a look adds to its report for the act it is of, or a word for why nothing is known.
    def more_of(document, payload, folders)
      if Closing.act?(payload["act"]) then Closing.read(document, payload, folders)
      else Renaming.act?(payload["act"]) ? Renaming.read(document, payload, folders) : {}
      end
    end

    # Whether two names are one: a Mac writes an accent apart from its letter, and what comes back may have them as one.
    def same_name?(one, other) = one.unicode_normalize(:nfc) == other.unicode_normalize(:nfc)
    def id?(value) = value.is_a?(String) && value.match?(Doors::Attempt::DOC_ID)

    # The attempt's fields for an answer, `document` being nil when it cannot be read. `known` says which of some ids a look of the door
    # read already: none of them is a new folder.
    def judge(document, payload, kind: KIND, known: ->(_ids) { [] })
      if kind == LOOK then looked(document, payload)
      elsif document.nil? then failed(:unreadable)
      elsif document["status"] != "ok" then failed(document["reason"].in?(%w[ existe mudou recusado ]) ? document["reason"] : :stopped)
      elsif payload["act"] == MAKE then made(document["folder"], payload, known)
      elsif payload["act"].in?([ DONE, REOPEN ]) then renamed(document["renamed"], payload["things"])
      elsif payload["act"] == RENAME then renamed(document["renamed"], payload["things"].pluck("id"))
      else trashed(document["trashed"], payload)
      end
    end

    def failed(reason, report: {}, read_back: {}, **values)
      { status: "falhou", message: I18n.t(reason, scope: "doors.folder.failures", **values), report:, read_back: }
    end

    # The folder Brain knew (`id`) that is somewhere else, or has lost the code, is his now: it is `moved`, not gone.
    def place(report, id)
      there = report["folders"].select { it["here"] && it["coded"] && !it["trashed"] }
      return Place.new("many", nil) if there.many?
      return Place.new("there", there.sole["id"]) if there.any?

      report["folders"].any? { it["id"] == id && !it["trashed"] } ? Place.new("moved", id) : Place.new("none", nil)
    end

    # Why a folder to put in the trash stays, by a look, or nil: `gone` is there no more, and the others are his now.
    def staying(report, id)
      folder = report["folders"].find { it["id"] == id }
      if folder.nil? || folder["trashed"] then :gone
      elsif !folder["here"] then :moved
      elsif !folder["same"] then :renamed
      elsif folder["items"].nil? then :uncounted
      elsif folder["items"].positive? then :filled
      end
    end

    private
      # Nothing is known from a look that did not find the root, that counted more folders than it listed, or that left out the one it
      # was asked for.
      def looked(document, payload)
        root, folders = document&.dig("root"), folders_in(document&.dig("folders"), payload)
        return failed(:look_unreadable) unless document && document["status"] == "ok" && folders && root.is_a?(Hash) && document["found"].is_a?(Integer)
        # A file with the code in its name is nobody's folder. The very one it was asked for is one, or nothing is known.
        files, folders = folders.partition { !it["folder"] }
        return failed(:not_folder) if files.any? { it["id"] == payload["folder"] }
        return failed(:no_root) unless root["id"] == payload["root"] && root["folder"] == true && root["trashed"] == false

        listed = document["folders"].count { it["id"] != payload["folder"] || coded?(it["name"], payload["code"]) && it["parent"] == payload["root"] && !it["trashed"] }
        unsaid = payload["folder"] && folders.pluck("id").exclude?(payload["folder"]) && document["gone"] != payload["folder"]
        return failed(:unsaid) if unsaid || document["found"] > listed

        more = more_of(document, payload, folders)
        more.is_a?(Symbol) ? failed(more, max: Closing::INSIDE_MAX) : { status: "ok", message: nil, report: { "status" => "ok", "folders" => folders, **more }, read_back: {} }
      end

      # Each folder as the agent read it, in answers and not in words; nil when one of them says less than it was asked, or two are one.
      def folders_in(list, payload)
        return unless list.is_a?(Array) && list.size <= FOLDERS_MAX && list.all? { whole?(it) } && list.pluck("id").uniq.size == list.size

        list.map do |folder|
          { "id" => folder["id"], "folder" => folder["folder"], "here" => folder["parent"] == payload["root"], "trashed" => folder["trashed"], "coded" => coded?(folder["name"], payload["code"]),
            "same" => same_name?(folder["name"], payload["name"].to_s), "done" => Closing.marked?(folder["name"]), "items" => (folder["items"] if folder["items"].is_a?(Integer) && folder["items"] >= 0) }
        end
      end

      def whole?(folder)
        folder.is_a?(Hash) && id?(folder["id"]) && folder["name"].is_a?(String) && folder.key?("parent") && (folder["parent"].nil? || folder["parent"].is_a?(String)) && folder["trashed"].in?([ true, false ]) && folder["folder"].in?([ true, false ])
      end

      # Whether a folder's name begins with this code, however it is written: `OPP-1`, `opp-0001`, and one already closed.
      def coded?(name, code)
        prefix, number = code.split("-")
        name.to_s.match?(/\A\s*(?:\[done\]\s*)?#{prefix}\s*-\s*0*#{number.to_i}(?!\d)/i)
      end

      # The one folder it made, read back. An id a look read before is a folder that was there.
      def made(folder, payload, known)
        return failed(:unreadable) unless whole?(folder)
        return failed(:not_new, id: folder["id"]) if folder["id"].in?([ payload["root"], payload["folder"] ]) || known.([ folder["id"] ]).any?
        return failed(:made_file, id: folder["id"]) unless folder["folder"]
        return failed(:other, id: folder["id"]) unless same_name?(folder["name"], payload["name"]) && folder["parent"] == payload["root"] && folder["trashed"] == false

        { status: "ok", message: nil, report: { "status" => "ok", "written" => [ folder["id"] ] }, read_back: { "same" => true } }
      end

      # Which names changed is for the look after to say: here, that the agent went no further than it was asked.
      def renamed(ids, things)
        ids.is_a?(Array) && (ids - things).empty? ? { status: "ok", message: nil, report: { "status" => "ok", "renamed" => ids }, read_back: { "same" => true } } : failed(:beyond_names)
      end

      def trashed(id, payload)
        id == payload["folder"] ? { status: "ok", message: nil, report: { "status" => "ok", "trashed" => id }, read_back: { "same" => true } } : failed(:beyond)
      end
  end
end
