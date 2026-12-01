require "test_helper"
require "net/http"
require "json"

class HindsightContractTest < ActiveSupport::TestCase
  BASE_URI = URI("http://127.0.0.1:8890")

  test "verifies health and version against recorded Hindsight 1.3.0-slim fixtures" do
    VCR.use_cassette("hindsight/health_and_version") do
      health_res = request_json(:get, "/health")
      assert_equal 200, health_res[:code]
      assert_equal "healthy", health_res[:body]["status"]
      assert_equal "connected", health_res[:body]["database"]

      version_res = request_json(:get, "/version")
      assert_equal 200, version_res[:code]
      assert_equal "1.3.0", version_res[:body]["api_version"]
    end
  end

  test "verifies bank create, retain, multilingual recall, and document delete lifecycle" do
    VCR.use_cassette("hindsight/bank_lifecycle") do
      create_res = request_json(:put, "/v1/default/banks/brain", {
        name: "Forno & Farinha (demo)",
        retain_extraction_mode: "chunks",
        enable_observations: false
      })
      assert_equal 200, create_res[:code]

      config_res = request_json(:patch, "/v1/default/banks/brain/config", {
        updates: { retain_extraction_mode: "chunks", enable_observations: false }
      })
      assert_equal 200, config_res[:code]

      retain_res = request_json(:post, "/v1/default/banks/brain/memories", {
        items: demo_corpus.map { |doc_id, text, tags| { content: text, document_id: doc_id, tags: tags } },
        async: false
      })
      assert_equal 200, retain_res[:code]
      assert_equal 9, retain_res[:body]["items_count"]

      stats_res = request_json(:get, "/v1/default/banks/brain/stats")
      assert_equal 200, stats_res[:code]
      assert_equal 9, stats_res[:body]["total_documents"]

      %w[
        coracao\ manteiga
        renegociando\ contratos
        scheduling\ deliveries
      ].zip(%w[SRC-0004 SRC-0001 SRC-0006]).each do |query, expected_doc|
        recall_res = request_json(:post, "/v1/default/banks/brain/memories/recall", {
          query: query,
          budget: "mid",
          max_tokens: 2048,
          trace: true
        })
        assert_equal 200, recall_res[:code]
        assert_equal expected_doc, recall_res[:body].dig("results", 0, "document_id")
      end

      delete_res = request_json(:delete, "/v1/default/banks/brain/documents/SRC-0009")
      assert_equal 200, delete_res[:code]

      missing_res = request_json(:get, "/v1/default/banks/brain/documents/SRC-0009")
      assert_equal 404, missing_res[:code]
    end
  end

  test "verifies knowledge bank stores verbatim reference text without extraction" do
    VCR.use_cassette("hindsight/knowledge_bank") do
      create_res = request_json(:post, "/v1/default/knowledge-banks", { bank_id: "brain-knowledge" })
      assert_equal 200, create_res[:code]

      ingest_res = request_json(:post, "/v1/default/knowledge-banks/brain-knowledge/ingest", {
        items: [ {
          document_id: "REF-0001",
          filename: "playbook-fermentacao.md",
          text: "# Playbook de fermenta\u00e7\u00e3o natural\n\nGuia t\u00e9cnico da Forno & Farinha: manter o levain a 26 graus Celsius e hidratar a farinha por 45 minutos (aut\u00f3lise) antes de incorporar o sal marinho.",
          tags: %w[tipo:referencia proj:PROJ-1]
        } ],
        async: false
      })
      assert_equal 200, ingest_res[:code]

      search_res = request_json(:post, "/v1/default/knowledge-banks/brain-knowledge/search", {
        query: "temperatura do levain e autolise",
        budget: "mid",
        enable_reranking: false
      })
      assert_equal 200, search_res[:code]
      first_hit = search_res[:body].dig("results", 0)
      assert_equal "REF-0001", first_hit["document_id"]
      assert_includes first_hit["text"], "manter o levain a 26 graus Celsius"

      delete_res = request_json(:delete, "/v1/default/knowledge-banks/brain-knowledge/documents/REF-0001")
      assert_equal 200, delete_res[:code]
    end
  end

  test "verifies bank template export and async transfer export" do
    VCR.use_cassette("hindsight/bank_export_transfer") do
      template_res = request_json(:get, "/v1/default/banks/brain/export")
      assert_equal 200, template_res[:code]
      assert template_res[:body].key?("version")

      transfer_res = request_json(:post, "/v1/default/banks/brain/transfer/export", {})
      assert_equal 202, transfer_res[:code]
      assert transfer_res[:body]["operation_id"].present?
      assert_equal "pending", transfer_res[:body]["status"]
    end
  end

  private

  def request_json(verb, path, payload = nil)
    uri = URI.join(BASE_URI, path)
    klass = {
      get: Net::HTTP::Get,
      post: Net::HTTP::Post,
      put: Net::HTTP::Put,
      patch: Net::HTTP::Patch,
      delete: Net::HTTP::Delete
    }.fetch(verb)
    req = klass.new(uri)
    req["Accept"] = "*/*"
    unless payload.nil?
      req["Content-Type"] = "application/json"
      req.body = JSON.generate(payload)
    end
    res = Net::HTTP.start(uri.host, uri.port) { |http| http.request(req) }
    { code: res.code.to_i, body: JSON.parse(res.body) }
  end

  def demo_corpus
    [
      [ "SRC-0001", "Reuni\u00e3o semanal da padaria Forno & Farinha: decidimos renegociar o contrato de farinha org\u00e2nica com o moinho at\u00e9 sexta-feira. Participantes: voce, marina-demo, heitor-demo.", %w[pessoa:marina-demo pessoa:heitor-demo proj:PROJ-1] ],
      [ "SRC-0002", "Decis\u00e3o registrada: trocar os dois fornos el\u00e9tricos da cozinha por um forno a lastro com vapor para melhorar a fermenta\u00e7\u00e3o natural dos p\u00e3es artesanais.", %w[tipo:decisao proj:PROJ-2] ],
      [ "SRC-0003", "Entrega da reforma el\u00e9trica aprovada por caio-demo ap\u00f3s vistoria do quadro trif\u00e1sico; entreg\u00e1veis do sal\u00e3o ficam prontos na pr\u00f3xima semana.", %w[pessoa:caio-demo tipo:entrega proj:PROJ-2] ],
      [ "SRC-0004", "Sonia-demo fechou o balancete cont\u00e1bil de novembro e alertou sobre a varia\u00e7\u00e3o no custo do cora\u00e7\u00e3o de manteiga francesa para os croissants.", %w[pessoa:sonia-demo proj:PROJ-3] ],
      [ "SRC-0005", "Anota\u00e7\u00e3o de confeitaria: marina-demo testou tr\u00eas receitas de brioche com fermenta\u00e7\u00e3o lenta de 24 horas e aprovou a vers\u00e3o com baunilha.", %w[pessoa:marina-demo proj:PROJ-1] ],
      [ "SRC-0006", "English supplier note: we scheduled a recurring flour delivery every Tuesday morning and reviewed the updated packaging specifications with the mill.", %w[lang:en proj:PROJ-1] ],
      [ "SRC-0007", "English operations memo: running the deck ovens at 240C reduced baking defects and improved crust blistering across sourdough loaves.", %w[lang:en proj:PROJ-2] ],
      [ "SRC-0008", "Nota en espa\u00f1ol: la reuni\u00f3n con los proveedores de mantequilla confirm\u00f3 la producci\u00f3n semanal para las panader\u00edas artesanales y el ajuste de hornos.", %w[lang:es proj:PROJ-3] ],
      [ "SRC-0009", "Nota en espa\u00f1ol: revisi\u00f3n del coraz\u00f3n de la receta de masa madre y control de fermentaci\u00f3n durante el invierno.", %w[lang:es proj:PROJ-1] ]
    ]
  end
end
