require "test_helper"

# PT-BR in locale files only (B-11): every key the code asks for is in pt-BR, every pt-BR key is asked for somewhere,
# and no value is empty (docs/engineering/testing.md §5). A raw key on screen is a bug.
#
# "Asked for" is read from the code, not run: a key is in use when the code names it (`t("tasks.board.title")`, a lazy
# `t(".title")` in its view, a parent it reads whole), or when the code names its parent and its own name appears as
# data (`I18n.t(level, scope: "planning.health.levels")` over Health::LEVELS, `"autonomy.refusals.#{kind}.#{voice}"`).
class LocalesTest < ActiveSupport::TestCase
  LOCALE = :"pt-BR"
  LOCALE_FILES = %w[ config/locales/pt-BR.yml config/locales/pt-BR/*.yml extensions/*/config/locales/pt-BR.yml ].freeze
  CODE = %w[
    app/**/*.{rb,erb,jbuilder,js}
    lib/**/*.{rb,rake}
    config/**/*.rb
    extensions/*/app/**/*.{rb,erb,jbuilder,js}
    extensions/*/lib/**/*.{rb,rake}
  ].freeze

  # Keys a task still to come will ask for; each names its task, and the entry goes once the code asks.
  PENDING = {}.freeze

  # Rails reads `support.array` itself (to_sentence), and Active Record's messages by the symbol a model adds.
  FRAMEWORK = /\Asupport\./
  ACTIVE_RECORD = /\Aactiverecord\./
  # A hash of these keys is one pluralised value.
  PLURAL_KEYS = %w[ zero one two few many other ].freeze
  # Refusable builds its scope from the model's name ("#{model_name.collection}.refusals"), so the parent never appears
  # as a literal: a key there is in use when its own name is.
  BUILT_SCOPES = /\.refusals\z/
  # DoorSetting composes an extension door's words as "#{extension}.doors.#{door}.name|does|not_yet" (P4-12, P6-01a, P6-10), from the
  # declarations the loader registered — the code never names one literally.
  EXTENSION_DOORS = /\A[a-z][a-z0-9_]*\.doors\.[a-z][a-z0-9_]*\.(?:name|does|not_yet)\z/

  # Keys built from an event's own data, whose names are no word of the code: an irreversible act's reason is under the
  # action the event records (`access_token_revoked`; undoable_test asks that each declaration has its own, and no other),
  # and so is what is said of one undone on another page (`elsewhere`, which undoable_test asks the same of),
  # as is its line in the activity (activity_lines_test asks the same of every action, and words each particular a line
  # names in `missing`, or in `missing_in` the action's own word for it), and an event's record is under its model's name (`DoorSetting`, `door_setting`).
  BUILT_FROM_EVENTS = /\A(?:events\.undo\.(?:irreversible|elsewhere)\.|activities\.actions\.|activities\.missing\.|activities\.missing_in\.|activities\.records\.door_setting\z)/

  LITERAL_KEY = /(?<![\w.])(?:I18n\.)?(?:t|translate)\(?\s*["'](\.?[a-z0-9_][\w.-]*)["']/
  INTERPOLATED_KEY = /(?<![\w.])(?:I18n\.)?(?:t|translate)\(?\s*["'](\.?(?:[a-z0-9_][\w-]*\.)*)#\{/
  INTERPOLATED_STRING = /["']((?:[a-z0-9_][\w-]*\.)+)#\{/
  SCOPE = /\bscope:\s*["']([a-z0-9_][\w.-]*)["']/

  test "finds in pt-BR every key the code asks for" do
    missing = code_files.flat_map do |path|
      literal_keys(path).reject { |key| resolve(key, path) }.map { "#{relative(path)}: #{it}" }
    end

    assert_empty missing.uniq, "keys the code asks for that #{LOCALE} lacks"
  end

  test "asks for every pt-BR key somewhere" do
    unused = locale_keys.keys.reject { used?(it) } - PENDING.keys

    assert_empty unused, "#{LOCALE} keys no code asks for: use them or delete them"
  end

  test "keeps pending only the keys still unused" do
    assert_empty PENDING.keys.select { used?(it) || !locale_keys.key?(it) }, "pending keys the code asks for now, or gone"
  end

  test "gives every pt-BR key a value" do
    empty = locale_keys.select { |_, value| value.blank? }.keys

    assert_empty empty, "#{LOCALE} keys with an empty value"
  end

  # YAML keeps the last of two and says nothing: the first one's screen would show the other's words.
  test "writes no key twice in one place" do
    assert_empty Rails.root.glob("{config,extensions/*/config}/locales/**/*.yml").flat_map { |file| repeated(Psych.parse_file(file)).map { "#{file.basename}: #{it}" } }
    assert_equal %w[ a.b ], repeated(Psych.parse("a:\n  b: 1\n  c: 2\n  b: 3\n"))
  end

  test "flags a key nobody asks for and a key the locale lacks" do
    assert_not used?("layouts.shell.sidebar.nobody_asks_for_this")
    assert_not used?("activities.verbs_nobody_asks_for")
    assert used?("nav.entries.inicio")
    assert used?("planning.health.levels.em-risco")
    assert used?("health.checks.originals.missing")
    assert_nil resolve("layouts.shell.sidebar.nobody_asks_for_this", Rails.root.join("lib/nav.rb"))
  end

  test "reads lazy keys from the view's own path" do
    assert_equal "styleguides.show.title", lazy_key(".title", Rails.root.join("app/views/styleguides/show.html.erb"))
    assert_equal "styleguides.sections.botoes.primary",
      lazy_key(".primary", Rails.root.join("app/views/styleguides/sections/_botoes.html.erb"))
    assert_equal "layouts.shell.sidebar.theme", lazy_key(".theme", Rails.root.join("app/views/layouts/shell/_sidebar.html.erb"))
  end

  private
    def repeated(node, path = [])
      return node.children.to_a.flat_map { repeated(it, path) } unless node.is_a?(Psych::Nodes::Mapping)

      pairs = node.children.each_slice(2).map { |key, value| [ [ *path, key.value ], value ] }
      pairs.map(&:first).tally.select { |_key, times| times > 1 }.keys.map { it.join(".") } + pairs.flat_map { |key, value| repeated(value, key) }
    end

    # The full keys a file names literally, relative keys resolved by the file's own scope when it has one.
    def resolved_literals
      @resolved_literals ||= code_files.flat_map { |path| literal_keys(path).filter_map { resolve(it, path) } }.to_set
    end

    def literal_keys(path)
      path.read.scan(LITERAL_KEY).flatten.reject { it.end_with?(".") }.map { it.start_with?(".") ? lazy_key(it, path) : it }.compact
    end

    # A relative key under the file's own scope first: brain2_import's report asks for t("tasks") in its scope, not the
    # top-level tasks tree.
    def resolve(key, path)
      [ *scopes(path).map { "#{it}.#{key}" }, key ].find { I18n.exists?(it, LOCALE) }
    end

    def scopes(path)
      path.read.scan(SCOPE).flatten
    end

    # Rails' lazy lookup: app/views/tasks/_card.html.erb's t(".title") is tasks.card.title.
    def lazy_key(key, path)
      if (view = relative(path)[%r{\A(?:extensions/[^/]+/)?app/views/(.+?)\.[a-z]+(?:\.[a-z]+)?\z}, 1])
        [ view.tr("/", ".").gsub(/(\A|\.)_/, '\1'), key.delete_prefix(".") ].reject(&:empty?).join(".")
      end
    end

    def locale_keys
      @locale_keys ||= LOCALE_FILES.flat_map { Dir[Rails.root.join(it)] }.each_with_object({}) do |path, keys|
        keys.merge!(flatten(YAML.load_file(path, aliases: true).fetch(LOCALE.to_s)))
      end
    end

    def flatten(tree, prefix = nil)
      if tree.is_a?(Hash) && !(tree.keys.map(&:to_s) - PLURAL_KEYS).empty?
        tree.flat_map { |key, value| flatten(value, [ prefix, key ].compact.join(".")).to_a }.to_h
      else
        { prefix => tree }
      end
    end

    def used?(key)
      parent, _, leaf = key.rpartition(".")

      key.match?(FRAMEWORK) || key.match?(BUILT_FROM_EVENTS) || key.match?(EXTENSION_DOORS) || named?(key) || interpolated?(key) ||
        (words.include?(leaf) && (key.match?(ACTIVE_RECORD) || parent.match?(BUILT_SCOPES) || scope_names.include?(parent) || named?(parent)))
    end

    # The code names the key (in t(), or as a string it hands on: a command's summary: "processes.commands.add"), or a
    # parent it reads whole (I18n.t("opportunities.rubric") returns the tree).
    def named?(key)
      segments = key.split(".")
      dotted_strings.include?(key) || segments.size.downto(1).any? { resolved_literals.include?(segments.first(it).join(".")) }
    end

    def dotted_strings
      @dotted_strings ||= code_files.flat_map { it.read.scan(/["']([a-z0-9_][\w-]*(?:\.[\w-]+)+)["']/).flatten }.to_set
    end

    # The code builds the key from a literal prefix ("autonomy.refusals.#{kind}.#{voice}", t(".sections.#{name}")) and
    # the rest of its name appears as data.
    def interpolated?(key)
      interpolated_prefixes.any? do |prefix|
        key.start_with?(prefix) && key.delete_prefix(prefix).split(".").all? { words.include?(it) }
      end
    end

    def interpolated_prefixes
      @interpolated_prefixes ||= code_files.flat_map do |path|
        source = path.read
        keys = source.scan(INTERPOLATED_KEY).flatten.map { it.start_with?(".") ? lazy_key(it, path) : it }.compact
        keys += source.scan(INTERPOLATED_STRING).flatten
        keys.flat_map { |prefix| [ prefix, *scopes(path).map { "#{it}.#{prefix}" } ] }.map { it.end_with?(".") ? it : "#{it}." }
      end.to_set
    end

    def scope_names
      @scope_names ||= code_files.flat_map { scopes(it) }.to_set
    end

    def words
      @words ||= code_files.flat_map { it.read.scan(/[\w-]+/) }.to_set
    end

    def code_files
      @code_files ||= CODE.flat_map { Dir[Rails.root.join(it)] }.map { Pathname(it) }.uniq
    end

    def relative(path)
      Pathname(path).relative_path_from(Rails.root).to_s
    end
end
