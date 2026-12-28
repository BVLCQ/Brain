# The Fontes of an opportunity's folder on the fake Drive (P6-06e): the agent does what the prompts of Doors::Copy ask, on files with a text. `writes`
# changes the text it puts in a file, as an agent that writes half of it; `cuts` stops it `[turn, :before]` or `[turn, :after]`: `:look_copies`, `:shelve`,
# `:copy` or `:bin`.
module FakeCopies
  include FakeOnePagers

  COPY_TURNS = { "Olhe no Google Drive a pasta e a subpasta" => :look_copies, "Crie no Google Drive a subpasta" => :shelve, "Crie no Google Drive o arquivo de texto" => :copy, "Ponha na lixeira do Google Drive o arquivo" => :bin }.freeze
  COPY_READS = %w[ download_file_content get_file_metadata search_files ].freeze
  COPY_NEEDS = { look_copies: COPY_READS, shelve: %w[ get_file_metadata search_files create_file ], copy: %w[ get_file_metadata search_files create_file ], bin: %w[ get_file_metadata search_files trash_file ] }.freeze

  attr_accessor :writes

  def put_file(name, parent:, text: "", **more) = put(name, parent:, file: true, "text" => text, **more)
  def files = drive.select { |_, it| it["file"] && !it["trashed"] }
  def shelves = drive.select { |_, it| it["name"] == "Fontes" && !it["trashed"] }

  private
    def answer_for(call)
      prompt = call.argv[2]
      turn = COPY_TURNS.find { |words, _| prompt.start_with?(words) }&.last or return super

      asked = JSON.parse(prompt[/^\{.*\z/m])
      allowed = call.argv[call.argv.index("--allowedTools") + 1..].take_while { !it.start_with?("--") }.map { it.split("__").last }
      turns << { asked:, allowed:, turn: }
      raise "#{turn} has #{allowed}" unless allowed.sort == COPY_NEEDS.fetch(turn).sort
      return stopped if cuts == [ turn, :before ]

      document = send(:"#{turn}_turn", asked, prompt)
      return stopped if cuts == [ turn, :after ]

      document = bends.call(document, asked) if bends
      out = mute && turn != :look_copies ? "Pronto!" : JSON.generate(document)
      FakeHarnessMachine::Result.new(ok: true, out: JSON.generate({ type: "result", subtype: "success", session_id: SecureRandom.uuid, is_error: false, permission_denials: [], result: out }), code: 0, timed_out: false)
    end

    def look_copies_turn(asked, prompt)
      raise "the look must not write" unless prompt.include?("sem criar, escrever, mudar, mover, compartilhar nem apagar nada")

      folder, there = drive[asked["folder"]], shelves_in(asked)
      found = there.flat_map { copies_in(it, asked) }
      { status: "ok", folder: folder && { id: asked["folder"], parent: folder["parent"], folder: !folder["file"], trashed: folder["trashed"] },
        found_shelves: there.size, shelves: (there | known(asked["shelf"])).map { read_item(it) }, found_files: found.size, files: (found | known(asked["file"])).map { read_item(it) },
        gone: asked.values_at("shelf", "file").compact.reject { drive.key?(it) } }
    end

    def known(id) = [ id ].compact.select { drive.key?(it) }
    def shelves_in(asked) = drive.select { |id, it| it["parent"] == asked["folder"] && !it["trashed"] && !it["file"] && it["name"].casecmp?("fontes") && !(late && id == @made_shelf) }.keys
    def copies_in(shelf, asked)
      number = asked["original"][/\d+/].to_i
      drive.select { |id, it| it["parent"] == shelf && !it["trashed"] && it["file"] && !(late && id == @made_file) && (it["name"].match?(/\Asrc[\s_-]*0*#{number}(?!\d)/i) || it["name"] == asked["title"]) }.keys
    end

    def shelve_turn(asked, prompt)
      raise "a folder is asked for by its contentMimeType" unless prompt.include?("contentMimeType application/vnd.google-apps.folder")
      return { status: "falhou", reason: "existe" } if prompt.include?("veja se já há") && shelves_in(asked).any?

      @made_shelf = put(asked["name"], parent: asked["folder"])
      { status: "ok", file: read_item(@made_shelf).except(:size, :text) }
    end

    def copy_turn(asked, prompt)
      raise "a file stays the file it is" unless prompt.include?("disableConversionToGoogleType true") && prompt.include?("textContent")
      return { status: "falhou", reason: "existe" } if prompt.include?("veja se já há") && copies_in(asked["shelf"], asked).any?

      @made_file = put_file(asked["name"], parent: asked["shelf"], text: writes ? writes.call(asked["text"]) : asked["text"], "type" => asked["type"])
      { status: "ok", file: read_item(@made_file).except(:size, :text) }
    end

    def bin_turn(asked, prompt)
      file = drive[asked["file"]]
      as_left = file && file["name"] == asked["name"] && file["parent"] == asked["shelf"] && file["text"].bytesize == asked["size"]
      return { status: "falhou", reason: "mudou" } if file && !file["trashed"] && !as_left && prompt.include?("for exatamente o size")

      file&.store("trashed", true)
      { status: "ok", trashed: asked["file"] }
    end

    def read_item(id)
      item = drive.fetch(id)
      { id:, name: item["name"], parent: item["parent"], folder: !item["file"], trashed: item["trashed"], size: item["text"]&.bytesize, text: item["text"] }
    end
end

# The same, apart from the test, for one that has a Drive of its own (CatalogSamples).
class CopiesApart < OnePagersApart
  include FakeCopies
end
