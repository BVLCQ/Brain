require "test_helper"
require "yaml"

class HindsightComposeTest < ActiveSupport::TestCase
  COMPOSE_PATH = Rails.root.join("config/brain/hindsight/compose.yaml")
  FULL_COMPOSE_PATH = Rails.root.join("config/brain/hindsight/compose.full.yaml")
  DEV_COMPOSE_PATH = Rails.root.join("config/brain/hindsight/compose.dev.yaml")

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
    # P5-09b: Brain folds the server's record of its model calls into its own usage table once a day, so the
    # month no longer needs the server to keep it: the retention variable stays at the server's default (one
    # day), and the compose file pins none.
    assert_not env.key?("HINDSIGHT_API_LLM_TRACE_RETENTION_DAYS")

    volumes = compose.fetch("volumes").keys
    assert_includes volumes, "brain3-hindsight-data"
    assert_includes volumes, "brain3-hindsight-auth"
    refute_includes volumes, "hindsight-data"
  end

  # P5-01: bin/memory-dev's Hindsight sits beside the installed Brain's: Compose prefixes volumes with the project, not
  # `container_name`, so the development override gives the container a name of its own.
  test "gives development's container a name of its own, never the installed Brain's or Brain 2's" do
    dev = YAML.safe_load_file(DEV_COMPOSE_PATH).dig("services", "hindsight")

    assert_equal "brain-dev-hindsight", dev["container_name"]
    assert_not_includes [ "brain3-hindsight", "hindsight" ], dev["container_name"]
    assert_equal "no", dev["restart"]
    assert_equal "brain-dev-hindsight", dev.dig("environment", "HINDSIGHT_API_WORKER_ID")
    assert_nil YAML.safe_load_file(DEV_COMPOSE_PATH)["volumes"], "the volumes stay the project's own, prefixed by its name"
  end

  # #406: an empty memory beside the one an earlier version left. The same two mounts, other volumes, and nothing else changed.
  test "puts a memory started over in volumes of its own, named by the runtime and never by a default" do
    fresh = YAML.safe_load_file(Memory::Runtime::Compose::FRESH_FILE)
    first = YAML.safe_load_file(COMPOSE_PATH)

    assert_equal %w[ volumes ], fresh.keys
    assert_equal first.fetch("volumes").keys, fresh.fetch("volumes").keys
    assert_equal first.fetch("volumes").keys, Memory::Runtime::Compose::FIRST_VOLUMES
    assert_equal %w[ ${BRAIN_HINDSIGHT_DATA_VOLUME:?} ${BRAIN_HINDSIGHT_AUTH_VOLUME:?} ], fresh.fetch("volumes").values.map { it["name"] }
    assert_equal [ first.fetch("volumes").keys.first, "/home/hindsight/.pg0" ], first.dig("services", "hindsight", "volumes").first.split(":")
  end

  test "keeps full-mode override free of literal credentials" do
    full = YAML.safe_load_file(FULL_COMPOSE_PATH)
    env = full.dig("services", "hindsight", "environment")

    assert_equal "${HINDSIGHT_API_SKIP_LLM_VERIFICATION:-false}", env["HINDSIGHT_API_SKIP_LLM_VERIFICATION"]
    assert_equal "true", env["HINDSIGHT_API_ENABLE_DRY_RUN_EXTRACT"]
  end

  # P5-04 (issue #83): every HINDSIGHT_API_* variable the Core writes must reach the container, not only those the
  # Compose files have a `${…}` placeholder for, and with the file's value, not a Compose default.
  test "puts every variable of the memory env file in the container, for every provider in the catalog" do
    extensions(:hindsight).update!(enabled: true)
    MemorySetup::Catalog.slots.each { Credential.create!(key: MemorySetup.credential_key(it), value: "chave-#{it}-demo") }

    MemorySetup::Catalog::VENDORS.each do |vendor|
      slot = Slot.new(provider: vendor.name, base_url: vendor.base_url || (vendor.custom? ? "https://api.forno-demo.com/v1" : nil),
        model: vendor.model || "modelo-demo", local: vendor.local)
      mode = vendor.slot == "llm" ? "full" : "embed"
      slots = { "embeddings" => LOCAL_EMBEDDINGS, "reranker" => NO_RERANKER }.merge(vendor.slot => slot)
      models = mode == "full" ? MemorySetup::OPERATIONS.to_h { [ it, "modelo-#{it}-demo" ] } : {}

      Dir.mktmpdir("memory-env") do |dir|
        file = Memory::EnvFile.new(setup: StaticSetup.new(Setup.new(mode:, slots:, models:)), path: Pathname(dir).join(Memory::EnvFile::FILE_NAME))
        written = env_file_variables(file.write)
        container = container_environment(file, full: mode == "full")

        assert_not_empty written, "#{vendor.slot} #{vendor.name}"
        written.each do |name, value|
          assert_equal value, container[name], "#{vendor.slot} #{vendor.name}: #{name} must reach the container"
        end
      end
    end
  end

  test "points an anthropic full setup at Anthropic, not LM Studio, with its cohere embeddings and keys" do
    extensions(:hindsight).update!(enabled: true)
    acting_as(:owner) do
      MemorySetup.current.configure(mode: "full",
        slots: { llm: { provider: "anthropic", key: "chave-llm-demo" }, embeddings: { provider: "cohere", key: "chave-vetores-demo" } })
    end

    Dir.mktmpdir("memory-env") do |dir|
      file = Memory::EnvFile.new(path: Pathname(dir).join(Memory::EnvFile::FILE_NAME))
      file.write
      container = container_environment(file, full: true)

      assert_equal "anthropic", container["HINDSIGHT_API_LLM_PROVIDER"]
      assert_equal "claude-haiku-5-5", container["HINDSIGHT_API_LLM_MODEL"]
      assert_equal "chave-llm-demo", container["HINDSIGHT_API_LLM_API_KEY"]
      assert_not container.key?("HINDSIGHT_API_LLM_BASE_URL"), "a vendor SDK must get no endpoint, not LM Studio's"
      assert_equal "cohere", container["HINDSIGHT_API_EMBEDDINGS_PROVIDER"]
      assert_equal "embed-multilingual-v3.0", container["HINDSIGHT_API_EMBEDDINGS_COHERE_MODEL"]
      assert_equal "chave-vetores-demo", container["HINDSIGHT_API_EMBEDDINGS_COHERE_API_KEY"]
    end
  end

  private
    Setup = Brain::Extensions::MemoryProvider::Setup
    Slot = Brain::Extensions::MemoryProvider::Slot
    LOCAL_EMBEDDINGS = Slot.new(provider: "local", base_url: "http://host.docker.internal:1234/v1", model: "text-embedding-bge-m3", local: true)
    NO_RERANKER = Slot.new(provider: "off", base_url: nil, model: nil, local: true)

    # A setup whose every slot runs, as Memory::EnvFile reads it.
    StaticSetup = Struct.new(:snapshot) do
      def runs?(_slot) = true
    end

    def env_file_variables(path)
      path.exist? ? path.readlines(chomp: true).to_h { it.split("=", 2) } : {}
    end

    # What Compose hands the container, as `docker compose <compose_arguments> -f compose.yaml [-f compose.full.yaml]`
    # renders it: `${…}` placeholders filled from `--env-file`, later files' `environment:` over earlier ones (`!reset`
    # drops a key), and `environment:` over the service's `env_file:`, read from `--project-directory`.
    def container_environment(file, full:)
      arguments = file.compose_arguments.each_slice(2).to_h
      placeholders = env_file_variables(Pathname(arguments.fetch("--env-file")))
      services = [ COMPOSE_PATH, (FULL_COMPOSE_PATH if full) ].compact.map { YAML.safe_load_file(it).dig("services", "hindsight") }

      environment = services.reduce({}) { |merged, service| merged.merge(service.fetch("environment", {})) }.compact
      from_files = services.flat_map { Array(it["env_file"]) }.reduce({}) do |merged, entry|
        entry = { "path" => entry } if entry.is_a?(String)
        merged.merge(env_file_variables(Pathname(arguments.fetch("--project-directory", COMPOSE_PATH.dirname.to_s)).join(entry.fetch("path"))))
      end

      from_files.merge(environment.transform_values { interpolate(it.to_s, placeholders) })
    end

    def interpolate(value, variables)
      value.gsub(/\$\{(\w+)(?::-([^}]*))?\}/) { variables[$1].presence || $2.to_s }
    end
end
