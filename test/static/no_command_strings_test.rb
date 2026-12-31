require "test_helper"

# No command lines in the product (L-07, E-10): no view, locale value, flash or error message shows a command line, a
# path or a flag (docs/engineering/testing.md §5, ui-style.md §7). What happened is told in plain words, in the
# activity drawer.
class NoCommandStringsTest < ActiveSupport::TestCase
  LOCALES = %w[ config/locales/**/*.yml extensions/*/config/locales/**/*.yml extensions/*/locales/**/*.yml ].freeze
  VIEWS = %w[ app/views/**/*.html.erb extensions/*/app/views/**/*.html.erb ].freeze
  CONTROLLERS = %w[ app/controllers/**/*.rb extensions/*/app/controllers/**/*.rb ].freeze

  # Locale values a person never sees in the app: each names why.
  ALLOWED_KEYS = {
    "brain2_import.check.usage" => "printed by the developer's import:check task in a terminal, never in the app"
  }.freeze

  COMMAND = Regexp.union(
    /(?<![\w-])(?:brain|rails|docker|bundle|git|curl|wget|npm|mise|sqlite3|ruby|python3?|sh|bash|cd|ls)[ \t]+[a-z:-]/, # a command
    /(?<![\w\/])bin\/\w/,                                                                     # bin/rails, bin/brain
    /(?<![\p{L}\p{N}_-])--?[a-z][\w-]*(?=[\s,.;:)\]=]|\z)/,                                 # a flag (--json, -f)
    /`/,                                                                                       # a code span
    /(?<![\w\/])(?:~|\.\.?)?\/(?:[\w.-]+\/)*[\w.-]*[\w-]\.[a-z]{1,8}\b/,                     # a path with a file
    /(?<![\w\/%{}])(?:~|\.\.?)\/[\w.-]+/,                                                     # ~/x, ./x, ../x
    /(?<![\w\/])\/(?:Users|home|tmp|var|etc|opt)\//,                                         # an absolute path
    /\b[\w.-]+\/(?:[\w.-]+\/)*[\w-]+\.(?:rb|ya?ml|json|md|js|css|erb|sh|sqlite3|log|txt|toml)\b/, # app/models/task.rb
    /\b[a-z_][\w.-]*\/(?=[\s,;:)]|\z| ?%\{)/,                                                # a folder: vault/, config/%{file}
    /(?:^|\s)[$#] [a-z]/,                                                                      # a shell prompt
    /(?:^|[\s(“"«'‘])\/[a-z][a-z-]*(?=[\s,.;:)”"»'’?!]|\z)/                                   # an agent's own command (/mcp)
  )

  # A ruling, a question or a task of the plan, by its code (D-01, Q-144, P8-04h2), or a page of the spec (spec/06, §7):
  # the owner reads what it says, not its number. His own records' codes (TASK-0901, FB-0001, PROJ-91.1) have three
  # letters or more, or four digits.
  PLAN_CODE = /(?<![\p{L}\p{N}-])(?:ADR-\d{4}|[A-Z]{1,2}\d{0,2}-\d{2,3}(?:[a-z]\d?)?)(?![\p{L}\p{N}-])|\bspec\/\d|§ ?\d/

  test "keeps command lines out of every locale value" do
    offences = locale_values.filter_map do |key, value|
      "#{key}: #{value}" if command?(value) && !ALLOWED_KEYS.key?(key)
    end

    assert_empty offences, "locale values with a command line, a path or a flag (L-07)"
  end

  test "keeps the codes of rulings, questions and plan tasks out of every locale value" do
    assert_operator locale_values.size, :>, 5_000
    assert_empty locale_values.filter_map { |key, value| "#{key}: #{value}" if value.match?(PLAN_CODE) }, "locale values with a code of the plan"
  end

  test "tells a code of the plan from a code of his records" do
    [ "sempre com Desfazer (D-01)", "um remoto não é permitido (Q-28).", "P10-02c", "no P3-06", "ADR-0009",
      "Q-144", "veja Q-123.", "P8-04h2", "Liga uma porta (spec/06)", "o registro (spec/01 §7)", "§7" ].each { assert_match PLAN_CODE, it }
    [ "TASK-0901", "GOAL-1", "PROJ-1.2", "PROJ-91.1", "SRC-0905", "FB-0001", "SHA-256", "UTF-8", "2026-10-20", "BRAIN-12", "seg-sex 09-18" ].each { assert_no_match PLAN_CODE, it }
  end

  test "keeps command lines out of every view" do
    offences = files(VIEWS).flat_map do |path|
      on_screen_text(path.read).filter_map { "#{relative(path)}: #{it}" if command?(it) }
    end

    assert_empty offences, "views with a command line, a path or a flag (L-07)"
  end

  test "words flash and error messages through the locale files" do
    offences = files(CONTROLLERS).flat_map do |path|
      path.each_line.with_index(1).filter_map do |text, line|
        "#{relative(path)}:#{line}: #{text.strip}" if text.match?(/\b(?:notice|alert|flash\[[^\]]+\])\s*(?::|=)\s*["']/)
      end
    end

    assert_empty offences, "flash messages written in the controller, not through t() (B-11, L-07)"
  end

  test "lists only allowed keys that exist" do
    assert_empty ALLOWED_KEYS.keys - locale_values.map(&:first), "allow-list entries for keys no locale file has"
  end

  test "catches command lines, paths and flags" do
    [ "Rode brain task close TASK-0001", "use bin/rails db:prepare", "passe --json", "abra `brain doctor`",
      "veja ~/Library/Application Support/Brain", "rode ./script/install", "o arquivo config/brain.yml",
      "a pasta não tem um vault/ — confira", "leia config/%{file}", "$ rails server", "/Users/voce/Brain",
      "docker compose up", "escreva /mcp e veja", "/mcp", "escreva «/mcp»", "escreva '/mcp'", "escreva ‘/mcp’", "já usou /mcp?",
      "use /mcp!" ].each do |sample|
      assert command?(sample), "missed #{sample}"
    end
  end

  test "lets plain copy through" do
    [ "Bloqueada / aguardando", "Para usar o Brain, abra-o pelo ícone do app.", "TASK-0146 · Conferir o forno",
      "%{action}: motivo obrigatório", "e-mail", "1–5 por eixo", "artefato/RAW de onde veio", "Feitas 14d", "— escolha —",
      "hoje · amanhã · sex · +3d · 20/10 · 2026-10-20", "3.0.0 · Novidades", "sócio-padeiro", "Ir para… ⌘K",
      "Linha do tempo", "agente: claude-code", "Redução de horas/mês", "Evidência em documento/dado", "para tirá-lo, limpe o prazo",
      "Sincronizar agora", "bloqueada /aguardando%{x}", "e/ou" ].each do |sample|
      assert_not command?(sample), "flagged #{sample}"
    end
  end

  private
    def locale_values
      files(LOCALES).flat_map { flatten(YAML.load_file(it, aliases: true)).to_a }.map { |key, value| [ key.split(".", 2).last, value ] }
    end

    def flatten(tree, prefix = nil)
      case tree
      when Hash then tree.flat_map { |key, value| flatten(value, [ prefix, key ].compact.join(".")).to_a }.to_h
      when Array then tree.each_with_index.flat_map { |value, index| flatten(value, "#{prefix}.#{index}").to_a }.to_h
      else { prefix => tree.to_s }
      end
    end

    # The text a view puts on screen: its text nodes and the attributes people read, with ERB and comments left out.
    # A keycap shows a key, not a command (the activity drawer's key is the backtick).
    def on_screen_text(source)
      html = source.gsub(/<%.*?%>/m, " ").gsub(/<!--.*?-->/m, " ").gsub(%r{<(script|style|kbd)\b.*?</\1>}m, " ")
      attributes = html.scan(/\b(?:title|alt|placeholder|aria-label|data-tip|value)="([^"]*)"/).flatten
      text = html.gsub(/<[^>]*>/m, "\n").split("\n").map(&:strip)

      (text + attributes).reject(&:blank?)
    end

    def command?(text)
      text.match?(COMMAND)
    end

    def files(globs)
      globs.flat_map { Dir[Rails.root.join(it)] }.map { Pathname(it) }.uniq
    end

    def relative(path)
      Pathname(path).relative_path_from(Rails.root).to_s
    end
end
