require "test_helper"
require "yaml"

class HindsightComposeTest < ActiveSupport::TestCase
  COMPOSE_PATH = Rails.root.join("config/brain/hindsight/compose.yaml")
  FULL_COMPOSE_PATH = Rails.root.join("config/brain/hindsight/compose.full.yaml")

  test "pins Hindsight by OCI digest and isolates Brain 3 from Brain 2" do
    compose = YAML.safe_load_file(COMPOSE_PATH)
    service = compose.dig("services", "hindsight")

    assert_equal "brain3-memory", compose["name"]
    assert_equal "brain3-hindsight", service["container_name"]
    assert_match %r{ghcr\.io/vectorize-io/hindsight@sha256:[0-9a-f]{64}}, service["image"]

    ports = service.fetch("ports")
    assert ports.all? { |p| p.start_with?("127.0.0.1:") }, "All published ports must bind to loopback"
    refute ports.any? { |p| p.include?(":8888:8888") }, "Default port must not collide with Brain 2's 8888"

    env = service.fetch("environment")
    assert_equal "portuguese", env["HINDSIGHT_API_TEXT_SEARCH_EXTENSION_NATIVE_LANGUAGE"]
    assert_equal "${HINDSIGHT_API_KB_EMBEDDINGS_PROVIDER:-text}", env["HINDSIGHT_API_KB_EMBEDDINGS_PROVIDER"]
    assert_equal "${HINDSIGHT_API_RERANKER_PROVIDER:-rrf}", env["HINDSIGHT_API_RERANKER_PROVIDER"]
    assert_equal "false", env["HINDSIGHT_ENABLE_CP"]
    assert_equal "brain3-hindsight", env["HINDSIGHT_API_WORKER_ID"]

    volumes = compose.fetch("volumes").keys
    assert_includes volumes, "brain3-hindsight-data"
    assert_includes volumes, "brain3-hindsight-auth"
    refute_includes volumes, "hindsight-data"
  end

  test "keeps full-mode override free of literal credentials" do
    full = YAML.safe_load_file(FULL_COMPOSE_PATH)
    env = full.dig("services", "hindsight", "environment")

    assert_equal "${HINDSIGHT_API_SKIP_LLM_VERIFICATION:-false}", env["HINDSIGHT_API_SKIP_LLM_VERIFICATION"]
    assert_equal "true", env["HINDSIGHT_API_ENABLE_DRY_RUN_EXTRACT"]
  end
end
