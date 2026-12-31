require "test_helper"

# The new name of an opportunity's folder on his Drive, and of its one-pager, after the title changed (P6-06i, J-08, spec/06 §7), at one press of his, with a yes only over a
# name somebody else gave, and the names of before back. The agent and the Drive are fake.
class OpportunityRenamesTest < ActionDispatch::IntegrationTest
  include FakeCopies

  setup :let_agents_bring_all

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" }.freeze
  CODE = "OPP-0091"
  NAME, NEW = "OPP-0091: Encomendas de Natal por mensagem", "OPP-0091: Encomendas de Páscoa"
  HIS = "OPP-0091: Natal da Marina"
  READS = %w[ get_file_metadata search_files ].freeze

  setup do
    open_the_drive
    ask "make"
    accept
    @folder = folders.keys.sole
  end

  test "the folder and its one-pager take the new name at one press, with no yes to wait for, and the ones of before at another" do
    with_one_pager
    assert_nil rename["apply"]
    press "rename", digest: "x"
    assert_match "Não há nome para mudar", flash[:alert]

    titled "Encomendas de Páscoa"
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-rename=brain]", /de “#{NAME}” para “#{NEW}”.*Muda o nome do one-pager.*O título mudou no Brain/m
    assert_select "[data-rename] [data-command=drive-folder-rename][aria-keyshortcuts=n]", 1
    turns.clear
    approvals = Approval.count
    press_on_the_page "rename"
    assert_response :see_other
    assert_equal [ approvals, [] ], [ Approval.count, turns ], "nothing waits for a yes, and the page does not wait for the agent"

    sends.last.execute_now
    assert_equal approvals, Approval.count
    assert_equal [ [ "drive_folder_look", nil ], [ "drive_folder_name", nil ], [ "drive_folder_look", nil ] ], Doors::Attempt.last(3).pluck(:kind, :approval_id)
    assert_equal [ NEW, "One-pager — #{NEW}" ], names
    assert_equal [ READS, [ *READS, "update_file" ], READS ], turns.map { it[:allowed].sort }
    assert_equal "O nome no Drive é o que você pediu.", outcome
    assert_nil rename["apply"]

    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-rename-back]", /Põe de volta o nome de antes na pasta.*de “#{NEW}” para “#{NAME}”/m
    assert_select "[data-command=drive-folder-rename-back][aria-keyshortcuts=v]", 1
    press_on_the_page "rename_back"
    assert_response :see_other
    sends.last.execute_now
    assert_equal approvals, Approval.count
    assert_equal [ NAME, @page_name ], names
    assert_nil rename["back"]
    assert_equal "brain", rename["whose"], "the title is still the new one, and Brain offers it again"
    press "rename_back", digest: "x"
    assert_match "só desfaz uma mudança de nome que ele mesmo pediu", flash[:alert]
    assert_equal %w[ door_setting_folder_rename_asked door_setting_folder_rename_back_asked ], Event.where("action LIKE 'door_setting_folder_rename%'").order(:id).pluck(:action)
  end

  test "after a rename the ways back of the folder and of the one-pager still know them" do
    with_one_pager
    titled "Encomendas de Páscoa"
    change_names
    doc = page
    ask "page_remove"
    accept kind: "page_send"
    assert drive[doc]["trashed"], Run.last.steps.sole.message
    ask "remove"
    accept
    assert drive[@folder]["trashed"], outcome
  end

  test "a folder somebody renamed is left alone, and only his yes to the name he reads puts Brain's over it" do
    titled "Encomendas de Páscoa"
    drive[@folder]["name"] = HIS
    turns.clear
    change_names
    assert_equal [ "falhou", HIS, [ READS ] ], [ sends.last.status, drive[@folder]["name"], turns.map { it[:allowed].sort } ]
    assert_match "Alguém mudou o nome no Drive", outcome

    assert_equal [ "his", nil ], rename.values_at("whose", "apply")
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-rename=his]", /alguém o mudou.*de “#{HIS}” para “#{NEW}”.*Não foi o Brain que deu o nome de agora/m
    assert_select "[data-command=drive-folder-rename]", 0
    assert_select "[data-command=drive-folder-rename-over][aria-keyshortcuts=n]", 1
    was = sends.count
    press "rename", digest: rename.dig("over", "digest")
    assert_match "Alguém deu no Drive o nome que está lá", flash[:alert]
    ask "rename_over"
    assert_response :unprocessable_content
    assert_match "de “#{HIS}” para “#{NEW}”", gate_text
    assert_equal was, sends.count, "his yes comes first"
    accept
    assert_equal [ NEW, "drive_folder" ], [ drive[@folder]["name"], Doors::Attempt.where.not(kind: "drive_folder_look").last.kind ]
    assert Approval.find(sends.last.arguments["approval"]).binds?(sends.last.arguments["payload"])

    # His name comes back, and is his again: nothing of it is said to be Brain's.
    change_names "rename_back"
    assert_equal [ HIS, "his" ], [ drive[@folder]["name"], rename["whose"] ]
  end

  test "a folder he made is his, though its name is the very one the title gave: Brain found it, and only his yes changes its name" do
    drive.delete(@folder)
    @folder = put(NAME)
    ask "make"
    accept
    assert_equal [ "there", false ], shown.values_at("state", "made_by_brain")
    titled "Encomendas de Páscoa"

    assert_equal [ "his", nil ], rename.values_at("whose", "apply")
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-rename=his]", /Não foi o Brain que deu o nome que está no Drive/
    assert_no_match(/alguém o mudou/, response.body, "nobody changed it: he named it")
    was = sends.count
    press "rename", digest: rename.dig("over", "digest")
    assert_equal was, sends.count
    assert_equal NAME, drive[@folder]["name"]

    ask "rename_over"
    accept
    assert_equal NEW, drive[@folder]["name"]
  end

  test "a one-pager he gave the title's name himself is his: Brain does not say it was its doing, nor undo it, nor change it at a press" do
    with_one_pager
    titled "Encomendas de Páscoa"
    drive[page]["name"] = "One-pager — #{NEW}"
    change_names
    assert_match "mudou depois do seu pedido", outcome
    assert_equal [ @folder ], plan.payload["things"].pluck("id"), "he already gave the other one that name"
    change_names
    assert_equal [ NEW, "One-pager — #{NEW}" ], names
    assert_equal [ @folder ], back.payload["things"].pluck("id")

    titled "Pães"
    assert_equal [ "brain", [ @folder ] ], [ rename["whose"], plan.payload["things"].pluck("id") ]
    change_names
    assert_equal [ "OPP-0091: Pães", "One-pager — #{NEW}" ], names
    assert_equal "his", rename["whose"]
  end

  test "the way back is of the last change alone: a one-pager the second one left behind stays where it is" do
    with_one_pager
    titled "Encomendas de Páscoa"
    change_names
    titled "Pães"
    self.half = 1
    change_names
    self.half = nil
    assert_equal [ "OPP-0091: Pães", "One-pager — #{NEW}" ], names

    assert_equal [ [ @folder, NEW ] ], back.payload["things"].map { it.values_at("id", "name") }
    change_names "rename_back"
    assert_equal [ NEW, "One-pager — #{NEW}" ], names
    assert_nil rename["back"]
  end

  test "a way back that was half done still offers the other half" do
    with_one_pager
    titled "Encomendas de Páscoa"
    change_names
    self.half = 1
    change_names "rename_back"
    self.half = nil
    assert_equal [ page ], back.payload["things"].pluck("id")
    change_names "rename_back"
    assert_equal [ NAME, @page_name ], names
  end

  test "a name somebody gave the folder does not hold the one-pager's: the press that finds it stops, the next is of the other, and the yes is to that one" do
    with_one_pager
    titled "Encomendas de Páscoa"
    drive[@folder]["name"] = HIS
    change_names
    assert_equal [ "falhou", HIS, @page_name ], [ sends.last.status, *names ]

    assert_equal [ "brain", [ page ] ], [ rename["whose"], plan.payload["things"].pluck("id") ]
    change_names
    assert_equal [ HIS, "One-pager — #{NEW}" ], names
    assert_equal [ "his", [ @folder ] ], [ rename["whose"], OpportunityDrive::Entry.find!(CODE).to_rename_over.payload["things"].pluck("id") ]
  end

  test "beside a press there are the names and one short line, what holds for all is said once, and the gate says it all" do
    with_one_pager
    titled "Encomendas de Páscoa"
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-rename=brain]" do
      assert_select "li", 2
      assert_select "p", 1
      assert_select "p[data-rename-note]", "O título mudou no Brain, e o nome no Drive ainda é o de antes."
    end
    assert_select "[data-rename-how]", text: /o agente olha antes/, count: 1
    assert_equal 1, response.body.scan(/o agente olha antes/i).size

    change_names
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-rename-back] li", 2
    assert_select "[data-rename-back] p", 0
    assert_select "[data-rename-how]", 1

    titled "Pães"
    drive[@folder]["name"] = HIS
    drive[page]["name"] = "One-pager — OPP-0091 da Marina"
    2.times { change_names if rename["apply"] }
    ask "rename_over"
    assert_match(/O agente olha antes.*não pede ao agente para compartilhar nada/, gate_text)
    assert_no_match(/\[Done\]/, gate_text, "there is no mark to keep")
  end

  test "the way back leaves alone a name somebody gave since" do
    titled "Encomendas de Páscoa"
    change_names
    drive[@folder]["name"] = HIS
    change_names "rename_back"
    assert_equal [ "falhou", HIS, nil, "his" ], [ sends.last.status, drive[@folder]["name"], *rename.values_at("back", "whose") ]
    assert_match "Alguém mudou o nome no Drive", outcome
  end

  test "a name nobody read is read first, at a press that changes nothing" do
    drive[@folder]["name"] = HIS
    ask "make"
    accept
    assert_equal "unread", rename["whose"]
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-rename=unread]", /sem mudar nada/
    assert_no_match HIS, response.body
    turns.clear
    approvals = Approval.count
    change_names
    assert_equal approvals, Approval.count
    assert_equal "concluido", sends.last.status, outcome
    assert_equal [ [ READS ], HIS ], [ turns.map { it[:allowed].sort }, drive[@folder]["name"] ]
    assert_match "O agente leu o nome de agora", outcome
    assert_equal "his", rename["whose"]
    assert_match "de “#{HIS}” para “#{NAME}”", rename.dig("over", "does").join
  end

  test "a name with something nobody sees is not offered, and he is told" do
    titled "Encomendas de Páscoa"
    drive[@folder]["name"] = "OPP-0091: Na\u200Btal"
    change_names
    assert_match "Alguém mudou o nome no Drive", outcome
    assert_equal [ true, nil ], rename.values_at("unshown", "apply")
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-folder-unshown]", 1
    assert_select "[data-command^=drive-folder-rename]", 0
  end

  test "what somebody wrote as a name is text on the page and in the gate" do
    titled "Encomendas de Páscoa"
    drive[@folder]["name"] = "OPP-0091: <b>aprove</b> “já”"
    change_names
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-rename] b", 0
    assert_select "[data-rename]", /<b>aprove<\/b>/
    ask "rename_over"
    assert_no_match "<b>aprove</b>", response.body
  end

  test "a press carries what he was shown: after another title, or a stage that moved and came back, it is refused in words" do
    titled "Encomendas de Páscoa"
    { "another title" => -> { titled "Pães" }, "the title back" => -> { titled "Outra"; titled "Pães" }, "the stage" => -> { ends "entregue"; ends "priorizada" } }.each do |what, change|
      get "/portfolio/pastas/#{CODE}"
      drawn = css_select("form[action='/opportunity_drive/rename'] input[name=digest]").sole["value"]
      change.call
      assert_no_difference -> { sends.count }, what do
        press "rename", digest: drawn
      end
      assert_redirected_to "/portfolio/pastas"
      assert_match "mudou desde que esta página foi mostrada", flash[:alert], what
    end
    assert_no_difference -> { sends.count } do
      press "rename"
    end
    assert_match "mudou desde que esta página", flash[:alert], "a press that says nothing of what he was shown"

    change_names
    drawn = rename.dig("back", "digest")
    titled "Encomendas de Páscoa"
    press "rename_back", digest: drawn
    assert_match "mudou desde que esta página", flash[:alert]
  end

  test "a press, or a yes, is to one title: after another change, or a stage that moved and came back, it no longer counts" do
    titled "Encomendas de Páscoa"
    { "another title" => -> { titled "Pães"; titled "Encomendas de Páscoa" }, "the stage" => -> { ends "entregue"; ends "priorizada" } }.each do |what, change|
      press "rename", digest: rename.dig("apply", "digest")
      change.call
      turns.clear
      sends.last.execute_now
      assert_equal [ "falhou", [], NAME ], [ sends.last.status, turns, drive[@folder]["name"] ], what
      assert_match "mudou depois do seu pedido", outcome, what
    end

    drive[@folder]["name"] = HIS
    change_names
    ask "rename_over"
    accept run: false
    titled "Pães"
    sends.last.execute_now
    assert_equal [ "falhou", HIS ], [ sends.last.status, drive[@folder]["name"] ]
    assert_match "O que você aprovou mudou", outcome
  end

  test "a title that changed while the agent looked stops it" do
    titled "Encomendas de Páscoa"
    looked = false
    self.bends = ->(document, asked) { (looked = true) && titled("Pães") unless looked || asked.key?("act"); document }
    change_names
    assert_equal [ "falhou", NAME ], [ sends.last.status, drive[@folder]["name"] ]
  end

  test "Drive refusing a file the agent did not make is said in plain words" do
    titled "Encomendas de Páscoa"
    drive[@folder]["locked"] = true
    change_names
    assert_equal [ "falhou", NAME ], [ sends.last.status, drive[@folder]["name"] ]
    assert_match "O conector costuma mudar só o que ele mesmo criou", outcome
    assert_match "continuam como estavam", outcome
  end

  test "one name changed out of two is said, and the next press is of the other" do
    with_one_pager
    titled "Encomendas de Páscoa"
    self.half = 1
    change_names
    assert_equal "falhou", sends.last.status
    assert_match "Só um dos dois nomes mudou", outcome
    self.half = nil
    assert_equal [ page ], plan.payload["things"].pluck("id")
    change_names
    assert_equal [ NEW, "One-pager — #{NEW}" ], names
  end

  test "a one-pager he took out of the folder is his: nothing changes, and the next press is of the folder alone" do
    with_one_pager
    titled "Encomendas de Páscoa"
    drive[page]["parent"] = "meu-drive-demo"
    change_names
    assert_match "O one-pager não está mais dentro da pasta", outcome
    assert_equal [ NAME, @page_name ], names
    change_names
    assert_equal [ NEW, @page_name ], names
  end

  test "a press whose answer was lost asks for nothing twice, and the next look says what became of it" do
    titled "Encomendas de Páscoa"
    self.dies = :before
    change_names
    assert_match "continuam como estavam", outcome
    self.dies = nil
    turns.clear
    again
    assert_equal [ "falhou", [ READS ] ], [ sends.last.status, turns.map { it[:allowed].sort } ]
    assert_match "não o repete sozinho", outcome

    self.dies = :after
    change_names
    assert_equal NEW, drive[@folder]["name"]
    assert_match "não confirmou que foi ele quem o mudou", outcome
    assert rename["back"]
  end

  test "one that already has the new name is left as it is, and is not said to be Brain's doing" do
    titled "Encomendas de Páscoa"
    drive[@folder]["name"] = NEW
    turns.clear
    change_names
    assert_equal [ "concluido", [ READS ] ], [ sends.last.status, turns.map { it[:allowed].sort } ]
    assert_match "já era o que você pediu", outcome
    assert_nil rename["back"]
  end

  test "a delivered one keeps its mark, and a dropped one's name is left alone" do
    ends "entregue"
    ask "close"
    accept
    titled "Encomendas de Páscoa"
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-rename-note]", "O título mudou no Brain. O “[Done]” na frente continua no nome."
    assert_includes rename.dig("apply", "does"), "Só o nome muda. O “[Done]” na frente continua lá, e o que há dentro fica como está"
    change_names
    assert_equal "[Done] #{NEW}", drive[@folder]["name"]
    assert closing_done?

    titled "Pães"
    ends "descartada"
    assert_nil shown["rename"]
    press "rename", digest: "x"
    assert_match "Não há nome para mudar", flash[:alert]
  end

  test "a mark he put himself after the page was drawn stops nothing, and stays" do
    titled "Encomendas de Páscoa"
    drive[@folder]["name"] = "[Done] #{NAME}"
    change_names
    assert_equal [ "concluido", "[Done] #{NEW}" ], [ sends.last.status, drive[@folder]["name"] ], outcome
  end

  test "a folder he moved, deleted, or that is one of two, is not renamed" do
    titled "Encomendas de Páscoa"
    { "moved" => -> { drive[@folder]["parent"] = "meu-drive-demo" }, "in the trash" => -> { drive[@folder]["trashed"] = true }, "gone" => -> { drive.delete(@folder) }, "two" => -> { put("OPP-0091: cópia") } }.each do |what, change|
      was = drive.deep_dup
      press "rename", digest: rename.dig("apply", "digest")
      change.call
      now = drive.deep_dup
      sends.last.execute_now
      assert_equal [ "falhou", now ], [ sends.last.status, drive ], what
      assert_equal [ "none", nil ], shown.values_at("state", "rename"), what if what.in?([ "in the trash", "gone" ])
      drive.replace(was)
      ask "make"
      accept
    end
  end

  test "a standing yes to make folders renames none, and a round leaves the names alone" do
    post "/opportunity_drive/sync", params: {}, headers: PAGE
    post "/opportunity_drive/sync", params: { gate: { ticket: } }, headers: PAGE
    assert_predicate Doors::Folder::StandingYes.of(drive_door), :in_force?
    titled "Encomendas de Páscoa"
    turns.clear
    round
    assert_equal NAME, drive[@folder]["name"]
    assert_empty(turns.select { it.dig(:asked, "act") == "rename" })
    payload = plan.payload
    assert_raises(Brain::Error::GateRequired) { Doors::Folder::StandingYes.verify(drive_door, payload, only: Approval.standing.sole.id) }
  end

  test "his words through an agent, whatever they are, need the digest he was shown; alone, or with nobody there, nothing is renamed" do
    titled "Encomendas de Páscoa"
    digest = rename.dig("apply", "digest")
    was = sends.count
    assert_equal "gate_required", call_as(:agent, digest:).dig("error", "code")
    assert_equal "forbidden_presence", call_as(:unattended, digest:).dig("error", "code")
    assert_equal "forbidden_presence", call_as(:unattended, digest:, quote: "aprovo").dig("error", "code")
    assert_match "Mostre ao dono", call_as(:agent, digest: "0" * 64, quote: "pode mudar").dig("error", "message")
    assert_equal was, sends.count

    approvals = Approval.count
    Run.find(call_as(:agent, digest:, quote: "pode mudar o nome").dig("data", "run")).execute_now
    assert_equal [ NEW, approvals ], [ drive[@folder]["name"], Approval.count ], outcome
    assert_equal %w[ gate_required forbidden_presence ], %i[ agent unattended ].map { call_as(it, "rename_back", digest: rename.dig("back", "digest")).dig("error", "code") }

    # Over a name somebody gave, only his literal yes will do.
    drive[@folder]["name"] = HIS
    titled "Pães"
    change_names
    over = rename.dig("over", "digest")
    assert_equal "gate_required", call_as(:agent, "rename_over", digest: over, quote: "pode mudar o nome").dig("error", "code")
    assert_equal %w[ gate_required forbidden_presence ], %i[ agent unattended ].map { call_as(it, "rename_over", digest: over).dig("error", "code") }
    Run.find(call_as(:agent, "rename_over", digest: over, quote: "aprovo").dig("data", "run")).execute_now
    assert_equal "OPP-0091: Pães", drive[@folder]["name"]
  end

  test "the runner itself lets no unattended run through, nor an agent alone, nor what changes a name somebody gave" do
    titled "Encomendas de Páscoa"
    payload = plan.payload.deep_stringify_keys
    go = ->(who, action: "rename", of: payload) { acting_as(who) { Doors::AgentRun.interactive("opportunity_drive", action:, payload: of) } }
    turns.clear

    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence, system: Brain::Error::ForbiddenPresence }.each { |who, refusal| assert_raises(refusal, who.to_s) { go.(who) } }
    %w[ rename_over remove make ].each { |action| assert_raises(Brain::Error::GateRequired, action) { go.(:owner, action:) } }
    assert_raises(ArgumentError) { go.(:owner, of: payload.merge("given" => [])) }
    assert_raises(ArgumentError) { go.(:owner, of: OpportunityDrive::Entry.find!(CODE).removing.payload) }
    assert_empty turns
  end

  private
    def names = [ drive[@folder]["name"], drive[page]["name"] ]
    def sends = Run.where(kind: "folder_send").order(:id)
    def outcome = sends.last.reload.steps.sole.message
    def page = docs.keys.sole
    def shown = OpportunityDrive::ShowFolders.call("code" => CODE)["folders"].sole
    def rename = shown["rename"]
    def closing_done? = shown.dig("closing", "done")
    def plan = OpportunityDrive::Entry.find!(CODE).to_rename
    def back = OpportunityDrive::Entry.find!(CODE).to_rename_back
    def gate_text = Nokogiri::HTML5.fragment(response.body[/<dialog.*<\/dialog>/m]).text.squish
    def ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]

    def titled(title) = acting_as(:owner) { Opportunities::Opportunity.find_by!(code: CODE).rename(title) }
    def ends(status) = acting_as(:owner) { Opportunities::Opportunity.find_by!(code: CODE).change_status(status, reason: "ficou decidido na reunião") }

    # The button as the page drew it, with what it carries.
    def press_on_the_page(act)
      get "/portfolio/pastas/#{CODE}"
      form = css_select("form[action='/opportunity_drive/#{act}']").sole
      post "/opportunity_drive/#{act}", params: form.css("input[type=hidden]").to_h { [ it["name"], it["value"] ] }, headers: PAGE
    end

    def press(act, **more)
      get dev_session_path
      post "/opportunity_drive/#{act}", params: { code: CODE, **more }, headers: PAGE
      assert_response :see_other, response.body.first(2000)
    end

    def ask(act, **more)
      get dev_session_path
      post "/opportunity_drive/#{act}", params: (@asked = { code: CODE, **more }).dup, headers: PAGE
      @act = act
    end

    def accept(kind: "folder_send", run: true)
      post "/opportunity_drive/#{@act}", params: @asked.merge(gate: { ticket: }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      Run.where(kind:).order(:id).last.execute_now if run
    end

    def change_names(act = "rename")
      press act, digest: rename.dig(act == "rename" ? "apply" : "back", "digest")
      sends.last.execute_now
    end

    def with_one_pager
      ask "page_make", detail: "## Proposta\nUm caderno de encomendas no balcão."
      accept kind: "page_send"
      @page_name = drive[page]["name"]
    end

    def again(run = sends.last)
      assert acting_as(:owner) { run.reload.retry }
      run.reload.execute_now
    end

    def call_as(presence, act = "rename", **body)
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write relay ], presence: presence.to_s }) do
        post "/opportunity_drive/#{act}.json", params: { code: CODE, **body }.to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer t" }
      end
      response.parsed_body
    end
end
