require "test_helper"

# The Hindsight client (P5-02, spec/05 §1–§2): the endpoints P0-05 verified, replayed from its cassettes, and the flows
# they cannot hold, against the fake Hindsight. Every call goes through the extension bridge to Outbound as
# `memory.server`, so each one is listed in the egress register as a local call, and a remote server is refused.
class Hindsight::ClientTest < ActiveSupport::TestCase
  include HttpTimeouts

  CASSETTES = Rails.root.join("test/vcr_cassettes")
  CONSENT = "2026-12-14T10:00:00-03:00"
  BANK = "brain"
  # The archive's bytes as the cassette of §1.3 carries them: the fixture generator's tiny ZIP.
  ZIP = FakeHindsight.zip({ "manifest.json" => "{\"bank_id\":\"brain\"}" })
  DOWNLOAD = "/v1/default/files/download"
  KNOWLEDGE = "brain-knowledge"

  setup do
    extensions(:hindsight).update!(enabled: true)
    @client = Hindsight::Client.new
  end

  test "is the official hindsight extension, declaring the memory server and the decider" do
    assert_equal %w[ memory.server memory.server_test memory.decider ], Brain::Extensions.registry.manifest("hindsight").outbound
    assert_equal "http://127.0.0.1:8890", Hindsight::Client::DEFAULT_BASE_URL
  end

  test "reads the server's health and version, one local egress row per call" do
    VCR.use_cassette("hindsight/health_and_version") do
      assert_equal "healthy", @client.health["status"]
      assert_equal "1.3.0", @client.version["api_version"]
    end

    assert_register "hindsight/health_and_version", %w[ none none ]
  end

  test "creates and configures a bank, retains the corpus, reads its stats, recalls, forgets and misses the document" do
    VCR.use_cassette("hindsight/bank_lifecycle") do
      bank = @client.upsert_bank(BANK, name: "Forno & Farinha (demo)", retain_extraction_mode: "chunks", enable_observations: false)
      assert_equal BANK, bank["bank_id"]
      assert_equal "chunks", @client.configure_bank(BANK, retain_extraction_mode: "chunks", enable_observations: false).dig("config", "retain_extraction_mode")

      assert_equal 9, @client.retain(BANK, demo_corpus)["items_count"]
      assert_equal 9, @client.stats(BANK)["total_documents"]

      { "coracao manteiga" => "SRC-0004", "renegociando contratos" => "SRC-0001", "scheduling deliveries" => "SRC-0006" }.each do |query, document_id|
        assert_equal document_id, @client.recall(BANK, query, trace: true).dig("results", 0, "document_id"), query
      end

      assert_equal 1, @client.forget(BANK, "SRC-0009")["memory_units_deleted"]
      assert_nil @client.document(BANK, "SRC-0009")
    end

    assert_register "hindsight/bank_lifecycle", %w[ metadata metadata owner_text none owner_text owner_text owner_text none none ]
  end

  test "creates a knowledge bank, ingests a reference verbatim, searches it and forgets it" do
    VCR.use_cassette("hindsight/knowledge_bank") do
      assert_equal KNOWLEDGE, @client.create_knowledge_bank(KNOWLEDGE)["bank_id"]
      assert_equal %w[ REF-0001 ], @client.ingest_knowledge(KNOWLEDGE, [ playbook ])["document_ids"]

      hit = @client.search_knowledge(KNOWLEDGE, "temperatura do levain e autolise").dig("results", 0)
      assert_equal "REF-0001", hit["document_id"]
      assert_includes hit["text"], "manter o levain a 26 graus Celsius"

      assert @client.forget_knowledge(KNOWLEDGE, "REF-0001")["deleted"]
    end

    assert_register "hindsight/knowledge_bank", %w[ metadata owner_text owner_text none ]
  end

  test "exports the bank's template and queues a transfer export" do
    VCR.use_cassette("hindsight/bank_export_transfer") do
      assert @client.export_template(BANK).key?("version")

      transfer = @client.transfer_export(BANK)
      assert_equal "pending", transfer["status"]
      assert transfer["operation_id"].present?
    end

    assert_register "hindsight/bank_export_transfer", %w[ none none ]
  end

  test "retains, recalls, forgets, and then reads the document as missing" do
    mount_fake
    @client.retain(BANK, demo_corpus.first(2))

    assert_equal %w[ SRC-0002 ], @client.recall(BANK, "lastro e vapor")["results"].map { it["document_id"] }
    assert_equal demo_corpus.second[:content], @client.document(BANK, "SRC-0002")["original_text"]

    @client.forget(BANK, "SRC-0002")

    assert_nil @client.document(BANK, "SRC-0002")
    assert_empty @client.recall(BANK, "lastro e vapor")["results"]
    assert_equal 1, @client.stats(BANK)["total_documents"]
  end

  test "answers an asynchronous retain with its operation id" do
    mount_fake

    retained = @client.retain(BANK, demo_corpus.first(1), async: true)

    assert retained["async"]
    assert_match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/, retained["operation_id"])
    assert_requested :post, "http://127.0.0.1:8890/v1/default/banks/brain/memories", body: /"async":true\}\z/
  end

  test "exports a bank and restores it under a new id, never over an existing bank" do
    fake = mount_fake
    @client.upsert_bank(BANK, name: "Forno & Farinha (demo)", retain_extraction_mode: "chunks", enable_observations: false)
    @client.retain(BANK, demo_corpus.first(3))

    archive = fake.archives.fetch(@client.transfer_export(BANK)["operation_id"])
    restored = @client.transfer_import(BANK, archive, target_bank_id: "brain-restaurado")
    import = EgressEntry.order(:id).last

    assert_equal "pending", restored["status"]
    assert_equal "owner_text", import.payload_class
    assert_operator import.bytes_out, :>, archive.bytesize, "the archive travels whole, inside its multipart body"
    assert_equal demo_corpus.third[:content], @client.document("brain-restaurado", "SRC-0003")["original_text"]
    assert_requested :post, "http://127.0.0.1:8890/v1/default/banks/brain/transfer/import?mode=restore&target_bank_id=brain-restaurado"

    error = assert_raises(Hindsight::Client::Failed) { @client.transfer_import(BANK, archive, target_bank_id: BANK) }
    assert_equal [ 400, "Target bank 'brain' already exists; a bank restore writes into a fresh bank (it is not a merge). Delete it first, or choose a different target bank id." ],
      [ error.status, error.detail ], "the server's 400 for a target that exists (the pinned image's code, api/http.py)"
  end

  # P5-10e: the calls an update waits by (the shapes of the pinned image's own code, docs/reports/hindsight.md §3): an
  # operation read to its end, the archive streamed into an IO through the bridge's `into:`, never held whole, a bank
  # deleted, and an archive restored into a fresh target, recorded against an anchor.
  test "reads an operation to its end, downloads the archive with the recorded headers, deletes a bank, and restores an archive into a fresh target" do
    fake = mount_fake
    @client.upsert_bank(BANK, name: "Forno & Farinha (demo)", retain_extraction_mode: "chunks", enable_observations: false)
    @client.retain(BANK, demo_corpus.first(3))
    operation_id = @client.transfer_export(BANK).fetch("operation_id")

    assert_equal "pending", @client.operation(BANK, operation_id)["status"]
    ended = @client.operation(BANK, operation_id)
    assert_equal "completed", ended["status"]
    archive = fake.archives.fetch(operation_id)
    assert_equal [ "/v1/default/files/download/banks/brain/exports/#{operation_id}/transfer.zip", archive.bytesize, "brain-bank.zip" ],
      ended.fetch("result_metadata").values_at("download_url", "byte_size", "filename")

    into = Tempfile.new("archive").tap(&:binmode)
    response = @client.download(ended.dig("result_metadata", "download_url"), into:)
    into.flush
    assert_equal [ "application/zip", %q(attachment; filename="brain-documents.zip") ], [ response["Content-Type"], response["Content-Disposition"] ]
    assert_equal archive, File.binread(into.path)
    assert_equal [ "memory.server", 0, "none" ], EgressEntry.order(:id).last.then { [ it.purpose, it.bytes_out, it.payload_class ] }

    fake.no_content_length = true
    other = Tempfile.new("archive").tap(&:binmode)
    @client.download(ended.dig("result_metadata", "download_url"), into: other)
    other.flush
    assert_equal archive.bytesize, other.size
    assert_equal archive, File.binread(other.path), "a server that sends no Content-Length is read to its end"

    assert_raises(ArgumentError) { @client.download("http://memoria.forno-demo.com/v1/default/files/download/x", into: Tempfile.new) }
    assert_raises(ArgumentError) { @client.download("/v1/default/banks/brain/documents", into: Tempfile.new) }
    assert_raises(Hindsight::Client::Failed) { @client.download("/v1/default/files/download/banks/brain/exports/00000000-0000-0000-0000-000000000000/transfer.zip", into: Tempfile.new) }

    assert_equal true, @client.delete_bank("brain").fetch("success")
    assert_equal 404, assert_raises(Hindsight::Client::Failed) { @client.delete_bank("brain") }.status

    @client.upsert_bank("brain-restauro", name: "âncora", retain_extraction_mode: "chunks", enable_observations: false)
    restored = @client.transfer_import("brain-restauro", archive, target_bank_id: BANK)
    assert_equal "pending", @client.operation("brain-restauro", restored.fetch("operation_id"))["status"]
    assert_equal "completed", @client.operation("brain-restauro", restored.fetch("operation_id"))["status"]
    assert_equal demo_corpus.third[:content], @client.document(BANK, "SRC-0003")["original_text"]
  end

  # On the cassettes of the pinned server (P5-10e §1.3, recorded live on `bin/memory-dev` on 2026-12-25; the numbers in
  # docs/reports/hindsight.md §3). The download's bytes in the cassette are the fixture generator's ZIP, not the archive's;
  # the upload's is the same ZIP, matched by method and URI.
  test "on the cassette of the pinned server: exports, reads the operation to its end, downloads with the recorded headers, restores into a fresh bank through an anchor, and deletes" do
    VCR.use_cassette("hindsight/bank_transfer_operation", match_requests_on: %i[method uri]) do
      operation_id = @client.transfer_export(BANK).fetch("operation_id")
      assert_equal "pending", @client.operation(BANK, operation_id)["status"]
      ended = @client.operation(BANK, operation_id)
      assert_equal [ "completed", "export_bank", 8_036, "brain-bank.zip" ], [ ended["status"], ended["operation_type"], ended.dig("result_metadata", "byte_size"), ended.dig("result_metadata", "filename") ]
      assert_match %r{\A/v1/default/files/download/tenants/public/banks/brain/exports/\h{8}-\h{4}-\h{4}-\h{4}-\h{12}/transfer\.zip\z}, ended.dig("result_metadata", "download_url")

      into = Tempfile.new("archive").tap(&:binmode)
      response = @client.download(ended.dig("result_metadata", "download_url"), into:)
      into.flush
      assert_equal [ "application/zip", "attachment; filename=\"brain-documents.zip\"; filename*=UTF-8''brain-documents.zip" ], [ response["Content-Type"], response["Content-Disposition"] ], "the recorded headers"
      assert_equal ZIP, File.binread(into.path), "the cassette carries the generated ZIP's bytes, not the archive's"

      @client.upsert_bank("brain-restauro-1", name: "Brain: âncora do restauro", retain_extraction_mode: "chunks", enable_observations: false)
      imported = @client.transfer_import("brain-restauro-1", ZIP, target_bank_id: "brain-restaurado")
      assert_equal "pending", @client.operation("brain-restauro-1", imported.fetch("operation_id"))["status"]
      done = @client.operation("brain-restauro-1", imported.fetch("operation_id"))
      assert_equal [ "completed", "import_bank", 9 ], [ done["status"], done["operation_type"], done.dig("result_metadata", "documents_imported") ]
      listed = @client.documents("brain-restaurado")
      assert_equal [ 9, %w[ SRC-0001 SRC-0009 ] ], [ listed["total"], listed["items"].map { it["id"] }.minmax ], "the listing as the server answered it"

      error = assert_raises(Hindsight::Client::Failed) { @client.transfer_import("brain-restauro-1", ZIP, target_bank_id: BANK) }
      assert_equal [ 400, "Target bank 'brain' already exists; a bank restore writes into a fresh bank (it is not a merge). Delete it first, or choose a different target bank id." ],
        [ error.status, error.detail ]
      assert_equal [ true, true ], [ @client.delete_bank("brain-restauro-1").fetch("success"), @client.delete_bank("brain-restaurado").fetch("success") ]
    end
  end

  # The review's finding (#198): the prefix guard admitted `..` inside it, a same-host read of another path. An archive's
  # address is a path and nothing more: `..` in any form, a query or a fragment is refused before anything is sent.
  test "refuses a dot-dot in any form, a query and a fragment in the archive's address, before anything is sent" do
    WebMock.reset_executed_requests!
    base = "#{DOWNLOAD}/banks/brain/exports/x/transfer.zip"
    forged = [ "../../banks/brain", "%2e%2e/%2E%2e/banks/brain", ".%2e/banks/brain", "%2e./banks/brain" ].map { "#{DOWNLOAD}/#{it}" }
    forged += [ "#{base}?limit=1", "#{base}#fragment" ]

    forged.each { |path| assert_raises(ArgumentError, path) { @client.download(path, into: Tempfile.new("archive")) } }
    assert_not_requested :get, %r{files/download}
    assert_not_requested :get, %r{/banks/brain\z}
  end

  test "on the cassette: the memory export route refuses a knowledge bank's id, and an operation nobody queued answers not_found" do
    VCR.use_cassette("hindsight/bank_export_knowledge", match_requests_on: %i[method uri]) do
      error = assert_raises(Hindsight::Client::Failed) { @client.transfer_export("brain-knowledge") }
      assert_equal [ 400, "'brain-knowledge' is a knowledge bank; use /v1/default/knowledge-banks/brain-knowledge" ], [ error.status, error.detail ]
      assert_equal "not_found", @client.operation(BANK, "00000000-0000-0000-0000-000000000000")["status"]
    end
  end

  test "reflects on the bank, giving each wait of the call the reflect timeout, listed as the owner's text" do
    mount_fake
    @client.retain(BANK, demo_corpus.first(2))

    answer = nil
    timeouts = capturing_http_timeouts { answer = @client.reflect(BANK, "lastro e vapor") }

    assert_includes answer["text"], "forno a lastro com vapor"
    assert_equal [ Hindsight::Client::REFLECT_TIMEOUT ], timeouts.map { it[:read_timeout] }
    assert_requested :post, "http://127.0.0.1:8890/v1/default/banks/brain/reflect", body: { query: "lastro e vapor", budget: "mid" }.to_json
    assert_equal "owner_text", EgressEntry.order(:id).last.payload_class
  end

  test "creates, lists, reads, refreshes and deletes a mental model, a second create answering 409" do
    mount_fake
    @client.upsert_bank(BANK, name: "Forno & Farinha (demo)", retain_extraction_mode: "chunks", enable_observations: false)
    model = { id: "mm-proj-91", name: "Reforma da loja — leitura atual", source_query: "Onde estamos com a Reforma da loja?",
      tags: %w[ proj:PROJ-91 ], trigger: { mode: "delta" } }

    @client.create_mental_model(BANK, **model)
    assert_equal 409, assert_raises(Hindsight::Client::Failed) { @client.create_mental_model(BANK, **model) }.status
    assert_equal %w[ mm-proj-91 ], @client.mental_models(BANK)["items"].map { it["id"] }
    assert_nil @client.mental_model(BANK, "mm-proj-91")["content"]

    @client.refresh_mental_model(BANK, "mm-proj-91")
    assert_includes @client.mental_model(BANK, "mm-proj-91")["content"], "Reforma da loja"

    @client.delete_mental_model(BANK, "mm-proj-91")
    assert_nil @client.mental_model(BANK, "mm-proj-91")
    assert_requested :post, "http://127.0.0.1:8890/v1/default/banks/brain/mental-models", body: model.to_json, times: 2
    assert_equal %w[ metadata owner_text owner_text none none none none none none ], register.map(&:last)
  end

  test "refuses a malformed mental model id before anything is sent or listed" do
    stub_request(:any, /.*/)

    [ "", "a/b", "..", "mm- ", "mm\u0085", 7 ].each do |id|
      assert_raises(ArgumentError, id.inspect) { @client.mental_model(BANK, id) }
      assert_raises(ArgumentError, id.inspect) { @client.refresh_mental_model(BANK, id) }
      assert_raises(ArgumentError, id.inspect) { @client.delete_mental_model(BANK, id) }
      assert_raises(ArgumentError, id.inspect) { @client.create_mental_model(BANK, id:, name: "x", source_query: "x", tags: [], trigger: {}) }
    end

    assert_not_requested :any, /.*/
    assert_equal 0, EgressEntry.count
  end

  test "round-trips a Unicode document id, escaped in the path" do
    mount_fake
    id = "receita-pão-de-queijo-ç"

    @client.retain(BANK, [ { content: "Pão de queijo da heitor-demo, com polvilho azedo.", document_id: id, tags: %w[ proj:PROJ-1 ] } ])

    assert_equal id, @client.document(BANK, id)["id"]
    assert_equal id, @client.recall(BANK, "polvilho azedo").dig("results", 0, "document_id")
    @client.forget(BANK, id)
    assert_nil @client.document(BANK, id)
    assert_requested :get, "http://127.0.0.1:8890/v1/default/banks/brain/documents/receita-p%C3%A3o-de-queijo-%C3%A7", times: 2
  end

  test "raises Unavailable when the server refuses the connection or times out, and still lists the call" do
    stub_request(:get, "http://127.0.0.1:8890/health").to_raise(Errno::ECONNREFUSED)
    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/memories/recall").to_timeout

    assert_raises(Hindsight::Client::Unavailable) { @client.health }
    assert_raises(Hindsight::Client::Unavailable) { @client.recall(BANK, "fermento natural") }

    assert_equal [ [ "memory.server", "127.0.0.1", "local", true, 0, "none" ],
      [ "memory.server", "127.0.0.1", "local", true, JSON.generate(query: "fermento natural", budget: "mid", max_tokens: 2048, trace: false).bytesize, "owner_text" ] ],
      register
  end

  test "raises Failed with the status and detail on an error answer, a missing bank or malformed JSON" do
    stub_request(:get, "http://127.0.0.1:8890/version").to_return(status: 500, body: { detail: "pg0 indisponível" }.to_json)
    stub_request(:get, "http://127.0.0.1:8890/health").to_return(status: 200, body: "<html>não é json</html>")
    stub_request(:get, "http://127.0.0.1:8890/v1/default/banks/brain/stats").to_return(status: 404, body: { detail: "Bank not found" }.to_json)

    error = assert_raises(Hindsight::Client::Failed) { @client.version }
    assert_equal [ 500, "pg0 indisponível" ], [ error.status, error.detail ]
    assert_match "pg0 indisponível", error.message

    assert_equal 200, assert_raises(Hindsight::Client::Failed) { @client.health }.status
    assert_equal [ 404, "Bank not found" ], assert_raises(Hindsight::Client::Failed) { @client.stats(BANK) }.then { [ it.status, it.detail ] }
  end

  test "refuses a malformed id before anything is sent or listed" do
    stub_request(:any, /.*/)

    [ "", "a/b", "..", "../brain", "SRC-0001\u2028", "\u2029SRC", "SRC\u0085", "SRC\n0001", "SRC\u0000", 7 ].each do |id|
      assert_raises(ArgumentError, id.inspect) { @client.document(BANK, id) }
      assert_raises(ArgumentError, id.inspect) { @client.forget(BANK, id) }
      assert_raises(ArgumentError, id.inspect) { @client.stats(id) }
      assert_raises(ArgumentError, id.inspect) { @client.retain(BANK, [ { content: "fermento", document_id: id, tags: [] } ]) }
      assert_raises(ArgumentError, id.inspect) { @client.forget_knowledge(KNOWLEDGE, id) }
    end

    assert_not_requested :any, /.*/
    assert_equal 0, EgressEntry.count
  end

  test "is refused a remote server in full mode with every consent, and plain http anywhere outside" do
    MemorySetup.create!(mode: "full", consents: MemorySetup::SLOTS.index_with { CONSENT })
    stub_request(:any, /.*/)

    remote = assert_raises(Outbound::Refused) { Hindsight::Client.new(base_url: "https://memoria.forno-demo.com").health }
    plain = assert_raises(Outbound::Refused) { Hindsight::Client.new(base_url: "http://forno-demo.com").recall(BANK, "fermento") }

    assert_equal [ :purpose_off, :https_required ], [ remote.reason, plain.reason ]
    assert_not_requested :any, /.*/
    assert_equal [ [ "memory.server", "memoria.forno-demo.com", "remote", false, 0, "none" ],
      [ "memory.server", "forno-demo.com", "remote", false, 0, "owner_text" ] ], register
  end

  test "sends nothing while the extension is off" do
    extensions(:hindsight).update!(enabled: false)
    stub_request(:any, /.*/)

    error = assert_raises(Brain::Extensions::Refused) { @client.health }

    assert_equal :extension_off, error.reason
    assert_not_requested :any, /.*/
    assert_equal 0, EgressEntry.count
  end

  test "calls the server the same from every presence, recording no event" do
    sent = stub_request(:get, "http://127.0.0.1:8890/health").to_return(body: { status: "healthy" }.to_json)

    PRESENCE_CASES.each_key do |who|
      assert_no_difference -> { Event.count } do
        assert_equal "healthy", acting_as(who) { @client.health["status"] }, who
      end
    end

    assert_requested sent, times: PRESENCE_CASES.size
  end

  # P5-09: the server's own record of its model calls, for the cost meter.
  test "lists a bank's recorded model calls for a window, a page at a time, sending nothing of the owner's" do
    fake = FakeHindsight.new
    fake.record_llm_requests(BANK, [
      { operation: "retain", scope: nil, model: "gpt-6-luna", status: "success", started_at: "2026-12-14T10:00:00+00:00", input_tokens: 12_500, output_tokens: 3_400 }
    ])
    stub_request(:any, FakeHindsight::ROOT).to_rack(fake)
    window = { start_date: Time.new(2026, 12, 1, 0, 0, 0, "-03:00"), end_date: Time.new(2027, 1, 1, 0, 0, 0, "-03:00") }

    answer = @client.llm_requests(BANK, **window, limit: 1)

    assert_equal [ 1, 1, 0, "gpt-6-luna" ], [ answer["total"], answer["limit"], answer["offset"], answer["items"].sole["model"] ]
    assert_equal [], @client.llm_requests(BANK, **window, limit: 1, offset: 1)["items"]
    assert_requested :get, "http://127.0.0.1:8890/v1/default/banks/brain/llm-requests",
      query: { start_date: "2026-12-01T00:00:00-03:00", end_date: "2027-01-01T00:00:00-03:00", limit: "1", offset: "1" }
    assert_equal [ [ "memory.server", "none" ], [ "memory.server", "none" ] ], register.map { it.values_at(0, 5) }
  end

  # apps/brain #37: the recorded answer of Hindsight 1.3.0 (test/vcr_cassettes/hindsight/llm_requests.yml, pinned in
  # docs/reports/hindsight.md §3): the envelope the client reads, a page the server trims to its most, and the 404 a
  # bank it does not hold answers — the call the client builds is the one the cassette recorded.
  test "reads the recorded llm-requests answer of Hindsight 1.3.0: the envelope, the page it trims, and a bank it lacks" do
    VCR.use_cassette("hindsight/llm_requests") do
      wide = { start_date: Time.new(2026, 12, 19, 0, 0, 0, "-03:00"), end_date: Time.new(2026, 12, 23, 0, 0, 0, "-03:00") }
      old = { start_date: Time.new(2026, 12, 17, 0, 0, 0, "-03:00"), end_date: Time.new(2026, 12, 18, 0, 0, 0, "-03:00") }

      page = @client.llm_requests(BANK, **wide)
      assert_equal %w[bank_id items limit offset retention_days total], page.keys.sort, "the envelope the provider reads, as the server names it"
      assert_equal [ "brain", 0, 500, 0, [], 1 ], page.values_at("bank_id", "total", "limit", "offset", "items", "retention_days")
      assert_equal page, @client.llm_requests(BANK, **old),
        "a window entirely outside the server's one-day retention answers as empty, and as whole, as any other: nothing says it was trimmed"

      assert_equal [ 2, 0 ], @client.llm_requests(BANK, **wide, limit: 2, offset: 0).values_at("limit", "offset"), "the page asked is the page echoed"
      assert_equal [ 2, 2 ], @client.llm_requests(BANK, **wide, limit: 2, offset: 2).values_at("limit", "offset")
      assert_equal 500, @client.llm_requests(BANK, **wide, limit: 501)["limit"], "a page above the server's most is trimmed to 500"

      missing = assert_raises(Hindsight::Client::Failed) { @client.llm_requests(KNOWLEDGE, **wide) }
      assert_equal [ 404, "Bank 'brain-knowledge' not found" ], [ missing.status, missing.detail ]
    end

    assert_register "hindsight/llm_requests", %w[ none none none none none none ]
  end

  private
    def mount_fake
      FakeHindsight.new.tap { stub_request(:any, FakeHindsight::ROOT).to_rack(it) }
    end

    def register
      EgressEntry.order(:id).pluck(:purpose, :host, :classification, :allowed, :bytes_out, :payload_class)
    end

    # One row per recorded request, in order: local, allowed, with the bytes of the body the cassette recorded.
    def assert_register(cassette, payload_classes)
      bodies = YAML.safe_load_file(CASSETTES.join("#{cassette}.yml")).fetch("http_interactions").map { it.dig("request", "body", "string") }

      assert_equal bodies.zip(payload_classes).map { |body, payload_class| [ "memory.server", "127.0.0.1", "local", true, body.bytesize, payload_class ] },
        register
    end

    def playbook
      {
        document_id: "REF-0001",
        filename: "playbook-fermentacao.md",
        text: "# Playbook de fermentação natural\n\nGuia técnico da Forno & Farinha: manter o levain a 26 graus Celsius e " \
          "hidratar a farinha por 45 minutos (autólise) antes de incorporar o sal marinho.",
        tags: %w[ tipo:referencia proj:PROJ-1 ]
      }
    end

    # The P0-05 corpus (test/integration/hindsight_contract_test.rb), as the client's retain items.
    def demo_corpus
      [
        [ "SRC-0001", "Reunião semanal da padaria Forno & Farinha: decidimos renegociar o contrato de farinha orgânica com o moinho até sexta-feira. Participantes: voce, marina-demo, heitor-demo.", %w[ pessoa:marina-demo pessoa:heitor-demo proj:PROJ-1 ] ],
        [ "SRC-0002", "Decisão registrada: trocar os dois fornos elétricos da cozinha por um forno a lastro com vapor para melhorar a fermentação natural dos pães artesanais.", %w[ tipo:decisao proj:PROJ-2 ] ],
        [ "SRC-0003", "Entrega da reforma elétrica aprovada por caio-demo após vistoria do quadro trifásico; entregáveis do salão ficam prontos na próxima semana.", %w[ pessoa:caio-demo tipo:entrega proj:PROJ-2 ] ],
        [ "SRC-0004", "Sonia-demo fechou o balancete contábil de novembro e alertou sobre a variação no custo do coração de manteiga francesa para os croissants.", %w[ pessoa:sonia-demo proj:PROJ-3 ] ],
        [ "SRC-0005", "Anotação de confeitaria: marina-demo testou três receitas de brioche com fermentação lenta de 24 horas e aprovou a versão com baunilha.", %w[ pessoa:marina-demo proj:PROJ-1 ] ],
        [ "SRC-0006", "English supplier note: we scheduled a recurring flour delivery every Tuesday morning and reviewed the updated packaging specifications with the mill.", %w[ lang:en proj:PROJ-1 ] ],
        [ "SRC-0007", "English operations memo: running the deck ovens at 240C reduced baking defects and improved crust blistering across sourdough loaves.", %w[ lang:en proj:PROJ-2 ] ],
        [ "SRC-0008", "Nota en español: la reunión con los proveedores de mantequilla confirmó la producción semanal para las panaderías artesanales y el ajuste de hornos.", %w[ lang:es proj:PROJ-3 ] ],
        [ "SRC-0009", "Nota en español: revisión del corazón de la receta de masa madre y control de fermentación durante el invierno.", %w[ lang:es proj:PROJ-1 ] ]
      ].map { |document_id, content, tags| { content:, document_id:, tags: } }
    end
end
