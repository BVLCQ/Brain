# The one-pagers on the fake Drive (P6-06c): the agent does what the prompts of Doors::OnePager ask, on Docs that take the Docs API's own requests
# (FakeDocBody). `cuts` stops it `[turn, :before]` it does that turn's work, or `[turn, :after]` it did: `:create`, `:write`, `:sync` or `:trash`.
module FakeOnePagers
  include FakeDrive

  PAGE_TURNS = { "Olhe no Google Drive a pasta e o one-pager" => :look_rows, "Olhe no Google Drive a pasta e as sugestões" => :look_suggestions, "Deixe no Documento do Google" => :suggest, "Faça no Documento do Google" => :sync,
    "Olhe no Google Drive a pasta e os documentos" => :look, "Crie no Google Drive o Documento" => :create, "Ponha na lixeira do Google Drive o Documento" => :trash,
    "Escreva no Documento do Google" => :write }.freeze
  NEEDS = { look_suggestions: %w[ get_file_metadata read_doc search_files ], suggest: %w[ get_file_metadata read_doc search_files update_doc ], look_rows: %w[ get_file_metadata read_doc search_files ], sync: %w[ get_file_metadata read_doc search_files update_doc ], look: %w[ get_file_metadata read_doc search_files ], create: %w[ create_file get_file_metadata read_doc search_files ],
    trash: %w[ get_file_metadata read_doc search_files trash_file ], write: %w[ get_file_metadata read_doc search_files update_doc ] }.freeze

  # `writes_straight` is an agent that leaves out the suggest mode it was told to use, and `refuses_to_suggest` a connector that has none.
  attr_accessor :cuts, :writes_straight, :refuses_to_suggest

  # A Doc somebody put there, with a text of theirs.
  def put_doc(name, parent:, text: "", **more) = put(name, parent:, body: FakeDocBody.new(text), "comments" => 0, "suggestions" => false, **more)

  # The Resumo as a Brain laid it out before it had these rows.
  module Older
    mattr_accessor :lacks, default: []
    def body = super.reject { it[0].in?(Older.lacks) }
  end

  def without_the_rows(*keys)
    OpportunityDrive::Summary.prepend Older
    Older.lacks = keys
    yield
  ensure
    Older.lacks = []
  end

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
      out = mute && !turn.in?(%i[ look look_rows look_suggestions ]) ? "Pronto!" : JSON.generate(document)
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

    # What the look at the Resumo adds, for the very one it was asked for: each marked place, and the comments that are at none of them nor elsewhere in the text.
    def look_rows_page(asked, prompt)
      look_page(asked, prompt).tap do |document|
        doc = document[:docs].find { it[:id] == asked["doc"] } or next
        item = drive[doc[:id]]
        doc[:marked] = item["body"].marked.select { it[:name].in?(asked["ranges"]) }.map { { comments: 0, suggestions: false, **it, **item.dig("marks", it[:name]).to_h } }
        # In another tab of the same Doc, which a look that is not asked for all of them leaves out.
        doc[:marked] += item["other_tab"].to_a.map { { name: it, text: "", whole: true, label: nil, start: 1, row: nil, table: nil, table_end: nil, comments: 0, suggestions: false } } if prompt.include?("em qualquer aba do documento")
        doc[:unplaced] = item["unplaced"].to_i
        next unless prompt.include?("sem os trechos que têm suggestedInsertionIds") && %w[ start row table table_end resumo ].all? { prompt.include?("#{it}, o") }
        doc.update(suggested: item["body"].suggested.dup, struck: item["body"].struck.dup, resumo: { comments: 0, suggestions: false, **item["resumo"].to_h })
      end
    end

    def sync_page(asked, prompt)
      raise "a write names the revision it was looked at" unless prompt.include?('writeControl {"requiredRevisionId": o revision') && (asked["requests"].flat_map(&:keys).uniq - %w[ insertTableRow insertText createNamedRange updateTextStyle ]).then { it.empty? || it == %w[ replaceNamedRangeContent ] }
      return { status: "falhou", reason: "mudou" } if read_page(asked["doc"])[:revision] != asked["revision"]

      drive.fetch(asked["doc"])["body"].apply(asked["requests"])
      { status: "ok", doc: asked["doc"] }
    end

    # What is only suggested is apart from the text, as this look asks.
    def look_suggestions_page(asked, prompt)
      raise "the look is told nothing of what it looks for" unless asked.keys.sort == %w[ code doc folder root ]
      raise "what is only suggested is no text" unless prompt.include?("sem os trechos que têm suggestedInsertionIds")

      look_page(asked, prompt).tap { |document| document[:docs].each { |doc| doc.update(suggested: drive[doc[:id]]["body"]&.suggested.dup, struck: drive[doc[:id]]["body"]&.struck.dup) } }
    end

    def suggest_page(asked, prompt)
      raise "a suggestion names its mode and its revision" unless prompt.include?('writeControl {"writeMode": "SUGGEST", "requiredRevisionId": o revision')
      return { status: "falhou", reason: "sem_sugestao" } if refuses_to_suggest
      return { status: "falhou", reason: "mudou" } if read_page(asked["doc"])[:revision] != asked["revision"]

      drive.fetch(asked["doc"])["body"].public_send(writes_straight ? :apply : :suggest, asked["requests"])
      { status: "ok", doc: asked["doc"] }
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
        comments: item["comments"], suggestions: item["suggestions"] || item["body"]&.suggested.present? }
    end
end

# The same, apart from the test, for one that has a Drive of its own (CatalogSamples).
class OnePagersApart < DriveApart
  include FakeOnePagers
end
