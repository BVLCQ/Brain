require "test_helper"

# The files his browser sends (P3-12d): named by what the browser gave, made one plain name, held to the limits and refusals of
# a path, and brought in by the same steps, always as copies.
class Original::Drop::ReceivedTest < ActiveSupport::TestCase
  include TaskTestHelper, DropFixtures

  setup do
    travel_to Time.utc(2026, 12, 18, 10)
    @folder = drop_folder
  end

  test "brings each file in as sent by him, with no place invented and none of the server's" do
    drop = receive("contrato.pdf" => "Contrato da reforma", "notas.md" => "# Nota da obra")

    assert_equal %w[ contrato.pdf notas.md ], drop.captured.map(&:source)
    assert drop.ok?
    originals = drop.captured.map(&:original)
    assert_equal [ "enviado" ], originals.map(&:origin).uniq
    assert_equal [ "Contrato da reforma", "# Nota da obra" ], originals.map { it.file.download.force_encoding("UTF-8") }
    said = originals.map { it.events.sole.particulars.to_json }.join
    assert_no_match(/moved_from|#{@folder}|\/tmp/, said)
    assert_equal [ false, {}, [] ], [ drop.move?, drop.plan.volumes, drop.one_way ]
  end

  test "makes one plain name of whatever came as a name" do
    { "../../etc/passwd.txt" => "passwd.txt", "C:\\Users\\voce\\ata.md" => "ata.md", "a\0b\r\nc.md" => "abc.md", "linha\u2028um\u2029dois\u0085.md" => "linhaumdois.md",
      "\xFFata.md" => "ata.md", "pão 👨‍👩‍👧.md" => "pão 👨‍👩‍👧.md", "" => "original", "/" => "original", "\n" => "original" }.each do |given, name|
      assert_equal [ name ], plan(given => "x").files.map(&:source), given.inspect
    end

    long = plan("#{"ã" * 400}.pdf" => "x").files.sole.name
    assert_equal [ true, true, true ], [ long.valid_encoding?, long.end_with?("ã.pdf"), long.bytesize.between?(253, 255) ]
    assert_equal 255, plan("a.#{"b" * 400}" => "x").files.sole.name.bytesize
  end

  test "leaves out and names what a path is refused for: a hidden name, a key by its name or its bytes, a file on its way" do
    left = { ".env" => "A=1", ".." => "x", "pasta/.oculto" => "x", "master.key" => "x", "id_rsa" => "x", "MASTER.KEY\n" => "x",
      "carta.txt" => "-----BEGIN RSA PRIVATE KEY-----\n", # secret-scan: allow
      "saindo-para-o-brain-#{"a" * 16}" => "x" }
    drop = receive(left.merge("nota.md" => "a que entra"))

    assert_equal [ ".env", "..", ".oculto", "master.key", "id_rsa", "MASTER.KEY", "carta.txt", "saindo-para-o-brain-#{"a" * 16}" ], drop.withheld
    assert_equal [ "nota.md" ], drop.captured.map(&:source)
    assert_equal [ "withheld" ], drop.lists.keys
  end

  test "leaves out by its name what a path is refused for by its folder: a key with no ending, Brain's databases and their journals" do
    keys = %w[ credentials token Secret_Key_Base ]
    databases = Health::Machine.new.databases.values.map { it.basename.to_s }.flat_map { [ it, "#{it}-wal", "#{it}-shm", "#{it}-journal", it.upcase ] }
    assert_operator databases.size, :>=, 4

    (keys + databases).each { |name| assert_equal [ [ name ], [] ], plan(name => "x").then { [ it.withheld, it.files ] }, name }
    [ "token de acesso.md", "credentials da obra.txt", "vendas.sqlite3", "#{databases.first}.md" ].each { |name| assert_empty plan(name => "x").withheld, name }
  end

  test "keeps two files of the same bytes as one original, an empty one too, and names the ones Brain had" do
    already = acting_as(:owner) { Original.capture(io: StringIO.new("igual"), filename: "antes.md") }

    drop = receive("um.md" => "novo", "dois.md" => "novo", "vazio.txt" => "", "de-novo.md" => "igual")

    assert_equal %w[ um.md vazio.txt ], drop.captured.map(&:source)
    assert_equal [ [ "dois.md", drop.captured.first.original.code ], [ "de-novo.md", already.code ] ], drop.duplicates.map { it.values_at("path", "code") }
  end

  test "keeps the day the file has on his computer, and the day it came when that is none" do
    days = { "1765800000000" => Time.utc(2025, 12, 15, 12), "0" => Time.current, "-5" => Time.current, "amanhã" => Time.current,
      ((Time.current + 1.day).to_f * 1_000).to_i.to_s => Time.current, "9" * 400 => Time.current }
    assert_equal days.values, plan(days.keys.each_with_index.to_h { |_, at| [ "#{at}.md", "x" ] }, days.keys).files.map(&:mtime)
    assert_equal [ Time.current ] * 2, plan({ "a.md" => "x", "b.md" => "y" }, [ "1765800000000" ]).files.map(&:mtime), "a day with no file to go with"

    assert_equal Time.utc(2025, 12, 15, 12), receive({ "ata.md" => "ata" }, [ "1765800000000" ]).captured.sole.original.captured_at
  end

  test "refuses none, too many and too much, whole and in words" do
    assert_match "escolha ao menos um arquivo", assert_raises(Brain::Error::Validation) { receive({}) }.message
    assert_equal 50, plan((1..50).to_h { [ "#{it}.md", it.to_s ] }).files.size
    assert_match "mais de 50 arquivos", assert_raises(Brain::Error::Validation) { receive((1..51).to_h { [ "#{it}.md", it.to_s ] }) }.message

    whole, over = [ 0, 1 ].map { |more| sent("grande.bin", "").tap { |file| File.truncate(file.path, 1.gigabyte + more) } }
    assert_match "passam de 1 GB", assert_raises(Brain::Error::Validation) { acting_as(:owner) { Original.receive(files: [ over ]) } }.message
    assert_equal 1.gigabyte, Original::Drop::Received.new([ whole ]).files.sole.size
    assert_empty Original.where(origin: "enviado", captured_at: Time.current)
  end

  test "has room in the server's own limit for all that the page may send" do
    factors = Rails.root.join("config/puma.rb").read[/^http_content_length_limit (.+)$/, 1].split(" * ").map(&:to_i)

    assert_operator factors.reduce(:*), :>=, Original::Drop::Plan::MAX_BYTES + 1.megabyte
  end

  test "takes the bytes of one that changed under it for none, and brings the others" do
    files = [ sent("muda.md", "antes"), sent("fica.md", "fica") ]
    drop = acting_as(:owner) do
      Original::Drop.new(received: files).tap do |it|
        File.write(files.first.path, "depois, e maior")
        it.record
      end
    end

    assert_equal [ [ "muda.md" ], [ "fica.md" ] ], [ drop.failed, drop.captured.map(&:source) ]
  end

  test "is the owner's, in person or relayed, and nobody else's" do
    [ :agent, :unattended ].each do |who|
      assert_raises(Brain::Error, who.to_s) { acting_as(who) { Original.receive(files: [ sent("nota.md", "x") ]) } }
    end
    assert_empty Original.where(origin: "enviado", captured_at: Time.current)
  end

  private
    def sent(name, text)
      path = @folder.join(SecureRandom.hex(4)).tap { it.binwrite(text) }
      ActionDispatch::Http::UploadedFile.new(tempfile: path.open("rb"), filename: name)
    end

    def plan(files, modified = []) = Original::Drop::Received.new(files.map { |name, text| sent(name, text) }, modified:)

    def receive(files, modified = [])
      acting_as(:owner) { Original.receive(files: files.map { |name, text| sent(name, text) }, modified:) }
    end
end
