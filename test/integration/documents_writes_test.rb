require "test_helper"

# The drop zone's two commands (P3-12c, E-16): `inbox.capture` copies the owner's files into Brain, `inbox.move` moves
# them, behind the confirm gate whose dialog shows every file it will take from its place. Both faces answer the same
# model call, and every presence is held to it: the owner, in person or relayed; an agent alone and an unattended run
# never point Brain at paths.
class DocumentsWritesTest < ActionDispatch::IntegrationTest
  include DropFixtures

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] }
  }.freeze

  setup do
    travel_to Time.utc(2026, 12, 18, 10)
    @root = drop_folder
    @file = @root.join("contrato.pdf")
    File.write(@file, "Contrato da reforma da padaria")
    @folder = @root.join("notas")
    Dir.mkdir(@folder)
    @nota = @folder.join("nota.md")
    File.write(@nota, "# Nota da obra")
  end

  # A Turbo form submit from a page of Brain's, as the owner's browser sends one.
  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/documentos" }.freeze

  test "copies from the owner's form, leaves the files where they are and offers Desfazer" do
    sign_in

    post documents_captures_path, params: { document: { paths: [ @file.to_s, @folder.to_s ] } }

    assert_redirected_to documents_path
    assert_equal [ "copiado", "copiado" ], Original.where(origin: "copiado").order(:id).pluck(:origin)
    assert File.exist?(@file.to_s), "a copy leaves the original where it was"
    assert File.exist?(@nota.to_s)

    follow_redirect!
    assert_select "#toasts", text: /2 originais na caixa de entrada/
    assert_select "[data-inbox] [data-document]", count: 4
  end

  test "names the duplicates and the links it skipped, and Cancelar o envio takes the drop back whole" do
    @link = @root.join("atalho")
    File.symlink(@file, @link)
    sign_in
    acting_as(:owner) do
      Original.capture(io: StringIO.new(File.read(@file)), filename: "contrato.pdf")
    end
    stored = Original.count

    post documents_captures_path, params: { document: { paths: [ @file.to_s, @link.to_s, @nota.to_s ] } }
    follow_redirect!

    assert_select "[data-drop-report]"
    assert_select "[data-duplicates]", text: /tem o mesmo conteúdo de/
    assert_select "[data-duplicates]", text: /SRC-\d+/
    assert_select "a", text: "Ligar ao existente"
    assert_select "button", text: "Cancelar o envio"
    assert_select "[data-skipped]", text: @link.to_s
    assert_equal stored + 1, Original.count, "the duplicate is not stored again"

    undo = Original.order(:id).last.events.where(action: "original_captured").sole
    post event_undo_path(undo.id)
    assert_redirected_to root_path
    assert_equal "descartado", Original.order(:id).last.reload.status
    assert File.exist?(@nota.to_s), "a copy's undo takes no file away"
  end

  test "the move asks the gate on the exact paths, and Aceitar takes the files away" do
    sign_in

    post documents_moves_path, params: { document: { paths: [ @nota.to_s ] } }, headers: PAGE
    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=confirm]"
    assert_select "[data-gate-preview]", text: /leva #{@nota}/
    assert_select "[data-gate-act]", text: /Mover para o Brain/
    assert_select "[data-gate-when]", text: "Os arquivos abaixo saem do lugar deles neste computador e passam a ficar no Brain, que guarda o conteúdo, o nome, a data e as permissões. As etiquetas, os comentários e os outros atributos que o sistema põe num arquivo se perdem, e o Desfazer não os devolve. Confira um por um e aceite."
    ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]

    post documents_moves_path, params: { document: { paths: [ @nota.to_s ] },
      gate: { ticket:, typed: Gate::TYPED_CONSENT } }

    assert_redirected_to documents_path
    assert_not File.exist?(@nota.to_s), "the confirmed source is taken away"
    assert File.directory?(@folder), "the folder itself stays"
    original = Original.where(origin: "movido").sole
    assert_equal @nota.expand_path.to_s, original.events.where(action: "original_captured").sole.particulars["moved_from"]
    approval = Approval.order(:id).last
    assert_equal [ "inbox.move", "ui" ], [ approval.command, approval.via ]

    follow_redirect!
    assert_select "#toasts", text: /1 original movido para o Brain/
  end

  test "a ticket whose drop already ran approves once, and the replay runs nothing" do
    sign_in
    post documents_moves_path, params: { document: { paths: [ @nota.to_s ] } }, headers: PAGE
    ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]

    post documents_moves_path, params: { document: { paths: [ @nota.to_s ] }, gate: { ticket:, typed: Gate::TYPED_CONSENT } }, headers: PAGE
    assert_response :redirect
    follow_redirect!
    assert_equal 1, Approval.count

    sign_in
    assert_no_difference -> { Original.count }, -> { Approval.count } do
      post documents_moves_path, params: { document: { paths: [ @nota.to_s ] }, gate: { ticket:, typed: Gate::TYPED_CONSENT } }, headers: PAGE
    end
    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=confirm]"
    assert_select "[data-gate-error]", text: /o conteúdo mudou/, message: "the file it bound is gone from its place"
    assert_select "[data-gate-preview]", text: /nenhum arquivo novo para levar/
  end

  test "the model's word reaches the owner's page as a toast, never an error page" do
    sign_in

    post documents_captures_path, params: { document: { paths: [ @root.join("ausente.pdf").to_s ] } }

    assert_redirected_to documents_path
    follow_redirect!
    assert_select "[data-missing]", text: @root.join("ausente.pdf").to_s
    assert_select "#toasts", text: /Nada trazido: veja o motivo de cada um/

    post documents_captures_path, params: { document: { paths: [ @root.join("vazia").tap(&:mkpath).to_s ] } }
    follow_redirect!
    assert_select "#toasts", text: /Nada trazido: não havia o que trazer nesses caminhos/
    assert_select "[data-drop-report]", count: 0
  end

  # After Cancelar o envio they are in no inbox. An agent alone never brings back what the owner discarded (#70).
  test "says that files sent again are originals he had discarded, and one press brings them all back" do
    sign_in
    paths = [ @file.to_s, @nota.to_s ]
    post documents_captures_path, params: { document: { paths: } }
    captured = Original.where(origin: "copiado").order(:id).to_a
    events = captured.map { it.events.sole.id }
    post event_undo_path(events.last), params: { together: [ events.first ] }

    post documents_captures_path, params: { document: { paths: } }
    follow_redirect!
    assert_select "#toasts", text: /2 já estavam no Brain, em originais descartados: nada foi gravado de novo/
    assert_select "[data-discarded]", count: 2
    form = css_select("form:has([data-command=bring-back])").sole

    as_token("agente-relay") { post_json documents_captures_path, paths: [ @file.to_s ], quote: "traz o contrato" }
    discarded = response.parsed_body.dig("data", "discarded")
    assert_equal [ captured.first.code ], discarded.pluck("code")
    as_token("agente") { post_json event_undo_path(discarded.sole["event"]) }
    assert_response :forbidden
    assert_equal %w[ descartado descartado ], captured.map { it.reload.status }

    sign_in
    post form["action"], params: { together: form.css("[name='together[]']").map { it["value"] } }
    assert_equal %w[ inbox inbox ], captured.map { it.reload.status }
  end

  test "answers both faces as the owner, and records the relay's quote" do
    sign_in
    post "#{documents_captures_path}.json", params: { paths: [ @file.to_s ] }, headers: { "Accept" => "application/json" }
    assert_response :success
    assert_equal "copiado", Original.order(:id).last.origin

    as_token("agente-relay") do
      assert_difference -> { Original.count }, 1 do
        post_json documents_captures_path, paths: [ @nota.to_s ], quote: "traz as notas da obra"
      end
    end
    assert_response :success
    original = Original.order(:id).last
    assert_equal "copiado", original.origin
    event = original.events.where(action: "original_captured").sole
    assert_equal [ "agent", "declarado", "chat", "traz as notas da obra" ],
      [ event.presence, event.prov, event.source, event.quote ]
    assert File.exist?(@nota.to_s)
  end

  test "refuses an agent alone, an unattended run and a read token, on both commands" do
    as_token("agente") do
      post_json documents_captures_path, paths: [ @file.to_s ]
      assert_response :forbidden
      assert_equal "gate_required", response.parsed_body["error"]["code"]

      post_json documents_moves_path, paths: [ @file.to_s ]
      assert_equal "gate_required", response.parsed_body["error"]["code"]
    end

    as_token("auto-sync") do
      post_json documents_captures_path, paths: [ @file.to_s ]
      assert_response :forbidden
      assert_equal "forbidden_presence", response.parsed_body["error"]["code"]
    end

    as_token("leitura") do
      post_json documents_captures_path, paths: [ @file.to_s ]
      assert_response :forbidden
      assert_equal "forbidden_presence", response.parsed_body["error"]["code"]
    end

    assert_empty Original.where(origin: %w[ copiado movido ]), "nothing was stored"
    assert File.exist?(@file.to_s)
  end

  test "judges the paths like any list: capped, bounded, from one place" do
    sign_in
    many = Array.new(51) { |n| @root.join("arquivo-#{n}.txt").to_s }
    post documents_captures_path, params: { document: { paths: many } }
    assert_redirected_to documents_path
    follow_redirect!
    assert_select "#toasts .alert", text: /O parâmetro paths passa de 50 itens/

    post documents_captures_path, params: { document: { paths: [ "x" * 1_001 ] } }
    assert_redirected_to documents_path
    follow_redirect!
    assert_select "#toasts .alert", text: /O parâmetro paths\/0 passa de 1000 caracteres/
  end

  test "refuses a blank drop in Brain's words, on both faces" do
    sign_in
    post documents_captures_path, params: { document: { paths: [ "", " " ] } }
    assert_redirected_to documents_path
    follow_redirect!
    assert_select "#toasts .alert", text: /diga o que trazer/

    as_token("agente-relay") do
      post_json documents_captures_path, paths: [], quote: "traz nada"
      assert_response :unprocessable_content
      assert_match "diga o que trazer", response.parsed_body["error"]["message"]
    end
  end

  # --- the ticket binds the files the dialog showed -------------------------------------------------------------------

  # What happens in the folder while the dialog is open. Each is a move the owner did not approve.
  MEANWHILE = {
    "a file is added" => ->(folder, _) { folder.join("nunca-visto.txt").write("novo") },
    "a file is changed" => ->(_, file) { file.write("outro texto") },
    "a file is changed with its size and time put back" => ->(_, file) { file.stat.mtime.then { |at| file.write(file.read.reverse) && File.utime(at, at, file) } },
    "a file is replaced" => ->(_, file) { File.write("#{file}.novo", file.read) && File.rename("#{file}.novo", file) },
    "a file is swapped for a folder" => ->(_, file) { file.delete && file.mkdir && file.join("dentro.md").write("dentro") },
    "a file leaves" => ->(_, file) { file.delete }
  }.freeze

  MEANWHILE.each do |what, act|
    test "refuses the ticket when #{what} after the dialog opened, and shows the dialog again with what is there" do
      sign_in
      second = drop_file(@folder.join("segunda.md"))
      ticket = ticket_for(@folder)
      act.call(@folder, @nota)
      before = @folder.glob("**/*").select(&:file?).to_h { [ it, it.read ] }

      assert_no_difference -> { Original.count }, -> { Approval.count } do
        accept ticket, @folder
      end

      assert_response :unprocessable_content
      assert_select "[data-gate-error]", text: /mudou/
      assert_equal before, @folder.glob("**/*").select(&:file?).to_h { [ it, it.read ] }
      assert_select "[data-gate-preview]", text: /#{second}/
      before.each_key { |file| assert_select "[data-gate-preview]", text: /#{Regexp.escape(file.to_s)}/ }

      accept fresh_ticket, @folder
      assert_redirected_to documents_path
      assert_empty @folder.glob("**/*").select(&:file?), "the new dialog's yes takes what it showed"
    end
  end

  # --- the look before the copies, and the one that counts ------------------------------------------------------------

  # The files are copied before the transaction, and the gate asks again inside it, of the disk as it is by then.
  MEANWHILE.each do |what, act|
    test "opens the gate again, with the copies gone and nothing written, when #{what} once its copy is made" do
      sign_in
      drop_file(@folder.join("segunda.md"))
      ticket = ticket_for(@folder)
      just_after(Original::Drop::Copy, :new) { |*| act.call(@folder, @nota) }

      assert_nothing_written { accept ticket, @folder }

      assert_response :unprocessable_content
      assert_select "[data-gate-error]", text: /mudou/
      assert_empty DropFixtures::Seam::HOOKS, "a copy had been made"
      there = @folder.glob("**/*").select(&:file?)
      assert_equal there.map { "leva #{it} do lugar dele" }.sort, css_select("[data-gate-preview]").text.lines.map(&:strip).grep(/\Aleva /).sort

      accept fresh_ticket, @folder
      assert_redirected_to documents_path
      assert_equal there.size, Original.where(origin: "movido").count
    end
  end

  test "walks the disk again inside the transaction, before that takes the write lock" do
    sign_in
    ticket = ticket_for(@nota)
    walks = []
    note = lambda do |*|
      transaction = ApplicationRecord.connection.current_transaction
      walks << [ ApplicationRecord.connection.open_transactions, transaction.materialized? ]
      just_before(Original::Drop::Plan, :new, &note)
    end
    just_before(Original::Drop::Plan, :new, &note)

    accept ticket, @nota
    assert_equal [ [ 1, true ], [ 2, false ] ], walks, "the test's own transaction, then the request's, which has asked SQLite for nothing yet"
    assert_not @nota.exist?

    walks.clear
    post documents_moves_path, params: { document: { paths: [ @file.to_s ] } }, headers: PAGE
    assert_equal [ [ 1, true ], [ 1, true ] ], walks, "the test's own alone: opening the dialog takes no transaction"
  end

  # Each of them the owner's own page could send. `ticket` is one that was good for this very file.
  REFUSED_EARLY = {
    "no ticket" => ->(_) { nil },
    "a ticket that is no ticket" => ->(_) { "inventado" },
    "a ticket for other files" => ->(_) { ticket_for(@file) },
    "a ticket for another place" => ->(ticket) { retold(ticket) { it["digest"] = Approval.digest({ command: "inbox.move" }) } },
    "another command's ticket" => ->(ticket) { retold(ticket) { it["command"] = "inbox.discard" } },
    "a ticket that expired" => ->(ticket) { travel(Gate::TICKET_TTL + 1.second) && ticket },
    "a ticket already used" => ->(ticket) { ticket.tap { use_and_keep(it) } }
  }.freeze

  REFUSED_EARLY.each do |what, given|
    test "makes no copy for #{what}" do
      sign_in
      ticket = instance_exec(ticket_for(@nota), &given)
      just_before(Original::Drop::Copy, :new) { |*| flunk "a copy was made" }

      assert_nothing_written { accept ticket, @nota }

      assert_response :unprocessable_content
      assert_select "dialog#gate-dialog[data-gate=confirm]"
      assert_select "[data-gate-error]", count: ticket ? 1 : 0
    end
  end

  # The folder leaves and comes back between the two looks, so the ticket is good again by the second, and there is no copy.
  test "never lets through inside the transaction what it did not copy before it" do
    sign_in
    ticket = ticket_for(@nota)
    away = "#{@folder}-longe"
    File.rename(@folder, away)
    just_after(Original::Drop::Plan, :new) { |*| File.rename(away, @folder) }
    just_before(Original::Drop::Copy, :new) { |*| flunk "copied with the write lock held" }

    assert_nothing_written { accept ticket, @nota }
    assert_response :unprocessable_content
    assert_select "[data-gate-preview]", text: /leva #{@nota} do lugar dele/

    DropFixtures::Seam::HOOKS.clear
    accept fresh_ticket, @nota
    assert_not @nota.exist?
  end

  # A relay has no ticket to compare, so the two looks are compared with each other.
  test "refuses a relay whose file changed once its copy was made, and leaves nothing" do
    just_after(Original::Drop::Copy, :new) { |*| @nota.write("outro texto") }

    as_token("agente-relay") do
      assert_nothing_written { post_json documents_moves_path, paths: [ @nota.to_s ], quote: "ok" }
      assert_equal "gate_required", response.parsed_body["error"]["code"]
      assert_match "mudou", response.parsed_body["error"]["message"]

      post_json documents_moves_path, paths: [ @nota.to_s ], quote: "ok"
      assert_equal 1, response.parsed_body["data"]["captured"].size
    end
  end

  test "copies nothing for a relay whose words are no yes, nor for an agent alone or an unattended run" do
    just_before(Original::Drop::Copy, :new) { |*| flunk "a copy was made" }

    { "agente-relay" => "pode ser", "agente" => nil, "auto-sync" => nil }.each do |token, quote|
      as_token(token) { assert_nothing_written { post_json documents_moves_path, **{ paths: [ @nota.to_s ], quote: }.compact } }
      assert_includes %w[ gate_required forbidden_presence ], response.parsed_body["error"]["code"]
    end
  end

  test "names every file of the largest move in the dialog, and what it leaves" do
    sign_in
    folder = drop_folder
    files = Array.new(50) { drop_file(folder.join("arquivo-#{it}.txt")) }
    File.symlink(files.first, folder.join("atalho"))
    key = drop_file(folder.join("master.key"))
    drop_file(folder.join(".oculto"))
    drop_file(folder.join("vai\nleva \u202Eoutro.txt")).then { files.pop.delete }

    ticket_for(folder, folder.join("ausente.md"))

    lines = css_select("[data-gate-preview]").text.lines.map(&:strip)
    assert_equal files.map { "leva #{it} do lugar dele" }.sort, lines.grep(/arquivo-\d+\.txt do lugar/).sort
    assert_includes lines, "leva #{folder}/vai\\u000Aleva \\u202Eoutro.txt do lugar dele"
    assert_equal 50, lines.grep(/\Aleva /).size
    assert_includes lines, "fica: #{folder}/atalho (link ou arquivo especial)"
    assert_includes lines, "fica: #{key} (do sistema, de chave, ou no meio de outro movimento)"
    assert_includes lines, "não está neste computador: #{folder}/ausente.md"
    assert_includes lines, "fica 1 arquivo ou pasta de nome oculto"
  end

  # exFAT and FAT, most USB sticks (PR #111's review): he learned only after the move that the undo could not bring it back.
  test "says before he confirms which files Desfazer cannot take back to their disk, and that copying keeps them there" do
    sign_in

    on_a_stick do
      ticket = ticket_for(@nota)
      warning = css_select("[data-gate-warning]").text
      assert_match "O Desfazer não devolve 1 destes arquivos. Ele está no disco PENDRIVE, e o formato desse disco", warning
      assert_match "vai existir só no Brain. Se quer que ele continue no disco, cancele e escolha Copiar.", warning
      assert_equal "leva #{@nota} do lugar dele, sem volta: vai existir só no Brain", css_select("[data-gate-preview]").text.lines.first.strip

      accept ticket, @nota
      assert_not @nota.exist?

      ticket_for(@folder.tap { drop_file(it.join("a.md")) && drop_file(it.join("b.md")) })
      assert_match "O Desfazer não devolve 2 destes arquivos.", css_select("[data-gate-warning]").text
    end

    ticket_for(@folder)
    assert_select "[data-gate-warning]", count: 0
  end

  test "tells an agent that moves for him which files the undo cannot take back" do
    on_a_stick do
      as_token("agente-relay") { post_json documents_moves_path, paths: [ @nota.to_s ], quote: "ok" }
    end
    assert_equal [ @nota.to_s ], response.parsed_body.dig("data", "one_way")

    as_token("agente-relay") { post_json documents_moves_path, paths: [ @file.to_s ], quote: "ok" }
    assert_equal [], response.parsed_body.dig("data", "one_way")
  end

  test "answers an undo whose disk is unplugged, or whose original the agent has processed, with what to do" do
    sign_in
    accept ticket_for(@nota), @nota
    original = Original.find_by!(origin: "movido")
    event = original.events.sole

    with_another_disk_in_the_place { post event_undo_path(event.id) }
    assert_equal "O disco de onde o arquivo saiu não está no lugar dele: está desligado, ou com outro nome. Nada mudou: ligue o disco e desfaça de novo.", flash[:alert]

    processed_as_agent original
    post event_undo_path(event.id)
    assert_equal "O agente já processou #{original.code}. Nada mudou: em Atividade, desfaça primeiro “processou #{original.code}”, e depois isto.", flash[:alert]
    as_token("agente-relay") { post_json event_undo_path(event.id), quote: "desfaz" }
    assert_match "#{original.code} já foi processado; nada mudou: desfaça primeiro o processamento", response.parsed_body["error"]["message"]

    sign_in
    get activity_path
    done = original.events.find_by!(action: "original_processed")
    assert_select "form[action=?]", event_undo_path(done.id)
    [ done, event ].each { post event_undo_path(it.id) }
    assert_equal "# Nota da obra", @nota.read
  end

  # Three files went back to the folder while the answer said "Nada mudou" (PR #111's second review).
  test "puts no file back when one of the move cannot be undone, and all of them once it can" do
    sign_in
    files = Array.new(4) { drop_file(@folder.join("#{it}.md"), "nota #{it}") }
    accept ticket_for(*files), *files
    events = Original.where(origin: "movido").order(:id).map { it.events.sole }
    processed = events.second.eventable
    processed_as_agent processed

    undo_all = -> { post event_undo_path(events.last), params: { together: events[0...-1].map(&:id) } }
    assert_no_difference(-> { Event.count }) { undo_all.() }
    assert_match "O agente já processou #{processed.code}. Nada mudou:", flash[:alert]
    assert_empty files.select(&:exist?)

    post event_undo_path(processed.events.find_by!(action: "original_processed"))
    undo_all.()
    assert_equal files.map { [ it, "nota #{it.basename(".md")}" ] }, files.map { [ it, it.read ] }
  end

  test "says which files went back and which did not when their disk goes away in the middle, and ends it once it is in" do
    sign_in
    files = Array.new(3) { drop_file(@folder.join("#{it}.md"), "nota #{it}") }
    accept ticket_for(*files), *files
    events = Original.where(origin: "movido").order(:id).map { it.events.sole }
    codes = events.map(&:code)
    pull_out = -> { just_after(File, :link) { |*| disks { DropFixtures::Disks.other = Original::Volume.new(mount: "/Volumes/OUTRO", born: 2) } } }

    pull_out.()
    assert_no_difference(-> { Event.count }) { post event_undo_path(events.last), params: { together: events[0...-1].map(&:id) } }
    DropFixtures::Disks.other = nil
    assert_equal [ files.last ], files.select(&:exist?)
    assert_equal "O desfazer parou no meio: 1 arquivo voltou ao lugar, e 2 não voltaram. O Brain ainda tem a cópia de todos: em Atividade, desfaça de novo cada um, e o que já voltou fica como está.", flash[:alert]
    follow_redirect!
    assert_select "[data-returned]", text: /#{files.last}\s+#{codes.last}/
    assert_select "[data-not-returned]", count: 2
    assert_select "[data-not-returned]", text: /#{files.second}\s+o disco dele não está no lugar; a cópia está em\s+#{codes.second}/
    assert_select "[data-not-returned]", text: /#{files.first}\s+o desfazer parou antes dele; a cópia está em\s+#{codes.first}/

    files.last.delete
    pull_out.()
    as_token("agente-relay") { post_json event_undo_path(events.last), together: events[0...-1].map { it.id.to_s }, quote: "desfaz" }
    DropFixtures::Disks.other = nil
    assert_response :unprocessable_content
    assert_match "o desfazer parou no meio: voltou ao lugar #{codes.last}; não voltou #{codes.first} e #{codes.second};", response.parsed_body["error"]["message"]

    sign_in
    post event_undo_path(events.last), params: { together: events[0...-1].map(&:id) }
    assert_match(/\ADesfeito: /, flash[:notice])
    assert_equal files.map { "nota #{it.basename(".md")}" }, files.map(&:read)
  ensure
    DropFixtures::Disks.other = nil
  end

  test "says that a file went back when only the undo's own record could not be written" do
    sign_in
    accept ticket_for(@nota), @nota
    event = Original.find_by!(origin: "movido").events.sole

    just_after(File, :link) { |*| just_before(I18n, :t) { |*| raise SQLite3::FullException, "database or disk is full" } }
    post event_undo_path(event)

    assert_equal "# Nota da obra", @nota.read
    assert_equal "1 arquivo voltou ao lugar, mas o Brain não conseguiu registrar isso. Ele ainda tem a cópia: em Atividade, desfaça de novo, e o que já voltou fica como está.", flash[:alert]
    post event_undo_path(event)
    assert_match(/\ADesfeito: /, flash[:notice])
  end

  test "promises no way back to a disk that is unplugged and could not take the file anyway" do
    sign_in
    on_a_stick { accept ticket_for(@nota), @nota }
    event = Original.find_by!(origin: "movido").events.sole

    with_another_disk_in_the_place do
      post event_undo_path(event)
      assert_equal "O disco de onde o arquivo saiu não está no lugar dele: está desligado, ou com outro nome. Nada mudou. O formato desse disco também não deixa o Brain devolver o arquivo: ele está no Brain, em #{event.code}.", flash[:alert]
      as_token("agente-relay") { post_json event_undo_path(event), quote: "desfaz" }
      assert_no_match(/tente de novo|ligue/, response.parsed_body["error"]["message"])
    end
  end

  # Such a disk gives an empty file another number when it is renamed, so Brain would take it for another file and leave it
  # under its own name for it (PR #111's second review).
  test "leaves an empty file of a stick in its place under its own name, and says so before and after" do
    sign_in
    empty = drop_file(@folder.join("vazio.txt"), "")

    on_a_stick do
      ticket = ticket_for(@folder)
      assert_match "fica: #{empty} (está vazio, e o formato desse disco não deixa o Brain tirá-lo com segurança)", css_select("[data-gate-preview]").text
      accept ticket, @folder
      follow_redirect!
      assert_select "[data-empty]", text: empty.to_s
      assert_equal [ empty ], @folder.children

      as_token("agente-relay") { post_json documents_moves_path, paths: [ empty.to_s ], quote: "ok" }
      assert_equal [ [], [ empty.to_s ] ], response.parsed_body["data"].values_at("captured", "empty")
    end

    as_token("agente-relay") { post_json documents_moves_path, paths: [ empty.to_s ], quote: "ok" }
    assert_empty @folder.children, "any other disk lets it go"
  end

  test "asks him to rename a file that a stick kept under another name, and does not send him to Saúde for it" do
    sign_in
    waits = ->(stick) do
      file = drop_file(@folder.join("a-#{stick}.md"), "nota #{stick}")
      ticket = ticket_for(file)
      just_before(File, :delete) { file.write("outra nota") && raise(Errno::EPERM) }
      accept ticket, file
      follow_redirect!
      css_select("[data-parked]").text.squish
    end

    assert_match(/agora se chama saindo-para-o-brain-\h{16}; a Saúde do Brain devolve o nome\z/, waits.(false))
    assert_match(/agora se chama saindo-para-o-brain-\h{16}; o formato do disco não deixa o Brain devolver o nome: renomeie você, na pasta\z/, on_a_stick { waits.(true) })
  end

  test "opens the dialog again when a file turns out to be one Desfazer cannot take back" do
    sign_in
    ticket = ticket_for(@nota)
    assert_select "[data-gate-warning]", count: 0

    on_a_stick { accept ticket, @nota }

    assert_response :unprocessable_content
    assert_select "[data-gate-warning]", text: /O Desfazer não devolve 1 destes arquivos/
    assert @nota.exist?
  end

  test "says why in the page's toast when the gate cannot even show the move" do
    sign_in
    51.times { drop_file(@folder.join("arquivo-#{it}.txt")) }

    post documents_moves_path, params: { document: { paths: [ @folder.to_s ] } }, headers: PAGE
    assert_redirected_to documents_path
    follow_redirect!
    assert_select "#toasts .alert", text: /\Asão mais de 50 arquivos de uma vez/
  end

  # --- the order, through the gate ------------------------------------------------------------------------------------

  test "takes the file only once another connection can read its row, its event and its approval" do
    sign_in
    ticket = ticket_for(@nota)
    seen = nil
    just_before(File, :rename) { |from, _| seen = ApplicationRecord.connection.open_transactions if from == @nota.to_s }
    just_before(Approval, :grant) { |*| assert @nota.exist?, "the file is in its place when the approval is granted" }

    accept ticket, @nota

    # The test's own transaction is the one left open: the request's is committed.
    assert_equal 1, seen || ApplicationRecord.connection.open_transactions
    assert_not @nota.exist?
  end

  # A big file takes longer to copy than another writer waits for SQLite's one write lock.
  test "copies the files, and writes the one going back, with no transaction of its own open" do
    sign_in
    ticket = ticket_for(@nota)
    open = []
    note = -> { open << ApplicationRecord.connection.open_transactions }
    just_before(Original::Drop::Copy, :new) { |*| note.call }
    accept ticket, @nota
    just_before(File, :lutime) { |*| note.call }
    post event_undo_path(Original.find_by!(origin: "movido").events.sole.id)

    assert_equal [ 1, 1 ], open, "the test's own transaction and nothing else"
    assert @nota.exist?
  end

  test "loses nothing when the approval refuses the act at the last moment" do
    sign_in
    ticket = ticket_for(@nota)
    just_before(Approval, :grant) { |*| raise Brain::Error::GateRequired, "inbox.move: esta aprovação já foi usada" }

    assert_no_difference -> { Original.count }, -> { Event.count } do
      accept ticket, @nota
    end

    assert_response :unprocessable_content
    assert_equal "# Nota da obra", @nota.read
    assert_empty workroom_files, "and no copy or lock is left behind"
  end

  test "says which files stayed, from what happened after the commit" do
    sign_in
    other = drop_file(@folder.join("outra.md"))
    ticket = ticket_for(@folder)
    just_before(File, :delete) { |*| raise Errno::EPERM }

    accept ticket, @folder
    follow_redirect!

    assert_equal 1, [ @nota, other ].count(&:exist?)
    assert_select "#toasts", text: /1 original movido para o Brain. 1 arquivo não saiu do lugar, e o Brain tem a cópia dele./
    assert_select "[data-left-behind]", text: [ @nota, other ].find(&:exist?).to_s
  end

  test "names a file it had to leave under another name" do
    sign_in
    ticket = ticket_for(@nota)
    just_before(File, :delete) { |*| @nota.write("outra") && raise(Errno::EPERM) }

    accept ticket, @nota
    follow_redirect!

    assert_select "#toasts", text: /o arquivo não saiu do lugar/
    assert_select "[data-parked]", text: /#{@nota}\s+agora se chama saindo-para-o-brain-\h{16}/
    assert_equal [ "outra", "# Nota da obra" ], [ @nota.read, @folder.glob("saindo-*").sole.read ]
  end

  # --- the report -----------------------------------------------------------------------------------------------------

  # Fifty files of long paths, all already in Brain, and one new: the list no session cookie holds.
  def fifty_long_paths
    folder = drop_folder.join(*Array.new(4) { "uma pasta de nome bem comprido #{it} #{"x" * 150}" })
    acting_as(:owner) { Original.capture(io: StringIO.new("repetido"), filename: "repetido.md") }
    files = Array.new(49) { drop_file(folder.join("#{it}-#{"y" * 150}.txt"), "repetido") }
    [ folder, files, drop_file(folder.join("nova.txt"), "nova") ]
  end

  test "reports fifty files of long paths whole, after a copy and after a move, with only an id in the cookie" do
    sign_in
    folder, files, fresh = fifty_long_paths
    typed = File.dirname(folder.to_s, 3)

    post documents_captures_path, params: { document: { paths: [ typed ] } }
    assert_reports files, /1 original na caixa de entrada/
    acting_as(:owner) { Original.order(:id).last.discard(reason: "de novo") }
    fresh.write("mais nova")

    accept ticket_for(typed), typed
    assert_reports files, /1 original movido para o Brain/
    assert_not fresh.exist?
    assert files.all?(&:exist?)

    get documents_path
    assert_select "[data-drop-report]", count: 0
  end

  def assert_reports(files, toast)
    assert_redirected_to documents_path
    assert_match(/\A\h{32}\z/, flash[:drop_report])
    report = Original::Shelf.workroom.join(Original::Drop::Report::FOLDER, flash[:drop_report])
    assert report.file?
    follow_redirect!
    assert_response :success
    assert_select "#toasts", text: toast
    assert_equal files.map(&:to_s).sort, css_select("[data-duplicates] .break-all").map(&:text).sort
    assert_select "[data-drop-report] button", text: "Cancelar o envio"
    assert_not report.exist?, "the page read it, and it is gone"
  end

  test "shows the report on the page of a Brain with no document yet" do
    sign_in
    Original::Listing.class_eval { alias_method :counts_before, :counts; define_method(:counts) { { inbox: 0, all: 0 } } }

    post documents_captures_path, params: { document: { paths: [ @root.join("ausente.md").to_s ] } }
    follow_redirect!

    assert_select "[data-documents-empty]"
    assert_select "[data-missing]", text: @root.join("ausente.md").to_s
  ensure
    Original::Listing.class_eval { alias_method :counts, :counts_before; remove_method :counts_before }
  end

  test "answers an agent every list, capped, with its whole count, on both commands" do
    200.times { File.symlink("nada", @folder.join("link-#{it}")) }
    closed = drop_file(@folder.join("fechada.md"), mode: 0o000)
    key = drop_file(@folder.join("master.key"))
    absent = @root.join("ausente.md").to_s

    as_token("agente-relay") do
      [ documents_captures_path, documents_moves_path ].each do |path|
        post_json path, paths: [ @folder.to_s, absent ], quote: "ok"
        assert_response :success
        data = response.parsed_body["data"]
        assert_equal 50, data["skipped"].size
        assert_equal({ "skipped" => 200, "missing" => 1, "withheld" => 1 }, data["counts"].slice("skipped", "missing", "withheld"))
        assert_equal [ [ absent ], [ key.to_s ], [], [] ], data.values_at("missing", "withheld", "left_behind", "parked")
        assert_equal [ closed.to_s ], data["failed"] unless closed.readable?
        assert_operator response.body.bytesize, :<, 20_000
      end
    end
  end

  test "answers an agent what stayed after a move" do
    just_before(File, :delete) { |*| raise Errno::EPERM }

    as_token("agente-relay") { post_json documents_moves_path, paths: [ @nota.to_s ], quote: "ok" }

    assert_response :success
    assert_equal [ [ @nota.to_s ], { "left_behind" => 1 } ], response.parsed_body["data"].values_at("left_behind", "counts")
    assert_match "o arquivo não saiu do lugar", response.parsed_body["summary"]
  end

  test "says in the dialog what a move does not keep, names a file it leaves for that, and answers it to an agent" do
    skip "macOS's resource fork" unless RUBY_PLATFORM.include?("darwin")
    font = drop_file(@folder.join("Fonte"), "").tap { File.binwrite("#{it}/..namedfork/rsrc", "a fonte inteira") }
    sign_in

    ticket = ticket_for(@folder)
    assert_select "[data-gate-when]", text: /As etiquetas, os comentários e os outros atributos que o sistema põe num arquivo se perdem, e o Desfazer não os devolve/
    assert_select "[data-gate-preview]", text: /leva #{@nota} do lugar dele\nfica: #{font} \(tem uma parte que só o macOS lê, o resource fork/
    accept ticket, @folder
    follow_redirect!
    assert_select "[data-forked]", text: font.to_s

    as_token("agente-relay") { post_json documents_moves_path, paths: [ font.to_s ], quote: "ok" }
    assert_equal [ [ font.to_s ], { "forked" => 1 }, [] ], response.parsed_body["data"].values_at("forked", "counts", "captured")
    assert_equal "a fonte inteira".b, File.binread("#{font}/..namedfork/rsrc")
  end

  test "refuses the ticket when a file got a resource fork while the dialog was open" do
    skip "macOS's resource fork" unless RUBY_PLATFORM.include?("darwin")
    sign_in
    ticket = ticket_for(@nota)
    File.binwrite("#{@nota}/..namedfork/rsrc", "posto depois")

    accept ticket, @nota

    assert_response :unprocessable_content
    assert @nota.exist?
  end

  # His ruling (#70): no undo of what he did, nor of what he undid, by anyone who is not him.
  test "never lets an agent alone or an unattended run bring back what the owner undid, move or copy" do
    sign_in
    accept ticket_for(@nota), @nota
    moved = Original.find_by!(origin: "movido")
    post event_undo_path(moved.events.sole.id)
    post documents_captures_path, params: { document: { paths: [ @file.to_s ] } }
    copied = Original.find_by!(origin: "copiado")

    { "agente" => "gate_required", "auto-sync" => "forbidden_presence" }.each do |token, code|
      [ moved, copied ].each do |original|
        before = original.reload.status
        as_token(token) { post_json event_undo_path(original.events.order(:id).last.id), prov: "observado", source: "SRC-0901" }
        assert_equal [ code, before ], [ response.parsed_body["error"]["code"], original.reload.status ]
      end
    end
  end

  test "never brings an agent a key or a hidden file, whatever words it says the owner said" do
    [ ".env", "id_rsa", ".ssh/config" ].each { drop_file(@root.join(it), "não é para ler") }

    as_token("agente-relay") do
      [ documents_captures_path, documents_moves_path ].product([ ".env", "id_rsa", ".ssh/config", ".ssh" ]).each do |path, name|
        assert_no_difference -> { Original.count } do
          post_json path, paths: [ @root.join(name).to_s ], quote: "ok"
        end
        assert_equal [ "validation", "paths" ], response.parsed_body["error"].values_at("code", "field")
      end
    end
  end

  # apps/brain #86: the row of an upload that failed is no file.
  test "never tells the owner that Brain has a file it lost: stores it again, says so, and leaves his" do
    sign_in
    original = acting_as(:owner) { Original.capture(io: StringIO.new(@nota.read), filename: "nota.md") }
    File.delete(ActiveStorage::Blob.service.path_for(original.file.key))

    accept ticket_for(@nota), @nota
    follow_redirect!

    assert_select "#toasts", text: /O arquivo de 1 original faltava no Brain e foi guardado de novo/
    assert_select "[data-duplicates]", count: 0
    assert_select "[data-restored]", text: /#{@nota}\s+#{original.code}/
    assert_equal [ @nota.read ] * 2, [ original.reload.file.download, "# Nota da obra" ]
  end

  # --- the undo -------------------------------------------------------------------------------------------------------

  test "tells the owner which file did not go back, why, and where its copy is" do
    sign_in
    accept ticket_for(@nota), @nota
    @nota.write("outra coisa")

    post event_undo_path(Original.find_by!(origin: "movido").events.sole.id)

    assert_redirected_to documents_path
    follow_redirect!
    code = Original.find_by!(origin: "movido").code
    assert_select "#toasts", text: /Desfeito, mas 1 arquivo não voltou ao lugar: a cópia dele está no Brain, em #{code}/
    assert_select "[data-not-returned]", text: /#{@nota}\s+já há outra coisa nesse lugar; a cópia está em\s+#{code}/
    assert_equal "outra coisa", @nota.read
  end

  # The lock is the move's from before its commit (Original::MoveCrashTest has the real one, under way).
  test "answers an undo that comes while the file is still leaving, to the owner and to a relay, and writes nothing" do
    sign_in
    accept ticket_for(@nota), @nota
    event = Original.find_by!(origin: "movido").events.sole
    lock = Original::MoveLock.take(event.particulars.dig("moved", "mark"), leaving: true)

    assert_no_difference -> { Event.count } do
      post event_undo_path(event.id)
      assert_equal "O arquivo ainda está saindo do lugar. Nada mudou: espere um instante e desfaça de novo.", flash[:alert]
      as_token("agente-relay") { post_json event_undo_path(event.id), quote: "desfaz" }
    end
    assert_equal "validation", response.parsed_body["error"]["code"]
    assert_match "o arquivo de #{event.code} ainda está saindo do lugar; nada mudou", response.parsed_body["error"]["message"]
    assert_empty @folder.children

    lock.release
    as_token("agente-relay") { post_json event_undo_path(event.id), quote: "desfaz" }
    assert_equal "# Nota da obra", @nota.read
  ensure
    lock&.release
  end

  test "refuses an agent alone and an unattended run the undo of the owner's move, and answers a relay what did not go back" do
    sign_in
    accept ticket_for(@nota), @nota
    event = Original.find_by!(origin: "movido").events.sole

    { "agente" => "gate_required", "auto-sync" => "forbidden_presence" }.each do |token, code|
      as_token(token) { post_json event_undo_path(event.id), prov: "observado", source: "SRC-0001" }
      assert_equal code, response.parsed_body["error"]["code"]
      assert_not @nota.exist?
    end

    @nota.write("outra coisa")
    as_token("agente-relay") { post_json event_undo_path(event.id), quote: "desfaz" }
    assert_response :success
    assert_equal [ { "path" => @nota.to_s, "why" => "occupied", "code" => event.code } ], response.parsed_body["data"]["not_returned"]
  end

  # --- where the owner's paths go (pitfall 58) ------------------------------------------------------------------------

  test "keeps the owner's paths out of the log and of the activity drawer" do
    sign_in
    log = StringIO.new
    before, Rails.logger = Rails.logger, ActiveSupport::TaggedLogging.new(Logger.new(log))
    ActionController::Base.logger, controllers = Rails.logger, ActionController::Base.logger

    accept ticket_for(@nota), @nota
    follow_redirect!
    get activity_path
    page = response.body
    hidden = drop_file(@folder.join(".env"), "não é para ler")
    [ documents_captures_path, documents_moves_path ].each do |path|
      post path, params: { document: { paths: [ hidden.to_s ] } }, headers: PAGE
      assert_match hidden.to_s, flash[:alert], "he is told which path was refused, and the log is not"
      as_token("agente-relay") { post_json path, paths: [ hidden.to_s ], quote: "ok" }
      assert_match hidden.to_s, response.parsed_body["error"]["message"]
      sign_in
    end

    # An address typed by hand, as he or a script might write it.
    [ "document[paths][]", "document%5Bpaths%5D%5B%5D", "document%5bpaths%5d[]", "paths[]", "paths" ].each do |name|
      get "#{documents_moves_path}?#{name}=#{@folder}/nota.md"
      get "#{documents_captures_path}?a=b&#{name}=#{@folder}/nota.md"
    end
    assert_equal 10, log.string.scan(/Started GET .*FILTERED/).size

    assert_match(/"paths"=>"\[FILTERED\]"|"paths" => "\[FILTERED\]"/, log.string)
    assert_no_match @folder.to_s, log.string
    assert_no_match @folder.to_s, page
  ensure
    Rails.logger = before
    ActionController::Base.logger = controllers
  end

  private
    def processed_as_agent(original)
      acting_as(:agent) do
        original.write_artifact(kind: "documento", title: "Resumo", prov: "observado", source: original.code)
        original.reload.process(prov: "observado", source: original.code)
      end
    end

    # Every file as it was, no row of any kind, and no copy left in Brain's own corner. What a hook changed meanwhile is the
    # owner's, so a file is compared by what it holds after it.
    def assert_nothing_written(&)
      assert_no_difference([ -> { Original.count }, -> { ActiveStorage::Blob.count }, -> { Approval.count }, -> { Event.count } ], &)
      assert_empty workroom_files, "no copy, and no lock"
      assert_empty @root.glob("**/saindo-para-o-brain-*", File::FNM_DOTMATCH), "no file waits under a private name"
    end

    def workroom_files
      Original::Shelf.workroom.glob("**/*").select { it.file? && it.dirname.basename.to_s != Original::Drop::Report::FOLDER }
    end

    # The same ticket saying something else, signed as Brain signs one.
    def retold(ticket)
      data = Gate.verifier.verified(ticket, purpose: :gate).tap { yield it }
      Gate.verifier.generate(data, purpose: :gate, expires_in: Gate::TICKET_TTL)
    end

    # Uses the ticket up in a move whose file could not leave, so it still binds that very file.
    def use_and_keep(ticket)
      spy = DurableSpy.new
      spy.before_commit = -> { raise Original::Shelf::Disk::Busy, "1 of the log's 2 pages were copied" }
      with_durable(spy) { accept ticket, @nota }
      follow_redirect!
      assert_select "[data-left-behind]", text: @nota.to_s
      assert_equal 1, Approval.count
    end

    def ticket_for(*paths)
      post documents_moves_path, params: { document: { paths: paths.map(&:to_s) } }, headers: PAGE
      assert_response :unprocessable_content
      fresh_ticket
    end

    def fresh_ticket
      response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
    end

    def accept(ticket, *paths)
      post documents_moves_path, params: { document: { paths: paths.map(&:to_s) }, gate: { ticket: } }, headers: PAGE
    end

    def sign_in
      get dev_session_path
    end

    def as_token(name, &)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        @token = name
        yield
      end
    end

    def post_json(path, **body)
      post "#{path}.json", params: body.to_json, headers: token_headers
    end

    def token_headers
      { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    end
end
