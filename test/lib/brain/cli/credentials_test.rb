require "test_helper"

# Where the CLI's token comes from (spec/03 §4, P4-02): never the command line; a file only its owner reads, stdin,
# BRAIN_TOKEN or the config, which `brain auth login` writes 0600. A file others may read is refused, and the config's
# token goes only to the address it was saved with.
class Brain::Cli::CredentialsTest < ActiveSupport::TestCase
  Failure = Brain::Cli::Failure
  URL = "http://127.0.0.1:3999"

  setup do
    @dir = Dir.mktmpdir("brain-cli-credentials")
    @config = File.join(@dir, "cli.json")
  end

  teardown do
    FileUtils.rm_rf(@dir)
  end

  test "reads the address and the token from a config only its owner reads" do
    write_config({ "url" => URL, "token" => "tok-da-config" })

    assert_equal [ URL, "tok-da-config" ], settings.deconstruct
  end

  test "refuses a config others may read, and says why without the token" do
    write_config({ "url" => URL, "token" => "tok-exposto" }, mode: 0o644)

    failure = assert_raises(Failure) { settings }
    assert_equal [ "insecure_credentials", 5 ], [ failure.code, failure.exit_code ]
    assert_match(/0644/, failure.message)
    assert_no_match(/tok-exposto/, failure.message)
  end

  test "refuses a config that is a link, or a group may write" do
    target = File.join(@dir, "alvo.json")
    File.write(target, JSON.generate({ "url" => URL, "token" => "tok" }))
    File.chmod(0o600, target)
    File.symlink(target, @config)
    assert_equal "insecure_credentials", assert_raises(Failure) { settings }.code

    File.unlink(@config)
    write_config({ "url" => URL, "token" => "tok" }, mode: 0o620)
    assert_equal "insecure_credentials", assert_raises(Failure) { settings }.code
  end

  # The checks read the open handle's stat: a link is refused by the open itself, and a pipe is never waited on.
  test "refuses a token file that is a link or a pipe, without waiting for a writer" do
    link = File.join(@dir, "token-link")
    File.symlink(private_file("tok"), link)
    failure = assert_raises(Failure) { settings(env: { "BRAIN_URL" => URL }, token_file: link) }
    assert_equal "insecure_credentials", failure.code
    assert_match(/não um link/, failure.message)

    pipe = File.join(@dir, "token-pipe")
    File.mkfifo(pipe, 0o600)
    failure = Timeout.timeout(5) { assert_raises(Failure) { settings(env: { "BRAIN_URL" => URL }, token_file: pipe) } }
    assert_equal "insecure_credentials", failure.code
  end

  test "refuses an empty token file as no token" do
    assert_equal "usage", assert_raises(Failure) { settings(env: { "BRAIN_URL" => URL }, token_file: private_file("")) }.code
  end

  test "refuses a config that is not a JSON object" do
    File.write(@config, "não é json")
    File.chmod(0o600, @config)
    assert_equal "usage", assert_raises(Failure) { settings }.code

    File.write(@config, "[1]")
    assert_equal "usage", assert_raises(Failure) { settings }.code
  end

  test "goes on without a config, with no token" do
    assert_equal [ URL, nil ], settings(env: { "BRAIN_URL" => URL }).deconstruct
  end

  test "sends the config's token only to the address it was saved with" do
    write_config({ "url" => "#{URL}/", "token" => "tok-da-config" })

    assert_equal "tok-da-config", settings(url: URL).token
    assert_nil settings(url: "http://127.0.0.1:4000").token
    assert_nil settings(env: { "BRAIN_URL" => "http://127.0.0.1:4000" }).token
  end

  test "takes BRAIN_TOKEN before the config, and a token file before both" do
    write_config({ "url" => URL, "token" => "tok-da-config" })
    file = private_file("tok-do-arquivo\n")

    assert_equal "tok-do-ambiente", settings(env: { "BRAIN_TOKEN" => "tok-do-ambiente" }).token
    assert_equal "tok-do-arquivo", settings(env: { "BRAIN_TOKEN" => "tok-do-ambiente" }, token_file: file).token
  end

  test "reads the token from stdin" do
    assert_equal "tok-da-entrada", settings(env: { "BRAIN_URL" => URL }, token_file: "-", stdin: StringIO.new("tok-da-entrada\n")).token
  end

  test "refuses a token file others may read, one that is missing, too long or not one token" do
    readable = private_file("tok", mode: 0o640)
    assert_equal "insecure_credentials", assert_raises(Failure) { settings(env: { "BRAIN_URL" => URL }, token_file: readable) }.code
    assert_equal "usage", assert_raises(Failure) { settings(env: { "BRAIN_URL" => URL }, token_file: File.join(@dir, "nada")) }.code
    assert_equal "usage", assert_raises(Failure) { settings(env: { "BRAIN_URL" => URL }, token_file: private_file("a" * 5000)) }.code
    assert_equal "usage", assert_raises(Failure) { settings(env: { "BRAIN_URL" => URL }, token_file: private_file("dois tokens")) }.code
    assert_equal "usage", assert_raises(Failure) { settings(env: { "BRAIN_URL" => URL }, token_file: "-", stdin: StringIO.new("tok\e[31m")) }.code
    assert_equal "usage", assert_raises(Failure) { settings(env: { "BRAIN_URL" => URL }, token_file: "-", stdin: StringIO.new("tok\u2028x")) }.code
  end

  test "refuses a token from the environment or the config that is not one line of printable text, without printing it" do
    [ "s3gr3do\nInjected: 1", "s3gr3do com espaço", "s3gr3do\e[31m" ].each do |token|
      failure = assert_raises(Failure) { settings(env: { "BRAIN_URL" => URL, "BRAIN_TOKEN" => token }) }
      assert_equal "usage", failure.code
      assert_not_includes failure.message, "s3gr3do"
    end

    write_config({ "url" => URL, "token" => "tok\r\nX: y" })
    assert_equal "usage", assert_raises(Failure) { settings }.code
  end

  test "refuses a file of another user" do
    write_config({ "url" => URL, "token" => "tok" })

    failure = assert_raises(Failure) { Brain::Cli::Credentials.new(config_path: @config, env: {}, uid: Process.uid + 1).settings }
    assert_match(/outro usuário/, failure.message)
  end

  test "names the installed Brain's address only when nothing else does" do
    called = false
    fallback = -> { called = true; "http://127.0.0.1:8790" }

    assert_equal URL, settings(env: { "BRAIN_URL" => URL }, fallback_url: fallback).url
    assert_not called
    assert_equal "http://127.0.0.1:8790", settings(fallback_url: fallback).url
  end

  private
    def settings(env: {}, url: nil, token_file: nil, stdin: StringIO.new, fallback_url: nil)
      Brain::Cli::Credentials.new(config_path: @config, env:, stdin:).settings(url:, token_file:, fallback_url:)
    end

    def write_config(config, mode: 0o600)
      File.write(@config, JSON.generate(config))
      File.chmod(mode, @config)
    end

    def private_file(text, mode: 0o600)
      path = File.join(@dir, "token-#{SecureRandom.hex(3)}")
      File.write(path, text)
      File.chmod(mode, path)
      path
    end
end
