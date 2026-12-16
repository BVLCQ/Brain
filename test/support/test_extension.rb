# The test-only `batches` extension on every point of the interface (P2-12), beside the official extensions: a registry
# of its own for the test, its models and its PT-BR strings loaded, and its row installed. `turn_on_test_extension`
# switches it on as the owner would, so the switch the nav registry reads its number key from is recorded (O-09).
module TestExtension
  FIXTURES = Rails.root.join("test/fixtures/files/extensions")
  NAME = "batches"

  extend ActiveSupport::Concern

  included do
    setup :load_test_extension
    teardown :unload_test_extension
  end

  def load_test_extension
    @official_registry = Brain::Extensions.registry
    Brain::Extensions.registry = Brain::Extensions::Registry.new.tap do |registry|
      loader = Brain::Extensions::Loader.new(registry)
      loader.load(Rails.root.join(Brain::Extensions::OFFICIAL))
      loader.load(FIXTURES)
    end

    FIXTURES.glob("#{NAME}/app/models/#{NAME}/*.rb").sort.each { require it }
    locales = FIXTURES.glob("#{NAME}/config/locales/*.yml").map(&:to_s)
    unless (locales - I18n.load_path).empty?
      I18n.load_path.concat(locales)
      I18n.reload!
    end

    @test_extension = Extension.create!(name: NAME, version: "1.0.0")
  end

  def unload_test_extension
    Brain::Extensions.registry = @official_registry
  end

  def turn_on_test_extension
    Current.set(presence: "owner") { @test_extension.turn_on }
  end

  def turn_off_test_extension
    Current.set(presence: "owner") { @test_extension.turn_off }
  end
end
