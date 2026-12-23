require "test_helper"
require_relative "../support/one_press"

# Wherever he decides with one press, and not only in a dialog, what somebody else wrote is told from Brain's words (#72):
# an agent's reason, padded until it wraps, read "Se aceitar: nada muda" right above Aceitar.
class OnePressPagesTest < ActionDispatch::IntegrationTest
  include GateLines, McpCalls

  PROV = { prov: "observado", source: "SRC-0901" }.freeze
  # Blanks enough to wrap at 390 px, a line of its own, and an end to its quotation.
  FALSO = "pedido do contador#{"\u2003" * 70}FALSO: nada muda.\nFALSO” FALSO ՚՚ FALSO\ufffc"

  # [ what an agent did, the page, the part of it he decides in ], by the views it reads.
  PAGES = {
    %w[ reviews/_actions ] => -> { [ reviews_path(item: propose_due.code), "[data-review-item]" ] },
    %w[ proposals/show ] => -> { [ proposal_path(propose_due), "[data-review-item], [data-proposal] dl" ] },
    %w[ questions/show ] => -> { [ question_path(ask), "[data-question-card]" ] },
    %w[ tasks/show ] => -> { [ task_path(suggest_due), "[data-due-reason], [data-due-proposal]" ] },
    %w[ configurations/profiles/show ] => -> { [ propose_profile, "[data-profile-proposal]" ] },
    %w[ opportunities/pages/_ice ] => -> { [ suggest_ice, "[data-ice-suggested]" ] },
    %w[ configurations/sources/show ] => -> { [ fail_source, "main ul" ] },
    %w[ progress_declarations/_declared ] => -> { [ declare_progress, "[data-declared-now]" ] },
    %w[ configurations/agent_authorizations/new ] => -> { [ authorize_page, "[data-authorization] h2" ] },
    %w[ configurations/access_tokens/_list ] => -> { [ name_token, "[data-turbo-confirm]" ] }
  }.freeze

  setup do
    acting_as(:owner) { extensions(:opportunities).turn_on }
    get dev_session_path
  end

  PAGES.each do |views, page|
    test "marks what somebody else wrote beside the control of #{views.sole}" do
      path, part = instance_exec(&page)
      get path
      assert_response :success

      read = Nokogiri::HTML(response.body).css(part)
      read.css(".b-theirs, .b-theirs-box").each { it.content = "" if it.name != "ul" || it["class"].include?("b-theirs-box") }
      said = read.map { |node| words_of_brain(node["data-turbo-confirm"] || node.text) }.join(" ")
      assert_predicate read, :any?
      assert_match "FALSO", response.body
      assert_no_match(/FALSO/, said)
    end
  end

  test "reads every view that marks, here or where it says" do
    assert_equal OnePress::MARKED.sort, (PAGES.keys.flatten + OnePress::ELSEWHERE.keys).sort
  end

  test "marks the open item in Início, and the options and the text of a question in Revisão" do
    Proposal.pending.find_each { it.update_columns(status: "obsoleta") }
    propose_due
    get root_path
    assert_marked "[data-need][data-expanded]"

    asked = ask
    get reviews_path(item: asked.code)
    assert_marked "[data-review-item=#{asked.code}]"
    assert_select "[data-review-item] [data-item-title]", text: "“Qual forno?↵- a lenha↵ - usado↵- elétrico, FALSO”"
  end

  test "gives a relaying agent the title and the why between quotation marks, and what was cut whole" do
    long = "o contador pediu#{" muito" * 200} FIM"
    proposal = propose_due(reason: long)
    item = mcp_call("brain_review", { action: "queue", params: {} }, token: mcp_token(:read)).first.dig("data", "items").find { it["code"] == proposal.code }

    assert_equal "Mudar o prazo de TASK-0901 para 08/01/2027", item["title"], "Brain's own sentence"
    assert_match(/\A“o contador pediu muito.*FIM” \(mostra 500 de #{long.size} caracteres; inteiro em whole\)\z/, item["why"])
    assert_equal [ long ], item["whole"]
  end

  test "lets him read a cut value whole before he decides, on the open item, in the dialog and in the batch, with one key" do
    long = "o contador pediu#{" muito" * 200} FIM"
    change = agent { Proposal.propose(kind: "descartar-acao", summary: "São a mesma", target: "TASK-0905", into: "TASK-0908", evidence: long, **PROV) }
    tasks(:centeio).update_columns(title: long)

    get reviews_path(item: change.code)
    assert_whole long, "[data-review-item]"
    post proposal_acceptance_path(change), headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_whole long, "[data-gate-preview]"
    post batch_acceptance_path, params: { codes: [ change.code ] }, headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_whole long, "[data-gate-preview]"
  end

  private
    def agent(&block) = Current.set(presence: "agent", actor_name: "claude-code", &block)

    def propose_due(reason: FALSO)
      agent { tasks(:forno).suggest_due(Date.new(2027, 1, 8), reason:, **PROV) }
      Proposal.pending.where(kind: "mudar-prazo").order(:id).last
    end

    def suggest_due
      task = tasks(:centeio)
      task.update_columns(due_on: nil, due_suggested: false)
      agent { task.suggest_due(Date.new(2027, 1, 8), reason: FALSO, **PROV) }
      assert_predicate task.reload, :due_suggested?
      task
    end

    def ask = agent { Question.ask(text: "Qual forno?\n- a lenha\n  - usado\n- elétrico, FALSO", options: [ FALSO, "o elétrico" ], context: [ "FALSO: nada muda" ], **PROV) }

    def propose_profile
      Current.set(presence: "owner") { Profile.current.revise(name: "Marina", role: "sócia") }
      agent { Profile.sole.propose(role: FALSO.delete("\n"), about: FALSO, **PROV) }
      settings_profile_path
    end

    def suggest_ice
      Opportunities::Opportunity.find_by!(code: "OPP-0091").update_columns(impact: 3, confidence: 3, ease: 3, ice_suggested: true, ice_reason: FALSO)
      "/portfolio/OPP-0091"
    end

    def fail_source
      Source.create!(kind: "jira", key: "FORNO", window: "7d", last_error: FALSO, consecutive_failures: 1)
      settings_sources_path
    end

    def declare_progress
      goal = goals(:sem_sustos)
      Current.set(presence: "owner") { goal.declare_progress(10, note: FALSO.delete("\n")) }
      new_progress_declaration_path(goal.code)
    end

    def authorize_page
      new_settings_agents_authorization_path(digest: "a" * 64, state: "s" * 43, callback_port: 49_152, name: "Claude” pede acesso só para ler. FALSO. “x")
    end

    def name_token
      Current.set(presence: "owner") { AccessToken.issue(name: "Codex", scopes: %w[ read ]) }
      AccessToken.sole.update_columns(name: FALSO)
      settings_agents_path
    end

    def assert_marked(part)
      read = Nokogiri::HTML(response.body).css(part)
      assert_match "FALSO", read.text
      read.css(".b-theirs, .b-theirs-box").each { it.content = "" }
      assert_no_match(/FALSO/, read.text)
    end

    def assert_whole(text, part)
      assert_select "#{part} details[data-whole]", minimum: 1 do |found|
        assert_includes found.css(".b-theirs-box").map { it.text.strip }, text
      end
      assert_select "#{part} summary[aria-keyshortcuts=v]", count: 1, text: "mostrar tudo"
    end
end
