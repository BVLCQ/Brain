require "test_helper"

# Deixar como está (P6-06j, J-05, ADR-0034 item 11): a line of the Resumo that is his stays his, and Brain asks no more about it while its text in Brain, and why it is his, are the
# ones he answered. The agent, the Drive and its Docs are fake.
class OpportunityLeftLinesTest < ActionDispatch::IntegrationTest
  include FakeOnePagers

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" }.freeze
  CODE = "OPP-0091"
  LEFT, BACK = %w[ door_setting_line_left door_setting_line_brought_back ]

  setup do
    open_the_drive
    ask "make"
    accept "folder_send"
    ask "page_make", detail: "## Proposta\nUm caderno de encomendas no balcão."
    accept
    change problem: "os pedidos se perdem"
    body.type_in "brain:problema", "MEU "
    sync
    assert_equal [ "problema" ], asked_lines
    turns.clear
  end

  test "a line he leaves is off the list, stays as he wrote it, and is asked about again when he says so" do
    his, sent, yeses = body.text, sends.count, Approval.count
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager-apart] [data-command=drive-line-leave]", "Deixar como está"
    leave
    assert_response :see_other
    assert_equal [ [], [ "problema" ] ], [ asked_lines, left_lines ]
    assert_equal [ his, sent, yeses, [] ], [ body.text, sends.count, Approval.count, turns ], "nothing goes to Drive, and it is no yes to a run"

    %W[ /portfolio/pastas/#{CODE} /portfolio/pastas ].each do |path|
      get path
      assert_select "[data-one-pager-apart]", 0, path
      assert_select "[data-one-pager-left] li", /Problema/
    end
    press "bring_line_back"
    assert_equal [ [ "problema" ], [] ], [ asked_lines, left_lines ]
    press "bring_line_back"
    assert_match "Você não deixou esta linha como está", response.body
    assert_equal [ 1, 1 ], [ LEFT, BACK ].map { recorded(it) }
  end

  test "a page left open says nothing of a line that changed since, in Brain or in why it is his" do
    read = digest
    change problem: "ninguém anota"
    leave read
    assert_match "Esta linha mudou depois que você a leu", response.body
    assert_equal [ [ "problema" ], 0 ], [ asked_lines, recorded(LEFT) ]

    read = digest
    copy_it_to_another_tab
    sync
    leave read
    assert_match "Esta linha mudou depois que você a leu", response.body
    assert_equal [ [ "problema" ], 0 ], [ asked_lines, recorded(LEFT) ]
  end

  test "two tabs leave it once" do
    read = digest
    leave read
    leave read
    assert_match "Esta linha não espera nada de você", response.body
    assert_equal 1, recorded(LEFT)
    press "bring_line_back"

    # Both had read it before either wrote: the other tab's word lands behind what this request read, by a hand the query cache does not see.
    meanwhile(:leave!, Event.where(action: LEFT).last) { leave read }
    assert_response :see_other
    assert_equal [ 2, [ "problema" ] ], [ recorded(LEFT), left_lines ]
    meanwhile(:bring_back!, Event.where(action: BACK).last) { press "bring_line_back" }
    assert_response :see_other
    assert_equal [ 2, [ "problema" ] ], [ recorded(BACK), asked_lines ]
  end

  test "leaves one line alone, and the other of the same Resumo is still asked about" do
    body.type_in "brain:sugestao", "MINHA "
    sync
    assert_equal %w[ problema sugestao ], asked_lines
    leave
    assert_equal [ %w[ sugestao ], %w[ problema ] ], [ asked_lines, left_lines ]
    get "/portfolio/pastas/#{CODE}"
    assert_equal [ [ "Sugestão" ], [ "Problema" ] ], %w[ apart left ].map { |list| css_select("[data-one-pager-#{list}] li span.font-medium").map(&:text) }
  end

  test "Desfazer is Voltar a perguntar, and the other way round" do
    leave
    undo LEFT
    assert_equal [ [ "problema" ], 1 ], [ asked_lines, recorded(BACK) ]
    undo BACK
    assert_equal [ [ "problema" ], 2 ], [ left_lines, recorded(LEFT) ]
  end

  test "a left line is never written, whatever else goes" do
    leave
    his = body.in_range("brain:problema")
    change suggestion: "um caderno"
    sync
    assert_equal [ "um caderno", his ], %w[ sugestao problema ].map { body.in_range("brain:#{it}") }
    assert_equal [ [], [ "problema" ] ], [ asked_lines, left_lines ], "a look that finds it the same asks nothing again"
  end

  test "it is asked about again when its text changes in Brain, and not for the text he answered" do
    leave
    change problem: "ninguém anota"
    assert_equal [ [ "problema" ], [] ], [ asked_lines, left_lines ]
    change problem: "os pedidos se perdem"
    assert_equal [ [], [ "problema" ] ], [ asked_lines, left_lines ]

    # Only his last word on it counts.
    change problem: "ninguém anota"
    leave
    change problem: "os pedidos se perdem"
    assert_equal [ "problema" ], asked_lines
  end

  test "it is asked about again when why it is his changes, and not for the reason he answered" do
    leave
    copy_it_to_another_tab
    sync
    assert_equal [ "problema" ], asked_lines
    assert_match "está fora do lugar", shown["apart"].sole["why"]
    drive[docs.keys.sole].delete("other_tab")
    sync
    assert_equal [ "problema" ], left_lines

    body.unname "brain:problema"
    sync
    assert_equal [ "problema" ], asked_lines
  end

  test "it is asked about again when it was Brain's in between" do
    leave
    change problem: body.in_range("brain:problema")
    sync
    assert_empty shown["apart"]
    leave "nenhum"
    assert_match "Esta linha não espera nada de você", response.body

    body.type_in "brain:problema", "OUTRO "
    change problem: "os pedidos se perdem"
    sync
    assert_equal [ "problema" ], asked_lines
  end

  test "a one-pager that is gone has no line to leave, and what he said of it is no word on another" do
    read = digest
    leave read
    docs.values.sole["trashed"] = true
    sync
    assert_empty shown["apart"]
    [ -> { leave read }, -> { press "bring_line_back" } ].each { |act| assert_no_difference(-> { Event.count }) { act.call } }

    ask "page_make", detail: "## Proposta\nOutro."
    accept
    unless shown["state"] == "there"
      ask "page_make", detail: "## Proposta\nOutro."
      accept
    end
    body.type_in "brain:problema", "MEU "
    sync
    assert_equal [ [ "problema" ], [] ], [ asked_lines, left_lines ]
  end

  test "an opportunity that is no longer there has no line to leave, and what he said of one is still undone" do
    read = digest
    leave read
    Opportunities::Opportunity.where(code: CODE).delete_all
    leave read
    assert_match "não existe", response.body
    get "/portfolio/pastas"
    assert_response :success
    undo LEFT
    assert_empty drive_door.lines_left
  end

  test "no agent alone leaves a line, or asks again, and his words through one do, to what it showed him" do
    refused = ->(act) { assert_equal %w[ gate_required forbidden_presence ], %i[ agent unattended ].map { call_as(it, act).dig("error", "code") }, act }
    assert_equal [ "owner_act" ], ExtensionCommand.served.select { it.name.in?(%w[ opportunity_drive.leave_line opportunity_drive.bring_line_back ]) }.map { it.declaration.kind }.uniq
    read = digest
    refused.call("leave_line")
    assert_equal "usage", call_as(:agent, "leave_line", quote: "pode deixar como está", digest: nil).dig("error", "code")
    assert_equal [ "problema" ], asked_lines

    assert_equal true, call_as(:agent, "leave_line", quote: "pode deixar como está", digest: read).dig("data", "left")
    refused.call("bring_line_back")
    assert_equal [ "problema" ], left_lines
    assert_equal [ "chat", "pode deixar como está" ], Event.where(action: LEFT).sole.then { [ it.source, it.quote ] }
    assert_raises(Brain::Error) { acting_as(:agent) { Event.where(action: LEFT).sole.undo } }
    assert_equal false, call_as(:agent, "bring_line_back", quote: "pergunte de novo").dig("data", "left")
  end

  test "keeps no text of his line, nor of Brain's, in what it records" do
    leave
    assert_equal %w[ code door line question ], Event.where(action: LEFT).sole.particulars.keys.sort
    assert_no_match(/MEU|pedidos/, Event.where(action: LEFT).sole.attributes.to_json)
  end

  private
    def body = docs.values.sole["body"]
    def sends = Run.where(kind: "page_send").order(:id)
    def shown = OpportunityDrive::ShowFolders.call("code" => CODE)["folders"].sole["one_pager"]
    def asked_lines = shown["apart"].reject { it["left"] }.pluck("row")
    def left_lines = shown["apart"].select { it["left"] }.pluck("row")
    def digest = shown["apart"].find { it["row"] == "problema" }&.fetch("digest")
    def recorded(action) = Event.where(action:).count
    def ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
    def change(**columns) = Opportunities::Opportunity.find_by!(code: CODE).update_columns(columns)
    def copy_it_to_another_tab = drive[docs.keys.sole]["other_tab"] = [ "brain:problema" ]
    def leave(read = digest) = press("leave_line", digest: read)
    def undo(action) = acting_as(:owner) { Event.where(action:).last.undo }

    # Records that event once more when the command has read and is about to write, past the query cache.
    def meanwhile(write, event)
      original = Brain::Extensions::OnePagers.method(write)
      columns = Event.column_names.without("id").join(", ")
      insert = "INSERT INTO events (#{columns}) SELECT #{columns} FROM events WHERE id = #{event.id}"
      Brain::Extensions::OnePagers.define_singleton_method(write) { |*args, **named| Event.connection.raw_connection.execute(insert); original.call(*args, **named) }
      yield
    ensure
      Brain::Extensions::OnePagers.define_singleton_method(write, original)
      Event.connection.clear_query_cache
    end

    def press(act, **more)
      get dev_session_path
      post "/opportunity_drive/#{act}", params: { code: CODE, line: "problema", **more }, headers: PAGE
    end

    def ask(act, **more)
      get dev_session_path
      post "/opportunity_drive/#{act}", params: (@asked = { code: CODE, **more }).dup, headers: PAGE
      @act = act
    end

    def accept(kind = "page_send")
      post "/opportunity_drive/#{@act}", params: @asked.merge(gate: { ticket: }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      Run.where(kind:).order(:id).last.execute_now
    end

    def sync
      ask "page_sync"
      accept
    end

    def call_as(presence, act, **more)
      body = { code: CODE, line: "problema", **({ digest: } if act == "leave_line"), **more }.compact
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write relay ], presence: presence.to_s }) do
        post "/opportunity_drive/#{act}.json", params: body.to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer t" }
      end
      response.parsed_body
    end
end
