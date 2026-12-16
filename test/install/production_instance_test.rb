require "test_helper"
require "open3"

# What the installer leaves is what production boots from (spec/08 §2 steps 4-5; ADR-0004): the task makes the
# credentials in the data directory, and the production app reads its secret_key_base and encryption keys from there,
# over plain HTTP on loopback. Only the preview switch keeps TLS on.
class ProductionInstanceTest < ActiveSupport::TestCase
  PROBE = <<~RUBY
    config = Rails.application.config
    puts "PROBE=" + {
      secret: Rails.application.secret_key_base.to_s.size,
      encryption: (ActiveRecord::Encryption.config.primary_key.to_s.size rescue 0),
      key_path: config.credentials.key_path.to_s,
      force_ssl: config.force_ssl,
      assume_ssl: config.assume_ssl
    }.to_json
  RUBY

  test "boots production from the credentials the install task made in the data directory, without TLS" do
    Dir.mktmpdir("brain-instance-") do |data_dir|
      env = { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => data_dir, "SECRET_KEY_BASE" => nil, "RAILS_MASTER_KEY" => nil }
      stdout, stderr, status = Open3.capture3(env, "bin/rails", "brain:install:credentials", chdir: Rails.root.to_s)
      assert status.success?, stderr
      assert_equal "created", stdout.strip

      probe = boot(env)
      assert_equal 128, probe["secret"]
      assert_equal 32, probe["encryption"]
      assert_equal File.join(data_dir, "master.key"), probe["key_path"]
      assert_equal false, probe["force_ssl"]
      assert_equal false, probe["assume_ssl"]
      refute Rails.root.join("config/master.key").exist?, "the install task wrote a key into the app"
    end
  end

  test "keeps TLS on only with the preview switch" do
    probe = boot("RAILS_ENV" => "production", "SECRET_KEY_BASE_DUMMY" => "1", "BRAIN_PREVIEW" => "1", "BRAIN_DATA_DIR" => nil)

    assert_equal true, probe["force_ssl"]
    assert_equal true, probe["assume_ssl"]
  end

  private
    def boot(env)
      stdout, stderr, status = Open3.capture3(env, "bin/rails", "runner", PROBE, chdir: Rails.root.to_s)
      assert status.success?, stderr

      JSON.parse(stdout[/^PROBE=(.*)$/, 1])
    end
end
