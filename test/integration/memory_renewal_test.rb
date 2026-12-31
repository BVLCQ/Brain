require "test_helper"

# The page where he was stuck (#406): Atualizar sent him to Reparar, and Reparar back. After a repair that did not bring the old server
# up, the same button opens another plan, and every place that names the problem names that way out.
class MemoryRenewalPagesTest < ActionDispatch::IntegrationTest
  include SweepMemoryRuns

  PAGE = { "Accept" => "text/html" }.freeze
  PINNED = Memory::Runtime::Compose::PINNED_IMAGE

  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}

  setup do
    Memory::Runtime.machine = @machine = FakeRuntimeMachine.new.installed!
    @lm_studio = { body: { data: [ { id: Memory::Runtime::LmStudio::MODEL } ] }.to_json }
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return { @lm_studio }
    an_update_to_make
    down
    get dev_session_path
  end

  teardown do
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    FileUtils.rm_rf(@machine.data_dir)
  end

  test "sends him to Reparar first, saying what comes after it, and opens the way out once that failed" do
    press_update
    follow_redirect!
    assert_match "repare-o antes de atualizar. Se nem assim ele ligar, aperte “Atualizar” de novo: há outra saída.", response.body

    repair_failed
    press_update
    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=confirm][data-gate-command='memory.update']" do
      assert_select "[data-gate-act]", text: /\AComeçar uma memória vazia na versão fixada/
      assert_select "[data-gate-preview] li", text: /não dá para copiar antes\. O Brain tenta ligá-la mais uma vez/
      assert_select "[data-gate-preview] li", text: /Os da antiga ficam neste computador como estão, até você apagá-los\./
      assert_select "[data-gate-preview] li", text: /Tudo é mandado de novo do que o Brain guarda: #{sent["memory"]} documentos .* e #{sent["knowledge"]} para a base/
      assert_select "[data-gate-preview] li", text: "O texto deles não sai desta máquina."
      assert_select "[data-gate-preview] li", { text: /exportado|volta à versão anterior|chave recusada/, count: 0 }, "nothing of the other way, nor of the full mode"
      assert_select "[data-gate-warning]", text: /Desfazer tira o trabalho da fila enquanto ele não começa\. Depois, se a versão nova falhar antes de passar nas checagens, o Brain volta para a antiga; passadas elas, não volta mais\./
    end

    accept
    assert_redirected_to settings_memory_path
    follow_redirect!
    assert_match "Começando uma memória vazia na versão nova. Os arquivos da antiga ficam como estão.", response.body
    assert_equal [ "memory_renew", "owner" ], Run.last.then { [ it.kind, it.presence ] }
    assert_equal [ "memory.update", Run.last.id ], Approval.last.then { [ it.command, it.approvable.eventable_id ] }
  end

  test "asks, first in the plan, to look at the provider outside and its key, in any mode" do
    MemorySetup.current.update!(providers: { "embeddings" => "openai" })
    repair_failed

    press_update

    assert_select "[data-gate-preview] li:nth-child(3)", text: /\AConfira primeiro “openai” e a chave que você deu/
  end

  test "names in the plan who gets the text again, and in full mode asks for the key first" do
    acting_as(:owner) do
      MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "anthropic", "key" => "chave-demo-0406" } }) # secret-scan: allow
    end
    repair_failed

    press_update

    assert_select "[data-gate-preview] li", text: /O texto deles sai desta máquina para “anthropic”/
    assert_select "[data-gate-preview] li", text: /O modelo de IA que lê é “?anthropic · claude-.*pede outro sim\./
    [ I18n.t("memory.rebuild.cost_covers"), I18n.t("memory.agreement.from_then_on") ].each { |line| assert_select "[data-gate-preview] li", text: line }
    assert_select "[data-gate-preview] li", text: /Confira primeiro “anthropic” e a chave que você deu: um provedor que não responde, ou recusa a chave, também pode impedir/

    accept
    assert_equal Memory::Agreement.terms, Run.last.arguments["agreed"], "the job keeps the LLM of the plan"
  end

  test "asks again when the old server answers between the plan he read and his yes" do
    repair_failed
    press_update
    stub_request(:any, SERVER).to_rack(FakeHindsight.new)

    accept

    assert_response :unprocessable_content
    assert_select "[data-gate-preview] li", text: /O banco de memória é exportado antes/
    assert_empty Run.where(kind: %w[ memory_renew memory_update ])
  end

  test "says the way out on the Servidor card and on Saúde once Reparar failed, and not before" do
    get settings_memory_server_path
    assert_select "[data-memory-servidor-too-old]", count: 0

    repair_failed
    get settings_memory_server_path
    assert_select "[data-memory-servidor-too-old]", text: /“Atualizar” começa uma memória vazia na versão nova/
    get settings_memory_server_path(format: :json)
    assert_equal [ true, [] ], response.parsed_body["data"].values_at("too_old", "left")

    state.update(watch: { "checked_at" => Time.current.iso8601, "problem" => "server_unhealthy", "repair" => "recreate" })
    get settings_health_path
    assert_match "não ligou, nem reparado. Em Memória, “Atualizar” mostra a saída", response.body
    assert_select "[data-check=memory] a[href='/configuracoes/memoria']"
    assert_nil Health::Checks.memory.repair, "a repair is what already failed there"
  end

  test "goes on saying where the old memory is, for him to remove when he wants" do
    get settings_memory_server_path
    assert_select "[data-memory-servidor-left]", count: 0

    state.update(image: PINNED, left: %w[ brain3-memory_brain3-hindsight-data brain3-memory_brain3-hindsight-auth ])
    @machine.answer(/ volume ls /, "brain3-memory_brain3-hindsight-data\nbrain3-memory_brain3-hindsight-auth\n")
    get settings_memory_server_path
    assert_select "[data-memory-servidor-left]", text: /volumes brain3-memory_brain3-hindsight-data e brain3-memory_brain3-hindsight-auth\. .* apague-os lá\.\z/

    @machine.answer(/ volume ls /, "")
    get settings_memory_server_path
    assert_select "[data-memory-servidor-left]", { count: 0 }, "he removed them"
  end

  # An old server may answer, and badly.
  test "keeps the card whole over a server that answers what Brain cannot read" do
    stub_request(:any, SERVER).to_return(status: 503, body: "<html>")
    get settings_memory_server_path
    assert_response :success
    assert_select "[data-memory-servidor-state=down]"
  end

  test "does not offer the way out, nor call the version too old, while LM Studio is off" do
    repair_failed
    @lm_studio = { status: 503 }
    get settings_memory_server_path
    assert_select "[data-memory-servidor-too-old]", count: 0

    press_update
    assert_response :see_other
    assert_equal I18n.t("configurations.memory_setup_jobs.server_down"), flash[:alert]
  end

  test "does not let an agent alone start it" do
    repair_failed
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Memory::SetupJobs.update } }
    assert_empty Run.where(kind: "memory_renew")
  end

  private
    def state = Memory::Runtime.new.state

    def sent
      Memory::Sync.new.preview.documents
    end

    def down
      stub_request(:any, SERVER).to_return(status: 503, body: "")
    end

    def repair_failed
      acting_as(:owner) { Run.start(:memory_repair) }.tap do |run|
        run.steps.first.fail_with(I18n.t("memory.runtime.failures.server_unhealthy"))
        run.update_columns(status: Run::STATUSES[:failed], finished_at: Time.current)
      end
    end

    def press_update
      post settings_memory_update_path, headers: PAGE
    end

    def accept
      post settings_memory_update_path, params: { gate: { ticket: css_select("input[name='gate[ticket]']").first["value"] } }, headers: PAGE
    end
end
