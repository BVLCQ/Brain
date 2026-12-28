# The test-only `batches` extension on every point of the interface (P2-12), beside the official extensions: a registry
# of its own for the test, its models and its PT-BR strings loaded, its records' table, and its row installed. `turn_on_test_extension`
# switches it on as the owner would, so the switch the nav registry reads its number key from is recorded (O-09).
module TestExtension
  FIXTURES = Rails.root.join("test/fixtures/files/extensions")
  NAME = "batches"

  # The fixtures' own PT-BR, on the load path once: the loader refuses a round routine without the words of its step
  # (P4-12), and the tests that load the fixtures directly (the loader's, the switch's) never include this concern.
  def self.load_fixture_locales
    locales = FIXTURES.glob("*/config/locales/*.yml").map(&:to_s)
    unless (locales - I18n.load_path).empty?
      I18n.load_path.concat(locales)
      reload_texts
    end
  end

  # Rails reads its files again. The words of an extension that ships with Brain as text files are in none of them: they are told as it loads.
  def self.reload_texts
    I18n.reload!
    Brain::Extensions::Loader.new(Brain::Extensions::Registry.new).load(Rails.root.join(Brain::Extensions::OFFICIAL))
  end

  load_fixture_locales

  extend ActiveSupport::Concern

  included do
    setup :load_test_extension
    teardown :unload_test_extension
  end

  def load_test_extension
    @official_registry = Brain::Extensions.registry
    TestExtension.load_fixture_locales

    Brain::Extensions.registry = Brain::Extensions::Registry.new.tap do |registry|
      loader = Brain::Extensions::Loader.new(registry)
      loader.load(Rails.root.join(Brain::Extensions::OFFICIAL))
      loader.load(FIXTURES)
    end

    FIXTURES.glob("#{NAME}/app/models/#{NAME}/*.rb").sort.each { require it }
    FIXTURES.glob("encomendas/app/models/encomendas/*.rb").sort.each { require it }

    create_batches_table
    @test_extension = Extension.create!(name: NAME, version: "1.0.0")
  end

  def unload_test_extension
    Brain::Extensions.registry = @official_registry
    ActiveRecord::Base.connection.drop_table(:batches_batches, if_exists: true)
    Batches::Batch.reset_column_information
  end

  # Its records' table, holding the two batches its page shows (Batches::Shelf), so their codes are found by ⌘K and
  # stay findable by exact code while it is off (O-05).
  def create_batches_table
    ActiveRecord::Base.connection.create_table(:batches_batches, if_not_exists: true) do |t|
      t.string :code, null: false
      t.string :title, null: false
      t.timestamps
    end
    Batches::Batch.reset_column_information
    Batches::Shelf::LOAVES.each { Batches::Batch.insert({ code: it.code, title: it.title }, record_timestamps: true) }
  end

  def turn_on_test_extension
    Current.set(presence: "owner") { @test_extension.turn_on }
  end

  def turn_off_test_extension
    Current.set(presence: "owner") { @test_extension.turn_off }
  end
end
