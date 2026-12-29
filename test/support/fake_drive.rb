# Google Drive and an agent that does with it what the prompts of Doors::Folder ask (P6-06a): no connector is ever called. `drive` is what is
# there (`{ id => { "name", "parent", "trashed" } }`, and `"file" => true` for what is no folder). It acts only with the tools it was allowed, and
# checks only what the prompt says to: a prompt that forgets one is a test that fails. `dies` stops it `:before` it does anything or `:after` it
# wrote; `mute` answers what Brain cannot read, once the work is done; `bends` changes its answer; `late` hides from its searches what it made.
module FakeDrive
  include ConnectedAgent

  ROOT = "pasta-das-oportunidades-demo"

  attr_accessor :dies, :mute, :bends, :late
  # How many names it changes, when it does not change all it was asked to.
  attr_accessor :half

  def drive = @drive ||= { ROOT => { "name" => "Oportunidades", "parent" => "meu-drive-demo", "trashed" => false } }
  # Somebody gives another name, on Drive, to the folder that has this code in its name.
  def named_by_somebody(name, code) = drive.values.find { it["name"].start_with?("#{code}:") }["name"] = name
  # What each run was handed, with the operations it was allowed.
  def turns = @turns ||= []

  # Pastas no Drive on, its door his, the root chosen, and Claude Code connected and answering for the fake Drive.
  def open_the_drive(root: ROOT)
    @harness_machine.install_program("claude-code")
    connect_agent
    acting_as(:owner) do
      Extension.turn_on("opportunity_drive", consent: %w[ opportunity_drive ]) unless Brain::Extensions.on?("opportunity_drive")
      drive_door.turn_on
      drive_door.set_root(root) if root
    end
    @harness_machine.answer = ->(call) { answer_for(call) }
  end

  def drive_door = DoorSetting.of([ "opportunity_drive" ]).sole

  # Puts something there by hand, and answers its id.
  def put(name, parent: ROOT, trashed: false, **more)
    id = "pasta#{@put = @put.to_i + 1}-no-drive-demo"
    drive[id] = { "name" => name, "parent" => parent, "trashed" => trashed, **more.stringify_keys }
    id
  end

  def folders = drive.except(ROOT).reject { |_, it| it["trashed"] || it["file"] }

  # Auto-sync's step of the folders, as a round runs it: with the run in the journal, at work, and its lock held. Answers how it ended: the state
  # of the step, and its words.
  def round
    @round = Run.create!(kind: "auto_sync", status: "rodando", presence: "owner", actor_kind: "owner")
    @round.steps.create!(key: "folders", label: "Pastas no Drive", position: 0, state: "rodando")
    Run::Lock.hold(@round) { acting_as(:system) { [ "done", AutoSync::Steps.folders(@round) ] } }
  rescue Run::Skipped, Run::Warning, Run::Ask, Run::Failure => ended
    [ ended.class.name.demodulize.underscore, ended.message ]
  ensure
    @round&.reload&.then { it.update!(status: "concluido") if it.running? }
  end

  private
    def answer_for(call)
      prompt = call.argv[2]
      asked = JSON.parse(prompt[/^\{.*\z/m])
      allowed = call.argv[call.argv.index("--allowedTools") + 1..].take_while { !it.start_with?("--") }.map { it.split("__").last }
      turns << { asked:, allowed: }
      raise "a turn reads what it writes over" unless (%w[ get_file_metadata search_files ] - allowed).empty?
      return stopped if dies == :before && asked.key?("act")

      document = asked.key?("act") ? act_on(asked, allowed, prompt) : look_at(asked, prompt)
      return stopped if dies == :after && asked.key?("act")

      document = bends.call(document, asked) if bends
      out = mute && asked.key?("act") ? "Pronto!" : JSON.generate(document)
      FakeHarnessMachine::Result.new(ok: true, out: JSON.generate({ type: "result", subtype: "success", session_id: SecureRandom.uuid, is_error: false, permission_denials: [], result: out }), code: 0, timed_out: false)
    end

    def stopped = FakeHarnessMachine::Result.new(ok: false, out: "", code: nil, timed_out: true)

    def look_at(asked, prompt)
      raise "the look must not write" unless prompt.include?("sem criar, mudar, mover, compartilhar nem apagar nada")

      root = drive[asked["root"]]
      found = coded(asked)
      ids = found | [ asked["folder"] ].compact.select { drive.key?(it) }
      { status: "ok", root: root ? { id: asked["root"], folder: !root["file"], trashed: root["trashed"] } : nil, found: found.size,
        folders: ids.map { |id| read(id).merge(items: count_in(id)) }, gone: (asked["folder"] if asked["folder"] && !drive.key?(asked["folder"])), **inside_of(asked, prompt) }
    end

    # What the look of a closing adds: all that is inside the folder, or the one-pager whose name is to change, when its words ask for it.
    def inside_of(asked, prompt)
      if prompt.include?('"found_inside"')
        inside = below(asked["folder"])
        raise "no more than fifty are listed" unless prompt.include?("Se passar de 50")
        { found_inside: inside.size, inside: inside.size > 50 ? [] : inside.map { |id| read(id).slice(:id, :name, :parent).merge(folder: folder?(id), modified: (modified(id) unless folder?(id)), items: (count_in(id) if folder?(id) && prompt.include?("contado com search_files"))) } }
      elsif prompt.include?('ponha no documento "doc"') then { doc: (read(asked["doc"]) if drive.key?(asked["doc"])) }
      else {}
      end
    end

    def count_in(id) = drive.count { |_, it| it["parent"] == id && !it["trashed"] }

    # Everything under it that is out of the trash, at every level, the last one put there first.
    def below(folder) = drive.select { |_, it| it["parent"] == folder && !it["trashed"] }.keys.reverse.flat_map { [ it, *below(it) ] }
    def folder?(id) = drive[id].values_at("file", "body").none?
    def modified(id) = drive[id]["modified"] || "2026-12-01T10:00:00.000Z"

    # Direct children of the root, out of the trash, with the code in the name, as a search finds them.
    def coded(asked)
      number = asked["code"][/\d+/].to_i
      drive.select { |id, it| it["parent"] == asked["root"] && !it["trashed"] && !it["file"] && !(late && @made == id) && it["name"].match?(/\A\s*(\[done\]\s*)?opp\s*-\s*0*#{number}(?!\d)/i) }.keys
    end

    def act_on(asked, allowed, prompt)
      if asked["act"] == "make"
        raise "create_file is not allowed" unless allowed.include?("create_file")
        # The connector's own schema: `mimeType` is deprecated there, and without a type it makes a file.
        raise "a folder is asked for by its contentMimeType" unless prompt.include?("contentMimeType application/vnd.google-apps.folder")
        return { status: "falhou", reason: "existe" } if prompt.include?("veja se já há") && coded(asked).any?

        @made = put(asked["name"], parent: asked["root"])
        { status: "ok", folder: read(@made) }
      elsif asked["act"].in?(%w[ close done reopen ]) then close_on(asked, allowed, prompt)
      elsif asked["act"] == "rename" then rename_on(asked, allowed, prompt)
      else
        raise "trash_file is not allowed" unless allowed.include?("trash_file")

        folder = drive[asked["folder"]]
        as_left = folder && folder["name"] == asked["name"] && folder["parent"] == asked["root"] && drive.none? { |_, it| it["parent"] == asked["folder"] && !it["trashed"] }
        return { status: "falhou", reason: "mudou" } if folder && !folder["trashed"] && !as_left && prompt.include?("se não houver nada dentro")

        folder&.store("trashed", true)
        { status: "ok", trashed: asked["folder"] }
      end
    end

    # The closing: the whole folder to the trash while it is as he read it, or the mark in the names.
    def close_on(asked, allowed, prompt)
      if asked["act"] == "close"
        raise "it has #{allowed}" unless allowed.sort == %w[ get_file_metadata search_files trash_file ]

        folder, inside = drive[asked["folder"]], below(asked["folder"]).to_h { [ it, (modified(it) unless folder?(it)) ] }
        return { status: "falhou", reason: "mudou" } if folder && !folder["trashed"] && prompt.include?("nem um a mais nem um a menos") && (inside != asked["inside"] || folder["parent"] != asked["root"])

        folder&.store("trashed", true)
        { status: "ok", trashed: asked["folder"] }
      else
        raise "it has #{allowed}" unless allowed.sort == %w[ get_file_metadata search_files update_file ]

        turned = asked["things"].select { |id| drive[id]["name"].start_with?("[Done] ") != (asked["act"] == "done") }
        turned = turned.first(half) if half
        turned.each { |id| drive[id]["name"] = asked["act"] == "done" ? "[Done] #{drive[id]["name"]}" : drive[id]["name"].delete_prefix("[Done] ") }
        { status: "ok", renamed: turned }
      end
    end

    # The names it was given, over the ones it was told are there: none when one is another, or when Drive refuses (`"locked"`), and with the mark of a closed one kept.
    def rename_on(asked, allowed, prompt)
      raise "it has #{allowed}" unless allowed.sort == %w[ get_file_metadata search_files update_file ]
      raise "it may send more than a name" unless prompt.include?("Mande só fileId e title. Nunca mande outra pasta (parentId)")

      mark = /\A\s*\[done\]\s*/i
      now = asked["things"].to_h { [ it["id"], drive[it["id"]]["name"].sub(mark, "") ] }
      return { status: "falhou", reason: "mudou" } if prompt.include?("nem was nem name") && asked["things"].any? { now[it["id"]] != it["was"] && now[it["id"]] != it["name"] }
      return { status: "falhou", reason: "recusado" } if prompt.include?("canEdit for false") && asked["things"].any? { drive[it["id"]]["locked"] }

      turned = asked["things"].select { now[it["id"]] == it["was"] }
      turned = turned.first(half) if half
      turned.each { drive[it["id"]]["name"] = "#{"[Done] " if prompt.include?("só se o nome que você leu já começava") && drive[it["id"]]["name"].match?(mark)}#{it["name"]}" }
      { status: "ok", renamed: turned.pluck("id") }
    end

    def read(id) = { id:, **drive.fetch(id).slice("name", "parent", "trashed").symbolize_keys, folder: !drive[id]["file"] }
end

# The same, apart from the test, for one that has a Drive of its own (CatalogSamples).
class DriveApart < SimpleDelegator
  include FakeDrive

  def initialize(test, machine)
    super(test)
    @harness_machine = machine
  end

  def acting_as(_who) = yield
end
