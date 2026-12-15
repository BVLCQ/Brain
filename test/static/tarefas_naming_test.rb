require "test_helper"
require "json"

# The board is called Tarefas on every screen, never TODO (Brain 2's test_tarefas_naming.py): internal names (routes,
# storage keys) are not screen text, but every string the owner reads is.
class TarefasNamingTest < ActiveSupport::TestCase
  SCREEN_TEXT = %w[ config/locales/**/*.yml extensions/*/config/locales/**/*.yml app/views/**/*.erb extensions/*/app/views/**/*.erb ]

  test "shows no TODO label on any screen" do
    hits = SCREEN_TEXT.flat_map { Rails.root.glob(it) }.flat_map do |file|
      file.each_line.grep(/\bTODO\b/).map { "#{file.relative_path_from(Rails.root)}: #{it.strip[0, 100]}" }
    end

    assert_empty hits, "the board is called Tarefas"
  end

  test "titles the board Tarefas, with Brain 2's way back to it" do
    assert_equal [ "Tarefas", "← Tarefas" ], [ I18n.t("tasks.board.title"), I18n.t("tasks.board.back") ]

    screen = JSON.parse(Rails.root.join("docs/board/board.json").read).fetch("screens").find { it["id"] == "tarefas" }
    assert_equal "Tarefas", screen["title"]
    assert_equal Task::Board::KPIS.map { I18n.t(it, scope: "tasks.board.kpis") }, screen["layout"].find { it["kind"] == "cards" }["items"].map { it.sub(/ \d+\z/, "") }
  end
end
