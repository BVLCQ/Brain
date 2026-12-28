require "test_helper"

class CredentialTest < ActiveSupport::TestCase
  SECRET = "demo-credential-value-0001" # secret-scan: allow

  test "encrypts the value at rest" do
    credential = Credential.create!(key: "llm", value: SECRET)
    stored = Credential.connection.select_value("SELECT value FROM credentials WHERE id = #{credential.id}")

    assert credential.encrypted_attribute?(:value)
    assert_not_includes stored, SECRET
    assert_equal SECRET, credential.reload.value
  end

  test "never shows the value through as_json" do
    credential = Credential.create!(key: "llm", value: SECRET)

    [ credential.as_json, credential.as_json(only: :value), credential.as_json(methods: :value), credential.to_json,
      credential.serializable_hash ].each do |serialized|
      assert_not_includes serialized.to_s, SECRET
    end
    assert_equal "llm", credential.as_json["key"]
  end

  test "never shows the value through inspect" do
    credential = Credential.create!(key: "llm", value: SECRET)

    assert_not_includes credential.inspect, SECRET
    assert_includes credential.inspect, "[FILTERED]"
    assert_not_includes credential.pretty_inspect, SECRET
  end

  test "never writes the value to the logs" do
    log = StringIO.new
    logger, ActiveRecord::Base.logger = ActiveRecord::Base.logger, ActiveSupport::Logger.new(log)

    credential = Credential.create!(key: "llm", value: SECRET)
    credential.update!(value: "#{SECRET}-2")
    Credential.find_by(key: "llm")

    assert_includes log.string, "credentials"
    assert_not_includes log.string, SECRET
  ensure
    ActiveRecord::Base.logger = logger
  end

  test "filters the whole of it from request parameters, a key sent in its group's place too" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    [ { "key" => "llm", "value" => SECRET }, { "outro" => SECRET }, SECRET, [ SECRET ] ].each do |sent|
      assert_equal({ "credential" => "[FILTERED]" }, filter.filter("credential" => sent))
    end
  end

  test "requires a unique key and a value" do
    Credential.create!(key: "github", value: SECRET)

    assert_not Credential.new(key: "github", value: SECRET).valid?
    assert_not Credential.new(key: "", value: SECRET).valid?
    assert_not Credential.new(key: "GitHub Token", value: SECRET).valid?
    assert_not Credential.new(key: "hub", value: "").valid?
  end

  test "tells which keys are set without reading a value" do
    Credential.create!(key: "memory.llm", value: SECRET)
    log = StringIO.new
    logger, ActiveRecord::Base.logger = ActiveRecord::Base.logger, ActiveSupport::Logger.new(log)

    assert_equal Set["memory.llm"], Credential.defined_among(%w[ memory.llm memory.embeddings ])
    assert_empty Credential.defined_among([])
    assert_match(/SELECT "credentials"."key"/, log.string)
    assert_no_match(/"credentials"."value"/, log.string)
  ensure
    ActiveRecord::Base.logger = logger
  end
end
