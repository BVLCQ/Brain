require "test_helper"

# The Extension row (spec/02 §7): kind, version, pin and digest, the switch, the state saved across updates and the
# last error.
class ExtensionTest < ActiveSupport::TestCase
  test "starts off, with an empty saved state" do
    extension = Extension.new(name: "batches", version: "1.0.0")

    assert extension.valid?, extension.errors.full_messages.to_sentence
    assert_equal "official", extension.kind
    assert_not extension.enabled
    assert_equal({}, extension.saved_state)
    assert_nil extension.last_error
  end

  test "takes each kind of extension" do
    %w[ official declarative native_local ].each { |kind| assert Extension.new(name: "batches", version: "1.0.0", kind:).valid?, kind }
    [ nil, "community", "Official" ].each { |kind| assert_not Extension.new(name: "batches", version: "1.0.0", kind:).valid?, kind.inspect }
  end

  test "refuses a malformed name, version, pin or digest" do
    [ nil, "", "Batches", "batch-es", "batches\u2028" ].each do |name|
      assert_not Extension.new(name:, version: "1.0.0").valid?, name.inspect
    end
    [ nil, "1.0", "v1.0.0" ].each { |version| assert_not Extension.new(name: "batches", version:).valid?, version.inspect }

    assert Extension.new(name: "batches", version: "1.0.0", pinned_commit: "a" * 40, content_digest: "sha256:#{"b" * 64}").valid?
    assert_not Extension.new(name: "batches", version: "1.0.0", pinned_commit: "a" * 39).valid?
    assert_not Extension.new(name: "batches", version: "1.0.0", pinned_commit: "main").valid?
    assert_not Extension.new(name: "batches", version: "1.0.0", content_digest: "b" * 64).valid?
    assert_not Extension.new(name: "batches", version: "1.0.0", saved_state: [ "on" ]).valid?
  end

  test "keeps one row per extension" do
    Extension.create!(name: "batches", version: "1.0.0")

    assert_not Extension.new(name: "batches", version: "1.1.0").valid?
  end

  test "finds its manifest while the extension is loaded" do
    official, Brain::Extensions.registry = Brain::Extensions.registry, Brain::Extensions::Registry.new
    manifest = Brain::Extensions.registry.add(Brain::Extensions::Manifest.parse("name" => "batches", "version" => "1.0.0",
      "requires_brain" => ">=3.0 <4"))

    assert_equal manifest, Extension.new(name: "batches", version: "1.0.0").manifest
    assert_nil Extension.new(name: "loaves", version: "1.0.0").manifest
  ensure
    Brain::Extensions.registry = official
  end
end
