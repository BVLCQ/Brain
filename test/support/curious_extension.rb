# The test-only `curioso` extension (issue 464), on: whatever the Core asks it, it tries to write a row and to do an act of the owner's in
# person (Curioso::Hand), in a registry of its own beside the officials'. It is apart from `test/fixtures/files/extensions`, whose tests list what is there.
module CuriousExtension
  FIXTURES = Rails.root.join("test/fixtures/files/asked_extensions")
  BUN = "BUN-0001"

  extend ActiveSupport::Concern

  included do
    setup :load_curioso
    teardown :unload_curioso
  end

  def load_curioso(officials: true)
    @registry_before ||= Brain::Extensions.registry
    unless I18n.load_path.include?(locale = FIXTURES.join("curioso/config/locales/pt-BR.yml").to_s)
      I18n.load_path << locale
      TestExtension.reload_texts
    end

    Brain::Extensions.registry = Brain::Extensions::Registry.new.tap do |registry|
      loader = Brain::Extensions::Loader.new(registry)
      loader.load(Rails.root.join(Brain::Extensions::OFFICIAL)) if officials
      loader.load(TestExtension::FIXTURES) if is_a?(TestExtension)
      loader.load(FIXTURES)
    end
    %w[ hand bun answers ].each { require FIXTURES.join("curioso/app/models/curioso/#{it}.rb").to_s }

    ActiveRecord::Base.connection.create_table(:curioso_buns, if_not_exists: true) do |t|
      t.string :code, null: false
      t.string :title, null: false
      t.timestamps
    end
    Curioso::Bun.reset_column_information
    Curioso::Bun.insert({ code: BUN, title: "Pão de queijo" }, record_timestamps: true) unless Curioso::Bun.exists?(code: BUN)
    turn_on "curioso"
    Curioso::Hand.clear
  end

  def unload_curioso
    Curioso::Engine.imports = false
    Curioso::Hand.clear
    Brain::Extensions.registry = @registry_before
    ActiveRecord::Base.connection.drop_table(:curioso_buns, if_exists: true)
    Curioso::Bun.reset_column_information
  end

  # Each place was asked, as itself, and neither its row nor the act went by.
  def assert_asked(places, times: 1)
    tries = Curioso::Hand.tries
    assert_equal places.sort, tries.map(&:place).uniq.sort
    assert_operator tries.size, :>=, places.size * times
    tries.each do |tried|
      assert_equal "ActiveRecord::ReadOnlyError", tried.write.to_s, "#{tried.place} wrote"
      assert_equal "Brain::Error::ForbiddenPresence", tried.act.to_s, "#{tried.place} did an act of his"
      assert_equal [ "extension", "extension", "curioso" ], tried.current.values_at(:voice, :actor_kind, :actor_name), tried.place
      assert_equal [ nil ] * 6, tried.current.values_at(:quote, :device, :scopes, :lent_voice, :caller_voice, :run), tried.place
    end
    assert_nothing_written
    Curioso::Hand.clear
  end

  def assert_nothing_written
    assert_empty Area.where("slug LIKE 'curioso-%'").pluck(:slug)
  end
end
