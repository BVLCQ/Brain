require "test_helper"
require_relative "../support/generated"

# What an agent wrote, under generated input (M-06, P10-01b): whatever comes in, the page holds only the elements, the attributes and the
# addresses Brain builds, as a real HTML parser reads it, nothing hidden reaches it, and no mark of the text's swallows what follows. The
# same words printed by the CLI hold nothing a terminal acts on.
class AgentTextGeneratedTest < ActionView::TestCase
  include Generated, TaskTestHelper
  tests AgentTextHelper

  MARKDOWN = [ "# ", "## ", "### ", "- ", "1. ", "2) ", "> ", "---", "`", "``", "```", "\n", "\n\n", "  ", " # #", "`TASK-0908`", "TASK-0908", "PROJ-92.2", "ASK-0901", "task-0901", "TASK-9999", "TASK-",
    "TA\u017FK-0908", "**forno**", "[clique](javascript:alert(1))", "<script>alert(1)</script>", "<img src=x onerror=alert(1)>", "\"><svg onload=alert(1)>", "' onclick='x", "<!--", "-->", "<![CDATA[", "</div>", "</p>",
    "<style>", "<plaintext>", "<textarea>", "<title>", "&lt;b&gt;", "&#x3C;", "&amp", "https://exemplo.invalid", "\e[31m", "\e]8;;https://exemplo.invalid\a", "\eP", "forno", "pão", "0" ].freeze

  ALLOWED = { "div" => %w[ class data-agent-text ], "section" => %w[ class data-agent-text-section ], "h3" => %w[ class ], "p" => %w[ class ], "ul" => %w[ class ], "ol" => %w[ class ], "li" => [],
    "br" => [], "code" => %w[ class ], "span" => %w[ class aria-hidden ], "a" => %w[ class title href data-agent-tag data-turbo-frame ], "details" => %w[ class data-agent-text-more ], "summary" => %w[ class ] }.freeze
  # A page of Brain's own, by its code.
  ADDRESS = %r{\A/(?:tarefas/TASK-\d+|planejamento/PROJ-\d+(?:\.\d+)?|revisao/ASK-\d+)\z}
  ENDING = "o fim do texto"

  test "prints only what Brain builds, whatever the agent wrote and whatever a record is called" do
    for_generated(250, ->(random) { [ strange_text(random, MARKDOWN, most: 30), strange_text(random, MARKDOWN, most: 6) ] }) do |body, title|
      tasks(:cardapio).update_columns(title: title.scrub.delete("\0"))
      page = Nokogiri::HTML5.fragment(html = agent_text(AgentText.new("#{body}\n\n#{ENDING}")), max_errors: 5)

      assert_empty page.errors
      assert_only_ours page
      assert_no_match Brain::Invisible::HIDDEN, html.delete("\n")
      assert_equal ENDING, page.css("p").last&.text
    end
  end

  private
    def assert_only_ours(page)
      page.traverse do |node|
        next if node.text? || node.fragment?

        assert node.element? && ALLOWED.key?(node.name), "drew a #{node.name}"
        assert_empty node.attribute_nodes.map(&:name) - ALLOWED[node.name], "on a #{node.name}"
        assert_match ADDRESS, node["href"] if node.key?("href")
      end
    end
end
