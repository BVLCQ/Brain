require "test_helper"

# Snapshot before use (G-02; Brain 2's snapshot.py and test_rawsort_prefix.py): what an agent reads from outside is
# stored as an original under a stable key, and the same content as the key's last pull is silence.
class Original::SnapshottableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "saves a snapshot as an inbox original under its key" do
    original = snapshot("slack-vendas", "marina-demo: acabou o fermento\n")

    assert_equal [ "SRC-0001", "slack", "inbox", "slack-vendas" ], [ original.code, original.kind, original.status, original.key ]
    assert_equal "slack-slack-vendas-2026-12-14T120000.md", original.file.filename.to_s
    assert_equal "marina-demo: acabou o fermento\n", original.file.download.force_encoding("UTF-8")
    assert_equal Digest::SHA256.hexdigest("marina-demo: acabou o fermento"), original.content_hash
    assert_equal "slack-vendas", original.events.sole.particulars["key"]
  end

  test "ends the stored content with a newline" do
    assert_equal "pedido 42 entregue\n", snapshot("jira-entregas", "pedido 42 entregue").file.download
  end

  # "Hash igual ao último pull da mesma chave → silêncio (nada escrito)."
  test "stays silent when the content is the key's last pull" do
    first = snapshot("gmail-fornecedores", "_pull: gmail · 2026-12-14T08:00\n\nfarinha chega na quinta\n")

    assert_no_difference [ -> { Original.count }, -> { Event.count }, -> { ActiveStorage::Blob.count } ] do
      [
        "_pull: gmail · 2026-12-14T09:00\n\nfarinha chega na quinta\n",
        "farinha chega na quinta",
        "\n\n  farinha chega na quinta \u2028\n",
        "_pull: outro cabeçalho\u2028farinha chega na quinta"
      ].each do |content|
        silent = snapshot("gmail-fornecedores", content)

        assert_equal first, silent, content.inspect
        assert_not silent.previously_new_record?, content.inspect
      end
    end
  end

  test "stays silent for the bakery's last Slack pull" do
    assert_no_difference -> { Original.count } do
      assert_equal originals(:slack_forno),
        snapshot("slack-forno-e-farinha", "_pull: slack · de novo\n\nheitor-demo: a massa madre está pronta para amanhã\n")
    end
  end

  test "saves again when the content changes" do
    first = snapshot("gcal-semana", "terça: visita do Caio-demo")
    second = snapshot("gcal-semana", "terça: visita do Caio-demo\nquinta: degustação")

    assert_not_equal first, second
    assert_equal [ "gcal-semana", "SRC-0002" ], [ second.key, second.code ]
    assert_equal second, snapshot("gcal-semana", "terça: visita do Caio-demo\nquinta: degustação")
  end

  # Only the key's last pull is silence; earlier content coming back is the same bytes, linked, not stored twice.
  test "links content seen before to the original that has it" do
    first = snapshot("drive-receitas", "pão de mel")
    snapshot("drive-receitas", "rabanada")

    assert_no_difference [ -> { Original.count }, -> { Event.count } ] do
      assert_equal first, snapshot("drive-receitas", "pão de mel")
      assert_equal first, snapshot("drive-outra-pasta", "pão de mel")
    end
  end

  test "keeps each key's last pull apart" do
    snapshot("slack-vendas", "acabou o fermento")

    assert_difference -> { Original.count } do
      snapshot("slack-producao", "acabou o fermento de novo")
    end
  end

  test "takes the kind from the prefix, or connectors for one that does not classify" do
    assert_equal "meetings", snapshot("granola-obra", "Caio-demo: a obra começa segunda").kind
    assert_equal "github", snapshot("site", "commit 1", prefix: "github").kind
    assert_equal "connectors", snapshot("email-diario", "resumo do dia").kind
    assert_equal "connectors", snapshot("teste-foo", "leitura foo", prefix: "foo").kind
    assert_equal "notes", snapshot("teste-bar", "leitura bar", prefix: "foo", kind: "notes").kind
  end

  test "names the file from the prefix, the key and the capture time" do
    original = snapshot("Drive: Cardápio de Verão!", "brigadeiro", prefix: "drive", ext: "json", captured_at: Time.utc(2026, 12, 1, 9, 30))

    assert_equal "drive-drive-cardapio-de-verao-2026-12-01T063000.json", original.file.filename.to_s
    assert_equal Time.utc(2026, 12, 1, 9, 30), original.captured_at
  end

  test "refuses empty content, a blank key and an extension that is not one" do
    [ "", " \n\u2028" ].each do |content|
      error = assert_raises(Brain::Error::Validation) { snapshot("slack-vendas", content) }
      assert_equal "original_captured: conteúdo vazio (o MCP não devolveu nada)", error.message
    end

    assert_equal "original_captured: chave obrigatória", assert_raises(Brain::Error::Validation) { snapshot(" ", "x") }.message

    [ "md/../../x", "", "m d", "a" * 11, "bat", "COMMAND", "md.desktop", "webloc" ].each do |ext|
      error = assert_raises(Brain::Error::Validation, ext) { snapshot("slack-vendas", "x", ext:) }
      assert_match "original_captured: extensão inválida", error.message
    end
    assert snapshot("drive-backup", "x", ext: "tar.gz").file.filename.to_s.end_with?(".tar.gz")
    assert_equal 1, Original.where(key: "drive-backup").count
  end

  private
    def snapshot(key, content, **options)
      acting_as(:agent) { Original.snapshot(key:, content:, prov: "observado", **options) }
    end
end
