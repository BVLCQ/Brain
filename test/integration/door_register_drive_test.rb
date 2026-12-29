require "test_helper"

# How each send to his Drive reads on its door's register (P6-08b, Doors::Register): by what the look after it found, and never by what the agent that
# wrote says of itself (spec/06 §7). Each goes as it does in the app; the agent and the Drive are fake.
class DoorRegisterDriveTest < ActionDispatch::IntegrationTest
  include FakeCopies, QueryCounting, ConnectorsAlone

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" }.freeze
  CODE, PAPER = "OPP-0091", "SRC-0902"
  # What the agent says it made and did not.
  INVENTED = ->(asked, as) { { status: "ok", as => { id: "inventado-pelo-agente-demo", name: asked["name"], parent: asked["root"] || asked["folder"], folder: true, trashed: false } } }

  setup { open_the_drive }

  test "a folder is said as made once the look after found it, whatever the agent that made it answered" do
    send_folder
    assert_register %w[ looked done looked ], "O seu agente diz que a pasta está lá."
    assert_select "[data-door-run=done]", text: /terminou.*Ao fim do pedido, em \d\d\/\d\d\/\d{4} \d\d:\d\d:/m

    drive.delete(drive.keys.last)
    self.mute = true
    send_folder
    assert_register %w[ looked done looked ], "O seu agente diz que a pasta está lá.", of: 3
  end

  test "a folder nobody confirmed is never said as made: untrue, unknown, cut before and cut after" do
    { "ela não apareceu" => -> { self.late = true; self.bends = ->(document, asked) { asked["act"] ? INVENTED.(asked, :folder) : document } },
      "não sabe se a pasta foi criada" => -> { self.dies = :after; self.late = true },
      "não respondeu a tempo" => -> { self.dies = :before } }.each do |words, trouble|
      afresh
      trouble.call
      send_folder
      assert_register %w[ looked unconfirmed looked ], words, of: 3
    end

    afresh
    the_last_look_fails { it["act"] }
    send_folder
    assert_register %w[ unseen unconfirmed looked ], "não sabe se a pasta foi criada", of: 3
    assert_select "[data-door-run=done]", count: 0
  end

  test "a look made later under the same yes changes what the send says, and there is still one ending" do
    self.dies, self.late = :after, true
    send_folder
    assert_register %w[ looked unconfirmed looked ], "não sabe se a pasta foi criada"
    self.dies = self.late = nil
    acting_as(:owner) { Run.last.retry }
    Run.last.execute_now
    assert_register %w[ looked looked done looked ], "O seu agente diz que a pasta está lá."
  end

  test "another yes has an ending of its own, and the one before keeps its own, with its hour" do
    self.dies, self.late = :after, true
    send_folder
    self.dies = self.late = nil
    travel 2.hours
    send_folder
    open_register
    assert_equal %w[ looked looked unconfirmed looked ], states
    said = css_select("[data-door-ending]").map { it.text.squish }
    assert_match(/Já havia ali|está lá/, said.first)
    assert_match(/Ao fim do pedido, em .*não sabe se a pasta foi criada/, said.second)
    assert_not_equal(*said.map { it[/em (\S+ \d\d:\d\d):/, 1] })
  end

  test "two sends of the same payload in the same instant are told apart by their yes" do
    freeze_time
    self.bends = ->(_document, _asked) { { nada: 1 } }
    send_folder
    self.bends = nil
    send_folder
    open_register
    assert_equal 1, EgressEntry.door_runs.pluck(:payload_digest).uniq.size
    assert_equal %w[ looked done looked unseen ], states
    assert_equal Run.where(kind: "folder_send").order(id: :desc).map { it.steps.sole.message }, css_select("[data-door-ending] .b-theirs-box").map(&:text)
  end

  test "one that wrote nothing has its ending on the look: a folder that was there, and a look that failed" do
    put "OPP-0091: minha"
    send_folder
    assert_register %w[ looked ], "Já havia ali uma pasta"
    self.bends = ->(_document, _asked) { { nada: 1 } }
    send_folder
    assert_register %w[ unseen ], Run.last.steps.sole.message, of: 1
  end

  test "while nobody looked after the write, says that the agent said it, and that Brain did not check" do
    seen = nil
    self.bends = lambda do |document, asked|
      seen = Doors::Register.new("opportunity_drive").lines.map(&:state) if turns.size == 3 && !asked["act"]
      document
    end
    send_folder
    assert_equal %w[ under_way unchecked looked ], seen

    Run.last.steps.sole.update_columns(state: "rodando", message: nil)
    Run.last.update_columns(status: "rodando")
    assert_register %w[ looked unchecked looked ], nil
    assert_select "[data-door-run=unchecked]", text: /O agente disse que fez\. O Brain ainda não conferiu\./

    Run.where(kind: "folder_send").update_all(kind: "de_outra_versao")
    assert_register %w[ looked unknown looked ], nil
    assert_select "[data-door-run=unknown]", text: /O agente disse que fez\. Nada aqui diz se o Brain conferiu depois\./
  end

  test "a one-pager's two writes are one act: the first is a part, and the last has the ending" do
    send_folder
    send_page
    assert_register %w[ looked done part looked ], "O seu agente diz que o one-pager está lá, com o texto que você aprovou.", of: 4
    assert_select "[data-door-run=part]", text: /O agente disse que fez\. Foi uma etapa de um pedido: como ele acabou é dito na última etapa dele\./

    { [ :write, :before ] => %w[ looked unconfirmed part looked ], [ :create, :before ] => %w[ looked unconfirmed looked ] }.each do |cut, expected|
      afresh
      send_folder
      self.cuts = cut
      send_page
      assert_equal "falhou", Run.last.status
      assert_register expected, Run.last.steps.sole.message, of: expected.size
    end

    afresh
    send_folder
    the_last_look_fails { it["requests"] }
    send_page
    assert_register %w[ unseen unconfirmed part looked ], "não conseguiu conferir se ele entrou", of: 4
  end

  test "a send split between two pages has its ending on one of them alone" do
    send_folder
    send_page
    seen = Doors::Register.new("opportunity_drive").lines.first(4)
    split = seen.map { |line| Doors::Register.new("opportunity_drive", before: line.entry.id).lines.first(4) }
    assert_equal [ %w[ done part looked ], %w[ part looked ], %w[ looked ] ], split.first(3).map.with_index { |lines, cut| lines.first(3 - cut).map(&:state) }
    assert_equal [ 1, 0, 0 ], split.first(3).map.with_index { |lines, cut| lines.first(3 - cut).count { it.ending&.words } }
  end

  test "a copy that did not go as it was approved is not said as made" do
    send_folder
    acting_as(:owner) { DocLink.link(target: CODE, ref: PAPER, kind: "fonte") }
    send_copy
    assert_register %w[ looked done part looked ], "O seu agente diz que a cópia está em Fontes, com o texto que você aprovou.", of: 4

    drive.reject! { |_, it| it["file"] }
    self.writes = ->(text) { text.first(10) }
    send_copy
    assert_register %w[ looked unconfirmed looked ], I18n.t("doors.copy.sending.differs"), of: 3

    drive.reject! { |_, it| it["file"] }
    self.writes = nil
    the_last_look_fails { it["text"] }
    send_copy
    assert_register %w[ unseen unconfirmed looked ], I18n.t("doors.copy.sending.unknown"), of: 3
  end

  test "says whose yes each went under: the one that stays, in a round, and none for the names he changed at one press" do
    open_register
    post "/opportunity_drive/sync", headers: PAGE
    post "/opportunity_drive/sync", params: { gate: { ticket: } }, headers: PAGE
    with_connectors_alone { round }
    open_register
    assert_equal %w[ looked done looked ] * 2, states
    assert_select "[data-door-run]", text: /feito pelo Auto-sync, sem ninguém presente · levado pelo agente Claude Code · pelo sim que você deixou valendo em/, count: 6

    acting_as(:owner) { Opportunities::Opportunity.find_by!(code: CODE).rename("Encomendas de Páscoa") }
    get "/portfolio/pastas/#{CODE}"
    form = css_select("form[action='/opportunity_drive/rename']").sole
    post "/opportunity_drive/rename", params: form.css("input[type=hidden]").to_h { [ it["name"], it["value"] ] }, headers: PAGE
    Run.where(kind: "folder_send").last.execute_now
    assert_register %w[ looked done looked ], "O nome no Drive é o que você pediu.", of: 3
    assert_select "[data-door-run=done]", text: /pedido por você · levado pelo agente Claude Code · sem aprovação à parte: bastou o seu pedido/, count: 1
  end

  test "leads each line to the record's own page, and to the page of them all, by its name, once the record is not here" do
    send_folder
    open_register
    root = DoorSetting.page("opportunity_drive").path
    assert_equal [ [ "#{root}/#{CODE}", "Abrir #{CODE}" ] ], css_select("[data-door-run] a").map { [ it["href"], it.text ] }.uniq

    Run.where(kind: "folder_send").find_each { |run| run.update_columns(arguments: run.arguments.deep_merge("payload" => { "code" => "OPP-9999" })) }
    digest = Approval.digest(Run.last.arguments["payload"])
    EgressEntry.where(door: "opportunity_drive").update_all(payload_digest: digest)
    open_register
    assert_equal [ [ root, "Abrir a página" ] ], css_select("[data-door-run] a").map { [ it["href"], it.text ] }.uniq
    assert_select "[data-door-run]", text: /OPP-9999/, count: 3
  end

  test "asks as many queries for many sends as for one" do
    send_folder
    open_register
    few = queries_in { open_register }
    4.times { send_folder }
    assert_equal few, queries_in { open_register }
  end

  private
    # A Drive with nothing of before in it, and an agent that does as it is told.
    def afresh
      drive.replace(FakeDrive::ROOT => drive[FakeDrive::ROOT])
      self.bends = self.dies = self.late = self.mute = self.cuts = self.writes = nil
    end

    # The first look after a turn the block knows as the one that writes says nothing Brain can read.
    def the_last_look_fails
      wrote = false
      self.bends = ->(document, asked) { yield(asked) ? document.tap { wrote = true } : (wrote ? { nada: 1 } : document) }
    end

    def send_folder = go("make", "folder_send", code: CODE)
    def send_page = go("page_make", "page_send", code: CODE, detail: "## Proposta\nUm caderno de encomendas no balcão.")
    def send_copy = go("copy_make", "copy_send", code: CODE, original: PAPER)

    def go(act, kind, **params)
      get dev_session_path
      post "/opportunity_drive/#{act}", params: params.dup, headers: PAGE
      post "/opportunity_drive/#{act}", params: params.merge(gate: { ticket: }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      Run.where(kind:).last.execute_now
    end

    def ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]

    def open_register
      get dev_session_path
      get settings_doors_path(porta: "opportunity_drive")
      assert_response :success
    end

    def states(of: nil) = css_select("[data-door-run]").map { it["data-door-run"] }.then { of ? it.first(of) : it }

    # The states of the newest lines, and the words of the one ending they have between them.
    def assert_register(expected, words, of: nil)
      open_register
      assert_equal expected, states(of:)
      endings = css_select("[data-door-run]").first(expected.size).flat_map { it.css("[data-door-ending]").map { |ending| ending.text.squish } }
      assert_equal (words ? 1 : 0), endings.size, endings.inspect
      assert_includes endings.sole, words if words
    end
end
