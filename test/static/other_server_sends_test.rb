require "test_helper"

# What goes to a memory server that is not Brain's is told to him before his yes (P5-14, `configurations.memory.where_result.goes`), one line for
# each kind of thing (Memory::OtherServer::GOES). Here is the code that sends each: a new place that asks the memory, or a line with nobody
# behind it, is red until the two agree. What a whole round really sends is in test/integration/memory_other_server_sends_test.rb.
class OtherServerSendsTest < ActiveSupport::TestCase
  # The one way out to the memory's provider, and who takes it: a method of the provider that carries a text of his.
  CARRIES = /(?:provider|Memory::Provider\.of\([^)]*\))\.(?:recall|reflect|store|retain|ingest|transfer_restore|create_\w+|\w*mental_model\w*)\b/
  CARRIERS = {
    "app/models/memory/sync.rb" => "texts",
    "app/models/memory/router.rb" => "questions",
    "app/models/memory/dossier.rb" => "opened",
    # The full mode alone, which a server that is not Brain's never has (MemorySetup#mode, "reference").
    "app/models/memory/reflection.rb" => :full, "app/models/memory/mental_models.rb" => :full,
    # An update of Brain's own server, which the one that is not never has.
    "app/models/memory/update.rb" => :here
  }.freeze

  # Who asks with words that are not the document's: a question, a message to an agent, or the name of what was opened.
  ASKS = /Memory::Router\.new|Memory::Hook\.recall|Memory::Dossier\.new|Conversation\.ask|Memory::Reflection\.(?:ask|new)/
  ASKERS = {
    "app/models/conversation.rb" => "questions", "app/controllers/conversations_controller.rb" => "questions",
    "app/controllers/memory/recalls_controller.rb" => "questions", "app/controllers/configurations/memory_recall_tests_controller.rb" => "questions",
    "app/models/memory/hook.rb" => "messages", "app/controllers/hooks/recalls_controller.rb" => "messages",
    "app/controllers/memory/dossiers_controller.rb" => "opened", "app/controllers/concerns/person_page.rb" => "opened",
    "app/controllers/concerns/goal_page.rb" => "opened", "app/controllers/concerns/planning_page.rb" => "opened",
    "app/controllers/memory/reflections_controller.rb" => :full,
    # The scale fixture's, with a router of its own that asks nobody.
    "app/models/demo_content/scale/around.rb" => :fixture
  }.freeze

  test "every place that sends a text of his to the memory has its line on the page" do
    assert_equal CARRIERS.keys.sort, callers_of(CARRIES), "a new sender needs its line in where_result.goes, privacidade.md and spec/05 §1b"
    assert_equal ASKERS.keys.sort, callers_of(ASKS), "a new asker needs its line in where_result.goes, privacidade.md and spec/05 §1b"
  end

  # What the same box says beside the lines: the heading, who reads it, the address with no lock, and one on this computer.
  AROUND = %w[ title any readers plain local ].freeze

  test "every line has a sender, and every sender a line" do
    told = (CARRIERS.values + ASKERS.values).grep(String).uniq

    assert_equal Memory::OtherServer::GOES.sort, told.sort
    assert_equal Memory::OtherServer::GOES.sort, I18n.t("configurations.memory.where_result.goes").keys.map(&:to_s).sort - AROUND
  end

  # The short form, in a sentence, for Privacidade and the list of who gets what.
  test "the sentences that say it in one breath say the four" do
    [ I18n.t("memory_setup.sends.server"), *sentences_of(I18n.t("configurations.privacy")).grep(/De lá para outros, o Brain não vê/), guide ].then do |said|
      assert_equal 3, said.size
      said.each do |text|
        { "texts" => /documentos.*decisões.*conquistas.*nomes das pessoas/mi, "questions" => /cada pergunta/i, "messages" => /cada mensagem.*agente conectado.*sobre qualquer assunto/mi, "opened" => /nome da\s+pessoa, do\s+objetivo.*abre/mi }
          .each { |what, words| assert_match words, text, "#{what}: #{text.first(80)}" }
      end
    end
  end

  private
    def callers_of(words)
      Dir[Rails.root.join("{app,lib,extensions}/**/*.{rb,erb}")].grep_v(%r{/extensions/hindsight/}).filter_map do |path|
        code = File.readlines(path).reject { it.match?(/\A\s*#/) }.join
        Pathname(path).relative_path_from(Rails.root).to_s if code.match?(words)
      end.sort
    end

    def sentences_of(tree) = tree.is_a?(Hash) ? tree.values.flat_map { sentences_of(it) } : Array(tree).map(&:to_s)

    def guide = Rails.root.join("docs/guia/privacidade.md").read[/^- \*\*A memória em outro servidor\.\*\*.*?(?=^- )/m].to_s
end
