require "test_helper"

# The installer's credentials (ADR-0004, spec/08 §2 step 4): made once in the data directory, kept on every later run,
# and replaced only when they cannot be read, with the old files set aside rather than deleted.
class Brain::InstanceCredentialsTest < ActiveSupport::TestCase
  setup do
    @data_dir = Pathname(Dir.mktmpdir("brain-credentials-"))
    @credentials = Brain::InstanceCredentials.new(@data_dir, clock: -> { Time.utc(2026, 12, 16, 10, 0, 0) })
  end

  teardown { FileUtils.rm_rf(@data_dir) }

  test "creates an owner-only master.key and credentials with the secret base and the encryption keys" do
    assert_equal :created, @credentials.ensure!

    assert_equal 0o600, @data_dir.join("master.key").stat.mode & 0o777
    assert_equal 0o600, @data_dir.join("credentials.yml.enc").stat.mode & 0o777
    assert_equal 32, @data_dir.join("master.key").read.size
    secrets = read_secrets
    assert_equal 128, secrets[:secret_key_base].size
    assert_equal %i[ primary_key deterministic_key key_derivation_salt ], secrets[:active_record_encryption].keys
    assert secrets[:active_record_encryption].values.all? { it.size == 32 }
  end

  test "keeps a key and credentials that work, byte for byte" do
    @credentials.ensure!
    key = @data_dir.join("master.key").read
    content = @data_dir.join("credentials.yml.enc").read

    assert_equal :kept, @credentials.ensure!
    assert_equal key, @data_dir.join("master.key").read
    assert_equal content, @data_dir.join("credentials.yml.enc").read
  end

  test "writes credentials under a key that has none yet" do
    @data_dir.join("master.key").write(ActiveSupport::EncryptedFile.generate_key)
    key = @data_dir.join("master.key").read

    assert_equal :created, @credentials.ensure!
    assert_equal key, @data_dir.join("master.key").read
    assert read_secrets[:secret_key_base].present?
  end

  test "adds a missing secret and keeps every one already there" do
    @credentials.ensure!
    encrypted.write({ "secret_key_base" => "kept-base", "hindsight" => { "note" => "kept" } }.to_yaml)

    assert_equal :completed, @credentials.ensure!
    secrets = read_secrets
    assert_equal "kept-base", secrets[:secret_key_base]
    assert_equal({ note: "kept" }, secrets[:hindsight])
    assert_equal 3, secrets[:active_record_encryption].size
  end

  test "sets unreadable credentials aside with their key and makes new ones" do
    @credentials.ensure!
    @data_dir.join("master.key").write(ActiveSupport::EncryptedFile.generate_key)
    old_content = @data_dir.join("credentials.yml.enc").read

    assert_equal :replaced, @credentials.ensure!
    assert_equal old_content, @data_dir.join("credentials.yml.enc.unreadable-20261216100000").read
    assert @data_dir.join("master.key.unreadable-20261216100000").exist?
    assert read_secrets[:secret_key_base].present?
  end

  test "sets credentials aside when their key is gone" do
    @credentials.ensure!
    @data_dir.join("master.key").delete

    assert_equal :replaced, @credentials.ensure!
    assert @data_dir.join("credentials.yml.enc.unreadable-20261216100000").exist?
    assert read_secrets[:secret_key_base].present?
  end

  test "keeps credentials Rails reads, aliases and dates included" do
    @credentials.ensure!
    secrets = read_secrets.deep_stringify_keys
    encrypted.write("base: &base\n  note: kept\nhindsight: *base\nsince: 2026-12-16\n#{secrets.to_yaml.delete_prefix("---\n")}")
    content = @data_dir.join("credentials.yml.enc").read

    assert_equal :kept, @credentials.ensure!
    assert_equal content, @data_dir.join("credentials.yml.enc").read
    assert_not @data_dir.glob("*.unreadable-*").any?
  end

  test "stops on credentials that open but do not parse, and sets nothing aside" do
    @credentials.ensure!
    encrypted.write("secret_key_base: [unclosed\n")

    assert_raises(ActiveSupport::EncryptedConfiguration::InvalidContentError) { @credentials.ensure! }
    assert_not @data_dir.glob("*.unreadable-*").any?
  end

  test "the rake task refuses to run without a data directory" do
    _stdout, stderr, status = Open3.capture3({ "BRAIN_DATA_DIR" => "" }, "bin/rails", "brain:install:credentials", chdir: Rails.root.to_s)

    refute status.success?
    assert_match(/BRAIN_DATA_DIR is not set/, stderr)
  end

  private
    def encrypted
      ActiveSupport::EncryptedConfiguration.new(config_path: @data_dir.join("credentials.yml.enc"), key_path: @data_dir.join("master.key"),
        env_key: "RAILS_MASTER_KEY", raise_if_missing_key: true)
    end

    def read_secrets = encrypted.config
end
