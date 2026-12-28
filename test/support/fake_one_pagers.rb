# The one-pagers on the fake Drive (P6-06c): the agent does what the prompts of Doors::OnePager ask, on Docs that take the Docs API's own requests
# (FakeDocBody). `cuts` stops it `[turn, :before]` it does that turn's work, or `[turn, :after]` it did: `:create`, `:write` or `:trash`.
module FakeOnePagers
  include FakeDrive

  PAGE_TURNS = { "Olhe no Google Drive a pasta e os documentos" => :look, "Crie no Google Drive o Documento" => :create, "Ponha na lixeira do Google Drive o Documento" => :trash,
    "Escreva no Documento do Google" => :write }.freeze
  NEEDS = { look: %w[ get_file_metadata read_doc search_files ], create: %w[ create_file get_file_metadata read_doc search_files ],
    trash: %w[ get_file_metadata read_doc search_files trash_file ], write: %w[ get_file_metadata read_doc search_files update_doc ] }.freeze

  attr_accessor :cuts

  # A Doc somebody put there, with a text of theirs.
  def put_doc(name, parent:, text: "", **more) = put(name, parent:, body: FakeDocBody.new(text), "comments" => 0, "suggestions" => false, **more)

  def docs = drive.select { |_, it| it["body"] && !it["trashed"] }
  def page_turns = turns.filter_map { it[:turn] }

  private
    def answer_for(call)
      prompt = call.argv[2]
      turn = PAGE_TURNS.find { |words, _| prompt.start_with?(words) }&.last or return super

      asked = JSON.parse(prompt[/^\{.*\z/m])
      allowed = call.argv[call.argv.index("--allowedTools") + 1..].take_while { !it.start_with?("--") }.map { it.split("__").last }
      turns << { asked:, allowed:, turn: }
      raise "#{turn} has #{allowed}" unless allowed.sort == NEEDS.fetch(turn)
      return stopped if cuts == [ turn, :before ]

      document = send(:"#{turn}_page", asked, prompt)
      return stopped if cuts == [ turn, :after ]

      document = bends.call(document, asked) if bends
      out = mute && turn != :look ? "Pronto!" : JSON.generate(document)
      FakeHarnessMachine::Result.new(ok: true, out: JSON.generate({ type: "result", subtype: "success", session_id: SecureRandom.uuid, is_error: false, permission_denials: [], result: out }), code: 0, timed_out: false)
    end

    def look_page(asked, prompt)
      raise "the look must not write" unless prompt.include?("sem criar, escrever, mudar, mover, compartilhar nem apagar nada")

      folder = drive[asked["folder"]]
      found = paged(asked)
      ids = found | [ asked["doc"] ].compact.select { drive.key?(it) }
      { status: "ok", folder: folder && { id: asked["folder"], parent: folder["parent"], folder: !folder["body"], trashed: folder["trashed"] }, found: found.size, docs: ids.map { read_page(it) },
        gone: (asked["doc"] if asked["doc"] && !drive.key?(asked["doc"])) }
    end

    def paged(asked)
      number = asked["code"][/\d+/].to_i
      drive.select { |id, it| it["parent"] == asked["folder"] && !it["trashed"] && !(late && @made_page == id) && it["name"].match?(/one[\s_–—‑-]*pager/i) && it["name"].match?(/opp[\s_-]*0*#{number}(?!\d)/i) }.keys
    end

    def create_page(asked, prompt)
      raise "a Doc is asked for by its contentMimeType" unless prompt.include?("contentMimeType application/vnd.google-apps.document")
      return { status: "falhou", reason: "existe" } if prompt.include?("veja se já há") && paged(asked).any? { drive[it]["body"] }

      @made_page = put_doc(asked["name"], parent: asked["folder"])
      { status: "ok", file: read_page(@made_page).except(:text, :ranges, :comments, :suggestions, *(:revision unless prompt.include?("(revisionId) que read_doc devolveu"))) }
    end

    def write_page(asked, prompt)
      doc = drive.fetch(asked["doc"])
      return { status: "falhou", reason: "mudou" } if doc["body"].text != "\n" && prompt.include?("Se ele tiver qualquer texto, não escreva nada")
      raise "a write names the revision it read" unless prompt.include?("requiredRevisionId")

      doc["body"].apply(asked["requests"])
      { status: "ok", doc: asked["doc"] }
    end

    def trash_page(asked, prompt)
      doc = drive[asked["doc"]]
      as_left = doc && doc["name"] == asked["name"] && doc["parent"] == asked["folder"]
      return { status: "falhou", reason: "mudou" } if doc && !doc["trashed"] && !as_left && prompt.include?("se o nome for exatamente o name")
      return { status: "falhou", reason: "mudou" } if doc && !doc["trashed"] && read_page(asked["doc"])[:revision] != asked["revision"] && prompt.include?("revisionId for exatamente o revision")
      return { status: "falhou", reason: "mudou" } if doc && !doc["trashed"] && doc.values_at("comments", "suggestions") != [ 0, false ] && prompt.include?("não houver nenhum comentário nem sugestão")

      doc&.store("trashed", true)
      { status: "ok", trashed: asked["doc"] }
    end

    def read_page(id)
      item = drive.fetch(id)
      { id:, name: item["name"], parent: item["parent"], doc: item["body"].present?, trashed: item["trashed"], text: item["body"]&.text, ranges: item["body"]&.ranges, revision: item["body"] && "revisao-#{item["body"].object_id}-#{item["body"].revision}",
        comments: item["comments"], suggestions: item["suggestions"] }
    end
end

# The same, apart from the test, for one that has a Drive of its own (CatalogSamples).
class OnePagersApart < DriveApart
  include FakeOnePagers
end
