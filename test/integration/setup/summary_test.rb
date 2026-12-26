require "test_helper"

# Pronto on screen (spec/08 §4, P8-04k; `wz-pronto` B): a line per step with the way to change it, what waits for him, the first
# three things to do, and how the setup ends. It keeps nothing: opened again, it tells what is true then.
class Setup::SummaryPageTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  PATH = "/configuracao/pronto"

  setup { get dev_session_path }

  test "is the last step, whose button opens the Brain, with no key and nothing to confirm" do
    get PATH
    steps = Setup.new.steps

    assert_select "h1", text: "Pronto"
    assert_select "[data-step=pronto] a[aria-current=step]"
    assert_select "main header", text: /Passo #{steps.size} de #{steps.size}/
    assert_select "main footer a.btn-primary[href='/'][aria-keyshortcuts^=Meta]", text: "Abrir o Brain"
    assert_select "main footer a[href='#{steps[-2].path}']", text: "Voltar"
    assert_select "main form", count: 0
    assert_select "main", text: /chave|Guardei/i, count: 0
    assert_no_broken_text
  end

  test "leads each line to its step, and each thing to where it is done" do
    get PATH
    assert_equal Setup.new.steps[1..-2].map { [ it.key, it.path ] }, css_select("[data-summary]").map { [ it["data-summary"], it.at_css("a.btn")["href"] ] }
    css_select("main a[href^='/']").map { it["href"] }.uniq.each do |path|
      get path
      assert_response :success, path
    end
  end

  test "leads what failed to the page that says why" do
    Source.delete_all
    source = acting_as(:owner) { Extension.turn_on("google") && Source.add(kind: "gmail", key: "caixa-demo", read_tools: [ "mcp__google__ler" ]) }
    source.update_columns(consecutive_failures: 2, last_error: "a conta-demo saiu")
    codex = Harness.create!(slug: "codex", name: "Codex", agent_kind: "codex")
    run = acting_as(:owner) { Run.start(:harness_connect, arguments: { "harness" => codex.id, "url" => ConnectedAgent::URL }) }
    run.steps.first.fail_with("o arquivo-demo não abre")
    run.update_columns(status: Run::STATUSES[:failed])

    { conectores: "a conta-demo saiu", agente: "o arquivo-demo não abre" }.each do |step, reason|
      get PATH
      get css_select("[data-need=#{step}] a").sole["href"]
      assert_select "main", text: /#{reason}/
    end
  end

  test "has the task of a skipped step, then the step without it, and says nothing waits when nothing does" do
    post "/configuracao/sobre/pular"
    task = Task.find_by!(link: "/configuracao/sobre")
    get PATH
    assert_select "[data-summary=sobre][data-state=skipped]", text: /pulado, é a tarefa #{task.code}/
    assert_select "[data-pending-step=sobre] a[href='#{task_path(task)}']", text: task.code
    assert_select "[data-pending-step=sobre] a[href='/configuracao/sobre']", text: "Completar seu perfil"

    acting_as(:owner) do
      Setup::Introduction.new(name: "Você (demo)", called: Person.owner.name).save
      Setup::Answers.new(work: "Cuido da padaria").save
    end
    get PATH
    assert_select "[data-summary=sobre][data-state=settled]"
    assert_select "[data-pending='0']", text: /Nenhum passo espera você/
  end

  test "writes nothing, however many times and in however many tabs it is opened" do
    assert_no_difference([ -> { Event.count }, -> { Task.count }, -> { Run.count } ]) { 3.times { get PATH } }
  end

  test "makes sense with nothing done, and the way back to the setup stays until he said who he is" do
    [ Harness, AccessToken, Shift, Source, Profile ].each(&:delete_all)
    Person.where(owner: true).update_all(owner: false)
    get PATH
    assert_response :success
    assert_select "[data-pending-step=voce] a[href='/configuracao/voce']", text: "Dizer quem é você e quando trabalha"
    assert_select "[data-first-steps]", text: /guardada até haver um agente/

    get root_path
    assert_select "[data-setup-banner]", count: 1
    get "/configuracao"
    assert_redirected_to PATH, "he comes back to what he saw last"
  end

  test "ends the setup: Início says nothing of it, and Visão geral has every step and this one" do
    get PATH
    get root_path
    assert_select "[data-setup-banner], [data-setup]", count: 0
    get settings_path
    assert_select "[data-setup-step=pronto][data-standing=summary] a[href='#{PATH}']", text: /o resumo dos outros/
  end

  test "follows a job at work by its own stream, and stops once it ended" do
    run = acting_as(:owner) { Setup::MachineCheck.start }
    get PATH
    assert_select "[data-following='#{run.code}'] turbo-cable-stream-source", count: 1
    assert_select "[data-pending-step=maquina]", text: "A máquina: em andamento, e segue sozinho"
    run.update_columns(status: Run::STATUSES[:succeeded], finished_at: Time.current)
    get PATH
    assert_select "[data-following]", count: 0
  end

  test "answers no agent, relaying him or alone, and no unattended run" do
    { "agent" => %w[ read write relay ], "unattended" => %w[ read write ] }.each do |presence, scopes|
      token = AccessToken.create!(name: "agente-demo", scopes:, presence:, expires_at: (1.hour.from_now if presence == "unattended")).token
      [ {}, { quote: "pode abrir" } ].each do |params|
        get PATH, params:, headers: { "Authorization" => "Bearer #{token}", "Accept" => "application/json" }
        assert_response :forbidden, "#{presence} #{params}"
        assert_no_match(/Ligadas/, response.body)
      end
    end
  end

  test "draws his words as text" do
    Profile.delete_all
    Profile.create!(name: "<b>Você</b>\u202E", role: "<script>alert(1)</script>")
    get PATH
    assert_select "[data-summary=voce] b, [data-summary=voce] script", count: 0
  end
end
