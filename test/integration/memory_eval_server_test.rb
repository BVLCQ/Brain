require "test_helper"
require_relative "../support/memory_eval_helper"
require_relative "../support/memory_eval_server"

# What a live eval does to the development server it asks (P5-10i): a memory that is not the eval's is never touched.
class MemoryEvalServerTest < ActiveSupport::TestCase
  include MemoryEvalHelper

  setup do
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, FakeHindsight::ROOT).to_rack(@hindsight = FakeHindsight.new)
  end

  test "gives the server the eval's documents, and empties it again" do
    server.with_documents do
      assert_equal (1..9).map { "SRC-000#{it}" }, held
      assert_equal %w[ SRC-0010 ], @hindsight.knowledge_banks["brain-knowledge"].keys
    end

    assert_empty @hindsight.banks
    assert_empty @hindsight.knowledge_banks["brain-knowledge"]
  end

  test "empties it when the eval fails" do
    assert_raises(RuntimeError) { server.with_documents { raise "the eval failed" } }

    assert_empty @hindsight.banks
  end

  # The demo gives the eval's codes to its own documents.
  test "refuses a server that holds another memory, and leaves it as it is" do
    store "SRC-0001", "Ata da reunião da obra, com marina-demo e heitor-demo."

    assert_raises(MemoryEval::Server::Occupied) { server.with_documents { flunk "asked" } }
    assert_equal %w[ SRC-0001 ], held
  end

  test "refuses a server whose knowledge bank alone holds another document" do
    client.create_knowledge_bank("brain-knowledge")
    client.ingest_knowledge("brain-knowledge", [ { document_id: "SRC-0011", filename: "manual.md", text: "Manual do forno a lenha" } ])

    assert_raises(MemoryEval::Server::Occupied) { server.with_documents { flunk "asked" } }
    assert_equal %w[ SRC-0011 ], @hindsight.knowledge_banks["brain-knowledge"].keys
  end

  test "starts over on what a killed run left" do
    store "SRC-0001", MemoryEval.documents.first.content

    server.with_documents { assert_equal 9, held.size }
  end

  test "asks no port but a development Hindsight's" do
    [ nil, "", "8890", "8787", "8790", "8105", "18889", "18990", "18890 " + "x" ].each { |given| assert_raises(ArgumentError, given.inspect) { development_port(given) } }

    ask_at development_port("18893")
    assert_equal "http://127.0.0.1:18893", Brain::Extensions.memory_server_url
  end

  private
    def client = @client ||= Hindsight::Client.new
    def server = MemoryEval::Server.new(client)
    def held = @hindsight.banks.dig("brain", :documents).keys.sort

    def store(code, content)
      client.upsert_bank("brain", name: "Brain", retain_extraction_mode: "chunks", enable_observations: false)
      client.retain("brain", [ { content:, document_id: code } ])
    end
end
