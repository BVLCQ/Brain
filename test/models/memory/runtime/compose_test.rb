require "test_helper"

# One Compose project's arguments and environment (P5-01, spec/05 §1, ADR-0004 §4): its own project and files on every
# call, the image by digest, a loopback port none of the owner's services hold, and an environment built here, so
# nothing of Brain's own reaches Compose's `${…}` and from there the container.
class Memory::Runtime::ComposeTest < ActiveSupport::TestCase
  DIGEST = "ghcr.io/vectorize-io/hindsight@sha256:#{"a" * 64}"

  test "names its project, its folder, its env file and its files by absolute path on every call" do
    compose = compose_with(env_file: "/dados/memory.env")

    assert_equal [ "compose", "-p", "brain3-memory", "--project-directory", "/dados", "--env-file", "/dados/memory.env",
      "-f", Memory::Runtime::Compose::FILE.to_s, "ps" ], compose.arguments("ps")
    assert Memory::Runtime::Compose::FILE.absolute?
  end

  test "pins the image compose.yaml pins, by digest" do
    assert_match Memory::Runtime::Compose::IMAGE, Memory::Runtime::Compose::PINNED_IMAGE
    assert_includes Memory::Runtime::Compose::FILE.read, "BRAIN_HINDSIGHT_IMAGE:-#{Memory::Runtime::Compose::PINNED_IMAGE}}"
    assert_equal Memory::Runtime::Compose::PINNED_IMAGE, compose_with.environment["BRAIN_HINDSIGHT_IMAGE"]
  end

  test "refuses a floating tag or any image that is not Hindsight's by digest" do
    [ "ghcr.io/vectorize-io/hindsight:latest", "ghcr.io/vectorize-io/hindsight:1.3.0-slim", "ghcr.io/outro/hindsight@sha256:#{"a" * 64}",
      "ghcr.io/vectorize-io/hindsight@sha256:#{"a" * 63}", "#{DIGEST}\n", nil ].each do |image|
      assert_raises(ArgumentError, image.inspect) { compose_with(image:) }
    end
  end

  test "refuses the owner's services' ports and any port outside the unprivileged range" do
    [ 8888, 8790, 8787, 8105, 1234, 9999, 3000, 3001, 3002, 80, 0, 70_000, "8890", nil ].each do |port|
      assert_raises(ArgumentError, port.inspect) { compose_with(port:) }
    end
    assert_equal "8891", compose_with(port: 8891).environment["BRAIN_HINDSIGHT_PORT"]
  end

  test "builds its environment from nothing of Brain's: no key, no secret, no image or port of its own" do
    planted = {
      "HINDSIGHT_API_LLM_API_KEY" => "chave-vazada-demo", "SECRET_KEY_BASE" => "segredo-demo", "RAILS_MASTER_KEY" => "mestra-demo",
      "BRAIN_HINDSIGHT_IMAGE" => "ghcr.io/vectorize-io/hindsight:latest", "BRAIN_HINDSIGHT_PORT" => "8888",
      "DOCKER_HOST" => "ssh://forno-demo", "OPENAI_API_KEY" => "chave-demo"
    }
    with_env(planted) do
      environment = compose_with.environment

      # A Linux host may set XDG_RUNTIME_DIR, which rootless Docker needs, and is passed on.
      assert_equal %w[ BRAIN_HINDSIGHT_IMAGE BRAIN_HINDSIGHT_PORT HOME LANG PATH ], (environment.keys - %w[ XDG_RUNTIME_DIR ]).sort
      assert_equal Memory::Runtime::Compose::PINNED_IMAGE, environment["BRAIN_HINDSIGHT_IMAGE"]
      assert_equal "8890", environment["BRAIN_HINDSIGHT_PORT"]
      assert_empty environment.values & planted.values
    end
  end

  test "passes on a local Docker socket and the runtime folder rootless Docker needs, never another machine's socket" do
    with_env("DOCKER_HOST" => "unix:///run/user/1000/docker.sock", "XDG_RUNTIME_DIR" => "/run/user/1000") do
      environment = compose_with.environment

      assert_equal "unix:///run/user/1000/docker.sock", environment["DOCKER_HOST"]
      assert_equal "/run/user/1000", environment["XDG_RUNTIME_DIR"]
    end
    [ "tcp://docker-demo:2375", "ssh://forno-demo", "unix://relative" ].each do |host|
      with_env("DOCKER_HOST" => host) { assert_not compose_with.environment.key?("DOCKER_HOST"), host }
    end
  end

  private
    def compose_with(image: Memory::Runtime::Compose::PINNED_IMAGE, port: 8890, env_file: nil)
      Memory::Runtime::Compose.new(project: "brain3-memory", directory: "/dados", files: [ Memory::Runtime::Compose::FILE ],
        port:, image:, env_file:, home: "/Users/voce-demo", path: "/usr/bin:/bin")
    end

    def with_env(values)
      saved = values.keys.index_with { ENV[it] }
      values.each { |name, value| ENV[name] = value }
      yield
    ensure
      saved.each { |name, value| value.nil? ? ENV.delete(name) : ENV[name] = value }
    end
end
