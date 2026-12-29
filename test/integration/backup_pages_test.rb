require "test_helper"

# Configurações › Backup (P6-05a; spec/06 §6; the owner's pick B of `cfg-backup`): the last copy first, the folder and the
# schedule his alone, a copy on demand for him and for an agent relaying him, on both faces.
class BackupPagesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper, BackupWorkspace

  TOKENS = {
    "escrita" => { client_id: "claude-code", scopes: %w[ read write ] },
    "relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "noturno" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" }
  }.freeze

  setup { @machine, Health::Checks.machine = Health::Checks.machine, FakeHealthMachine.new }

  teardown do
    Health::Checks.machine.remove
    Health::Checks.machine = @machine
  end

  test "says there is none yet, that the weekly one is off and where to turn it on, and what a copy holds" do
    sign_in_as_owner
    get settings_backup_path

    assert_response :success
    assert_select "[data-backup-last]", text: /Nenhum ainda/
    assert_select "[data-backup-weekly=off] a[aria-keyshortcuts=l][href='#{settings_doors_path(porta: "backup")}']", text: "Ligar em Portas"
    assert_select "button[aria-keyshortcuts=b][data-command=backup][type=submit]:not([disabled])", text: "Fazer o primeiro backup"
    assert_select "details[data-backup-settings]:not([open]) form[data-backup-form] input[name='backup[folder]'][value='#{Backup::Folder.current}']"
    assert_select "[data-backup-contents]", text: /em outro, você cola as chaves de novo/
    assert_select "[data-backup-contents]", text: /quem abrir a pasta lê seus documentos/
    assert_select "section[aria-labelledby=backup-copies]", text: /Nenhuma cópia ainda/
  end

  test "makes a copy on the owner's click, follows it on the page, and lists it with Mostrar na pasta" do
    sign_in_as_owner
    post settings_backup_copies_path
    assert_redirected_to settings_backup_path
    assert_equal "O backup começou. Pode continuar usando o Brain.", flash[:notice]

    get settings_backup_path
    assert_select "button[data-command=backup][disabled]", 1, "one at a time"
    assert_select "ol.steps li", 7
    post settings_backup_copies_path
    assert_equal I18n.t("backups.refusals.running"), flash[:alert]

    Backup.last_run.execute_now
    name = Backup::Shelf.new.newest.name
    get settings_backup_path
    assert_select "[data-backup-last]", text: /Hoje/
    assert_select "[data-backup-copy='#{name}']", 1 do
      assert_select "[data-backup-state]", 1
      assert_select "form[action='#{settings_backup_reveal_path}'] input[name=name][value='#{name}']", 1
      assert_select "button[aria-label='Mostrar na pasta: #{name}']", 1
    end
    assert_select "button[data-command=backup]:not([disabled])", text: "Fazer backup agora"
    assert_select "h2", text: "Cópias guardadas (1 de 8)"
  end

  test "saves the folder, the day, the time and how many, and says beside the field what is wrong, keeping what was typed" do
    sign_in_as_owner
    patch settings_backup_path, params: { backup: { folder: folder.to_s, weekday: "3", time: "12:30", keep: "4" } }
    assert_redirected_to settings_backup_path
    assert_equal [ folder.to_s, 3, "12:30", 4 ], Backup::Settings.current.then { [ it.folder, it.weekday, it.time, it.keep ] }

    patch settings_backup_path, params: { backup: { folder: "copias<b>", weekday: "5", time: "13:00", keep: "8" } }
    assert_response :unprocessable_entity
    assert_select "details[data-backup-settings][open]" do
      assert_select "[data-backup-refusal]", text: I18n.t("backups.refusals.folder_relative")
      assert_select "input[name='backup[folder]'][value='copias<b>'][aria-invalid=true]"
      assert_select "select[name='backup[weekday]'] option[selected]", text: "sexta"
    end
    assert_equal folder.to_s, Backup::Settings.current.folder

    patch settings_backup_path, params: { backup: { folder: "" } }
    assert_response :unprocessable_entity
    patch settings_backup_path, params: {}
    assert_response :bad_request
  end

  test "keeps the folder from every token, whatever it says, on either face" do
    before = Backup::Settings.current.state
    %w[ relay escrita noturno ].each do |token|
      [ "/configuracoes/backup", "/configuracoes/backup.json" ].each do |path|
        as_token(token, :patch, path, { backup: { folder: @workspace.to_s, weekday: "1", time: "01:00", keep: "4" }, quote: "pode mudar a pasta" })
        assert_not response.successful?, "#{token} #{path}"
      end
      as_token(token, :post, "/configuracoes/backup/mostrar.json", { name: "brain-backup-2026-12-20-030000", quote: "mostre" })
      assert_not response.successful?, token
    end
    assert_equal before, Backup::Settings.current.state
  end

  test "makes one for an agent relaying the owner, and refuses an agent alone, an unattended run, and any path" do
    as_token("relay", :post, "/configuracoes/backup/copias.json", { quote: "faz um backup agora" })
    assert_response :created
    assert_equal "na-fila", response.parsed_body.dig("data", "run", "state")
    assert_not_includes response.body, Backup::Folder.current.to_s
    acting_as(:owner) { Backup.active_run.cancel }

    as_token("escrita", :post, "/configuracoes/backup/copias.json", {})
    assert_equal "gate_required", response.parsed_body.dig("error", "code")
    as_token("noturno", :post, "/configuracoes/backup/copias.json", {})
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
    as_token("relay", :post, "/configuracoes/backup/copias.json", { quote: "faz um backup", folder: @workspace.to_s })
    assert_equal "usage", response.parsed_body.dig("error", "code")
    assert_nil Backup.active_run
  end

  test "shows only a copy that is in the folder" do
    calls = []
    launcher, Original::InFolder.launcher = Original::InFolder.launcher, ->(command) { calls << command }
    sign_in_as_owner
    acting_as(:owner) { Backup.start_now }.execute_now
    copy = Backup::Shelf.new.newest

    { "apple_silicon" => [ "open", "-R", copy.path.to_s ], "linux" => [ "xdg-open", folder_of(copy) ] }.each do |kind, command|
      calls.clear
      Brain::Platform.as(kind) { post settings_backup_reveal_path, params: { name: copy.name } }
      assert_equal I18n.t("backups.reveal.shown"), flash[:notice]
      assert_equal [ command ], calls, kind
    end
    [ "../..", "/etc", "", copy.path.to_s ].each do |name|
      post settings_backup_reveal_path, params: { name: }
      assert_equal I18n.t("backups.reveal.gone"), flash[:alert], name
    end
    assert_equal 1, calls.size
  ensure
    Original::InFolder.launcher = launcher
  end

  test "says a late copy, a folder that is gone and a synced one, on the page, on Saúde and on Visão geral" do
    source
    choose folder
    acting_as(:owner) { DoorSetting.new(door: "backup").turn_on }
    make_copy(at: 9.days.ago)
    sign_in_as_owner

    get settings_backup_path
    assert_select "[data-backup-late]", text: "atrasado"
    assert_select "[data-backup-last]", text: /Há 9 dias/
    assert_equal %w[ aviso late ], standing_on_health
    assert_match "há 9 dias", overview_line.summary

    folder.path.rename(@workspace.join("outra"))
    get settings_backup_path
    assert_response :success
    assert_select "[data-backup-folder-problem]", text: I18n.t("backups.refusals.folder_missing")
    assert_equal %w[ aviso folder ], standing_on_health
    assert_equal "aviso", overview_line.level

    choose @workspace.join("Google Drive/Brain").tap(&:mkpath)
    get settings_backup_path
    assert_select "[data-backup-synced]", text: /é do Google Drive.*sua conta lá/
  end

  test "says beside the field what it knows of the folder, in the consent's words, and refuses a paste too long whole" do
    sign_in_as_owner
    get settings_backup_path
    assert_select "[data-backup-own]", text: I18n.t("backups.consent.own")
    assert_select "[data-backup-unrecognized]", count: 0
    assert_select "input[name='backup[folder]']:not([maxlength])"

    choose folder
    get settings_backup_path
    assert_select "[data-backup-unrecognized]", text: I18n.t("backups.consent.unrecognized")
    assert_select "[data-backup-own]", count: 0

    patch settings_backup_path, params: { backup: { folder: "/#{"a" * LocalFolder::MAX_LENGTH}", weekday: 7, time: "03:00", keep: 8 } }
    assert_response :unprocessable_content
    assert_select "[data-backup-refusal]", text: /longo demais/
  end

  test "says what stands with none, with one, and after one that stopped" do
    assert_equal %w[ ok off ], standing_on_health
    assert_equal "falta", overview_line.level

    acting_as(:owner) { DoorSetting.new(door: "backup").turn_on }
    assert_equal %w[ ok none ], standing_on_health

    acting_as(:owner) { Backup.start_now }.execute_now
    assert_equal %w[ ok ok ], standing_on_health
    assert_equal [ "ok", "último backup: hoje" ], [ overview_line.level, overview_line.summary ]

    travel 1.minute
    choose folder
    failed = acting_as(:owner) { Backup.start_now }
    folder.path.rmdir
    failed.execute_now
    assert_equal %w[ aviso failed ], standing_on_health
    sign_in_as_owner
    get settings_backup_path
    assert_select "[data-run-state=falhou]"
    assert_select "[data-step-message]", text: I18n.t("backups.refusals.folder_missing")
  end

  PROMISES = [ "Cada envio", "dentro do Brain", "conteúdo exato", "tem Desfazer", "nenhuma envia sem você" ].freeze

  test "the door says what he consents to, before and after: alone every week, into which folder, readable, the oldest deleted" do
    choose @workspace.join("Google Drive/Brain").tap(&:mkpath)
    sign_in_as_owner
    seen = []

    get settings_doors_path(porta: "backup")
    seen << css_select("main").text
    post settings_door_switch_path("backup")
    seen << css_select("dialog").text
    post settings_door_switch_path("backup"), params: { gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] } }
    seen << flash[:notice]

    dialog = seen.second.squish
    [ "sozinho, toda semana", "Google Drive/Brain", "conte que cada cópia suba para a sua conta lá", "não são cifrados", "apaga as cópias mais antigas" ].each { assert_includes dialog, it }
    seen.each { |text| PROMISES.each { |promise| assert_not_includes text.squish, promise } }
    assert_predicate Backup, :weekly?
  end

  test "a folder changed while the dialog is open asks him again, and so does a yes given before the words were these" do
    choose folder
    sign_in_as_owner
    post settings_door_switch_path("backup")
    ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
    choose @workspace.join("Dropbox/b").tap(&:mkpath)

    post settings_door_switch_path("backup"), params: { gate: { ticket: } }
    assert_response :unprocessable_content
    assert_not_predicate Backup, :weekly?

    DoorSetting.create!(door: "backup", enabled: true)
    assert_not_predicate Backup, :weekly?, "a consent with no declaration is none"
    choose folder
    assert_not_predicate Backup, :weekly?, "and a change of folder gives none"
    assert_equal %w[ aviso consent_unregistered ], standing_on_health
  end

  test "his consent is for one folder: it follows him only where Brain sees no synced service, and any move into one asks again" do
    plain, other, drive = %w[ copias disco Library/CloudStorage/GoogleDrive-a@example.com/x ]
    synced = [ drive, "Library/CloudStorage/GoogleDrive-b@example.com/x", "Library/CloudStorage/OneDrive-Pessoal", "Library/CloudStorage/OneDrive-Firma", "Google Drive/Meu Drive/a",
      "Google Drive/Shared drives/a", "Dropbox/Meu Drive/b", "#{drive}/dentro" ]
    # [ where he said yes, where he moves to ] => whether it still runs
    moves = { [ plain, other ] => true }
    [ plain, *synced ].product(synced) { |from, to| moves[[ from, to ]] = false if from != to }
    synced.each { moves[[ it, other ]] = true }

    moves.each do |(from, to), runs|
      choose place(from)
      door = acting_as(:owner) { DoorSetting.find_or_initialize_by(door: "backup").tap { |it| it.turn_off; it.turn_on } }
      since = door.reload.updated_at
      travel 1.minute
      choose place(to)

      assert_equal [ runs, since ], [ Backup.weekly?, door.reload.updated_at ], "#{from} to #{to}"
      assert_equal %w[ aviso consent ], standing_on_health unless runs
    end
  end

  test "asks again when he comes back into a synced folder too, by the form, an undo or a redo, and not when he comes back to a plain one" do
    drive, plain, dropbox = place("Google Drive/a"), place("copias"), place("Dropbox/b")
    { "the form" => ->(from) { choose from }, "an undo" => ->(_) { acting_as(:owner) { Event.where(action: "preference_backup_changed").last.undo } } }.each do |how, back|
      [ [ drive, dropbox, false ], [ drive, plain, false ], [ plain, dropbox, true ], [ plain, place("disco"), true ] ].each do |home, away, runs|
        choose home
        acting_as(:owner) { DoorSetting.find_or_initialize_by(door: "backup").tap { it.turn_off; it.turn_on } }
        choose away
        back.call(home)
        assert_equal [ home.to_s, runs ], [ Backup::Settings.current.folder, Backup.weekly? ], "#{how}, from #{home.basename} to #{away.basename}"
      end
    end

    choose drive
    choose place("outro disco")
    assert_not_predicate Backup, :weekly?, "a consent already left behind follows him nowhere"

    choose plain
    acting_as(:owner) { DoorSetting.find_by(door: "backup").turn_on }
    choose drive
    acting_as(:owner) do
      Event.where(action: "preference_backup_changed").last.undo
      assert_predicate Backup, :weekly?
      Event.where(action: "preference_backup_changed").last.undo
    end
    assert_equal [ drive.to_s, false ], [ Backup::Settings.current.folder, Backup.weekly? ], "a redo"
    acting_as(:owner) { DoorSetting.find_by(door: "backup").turn_on }
    acting_as(:owner) { Preference.current.arrange_backup({ "folder" => drive.to_s, "weekday" => 3, "time" => "04:00", "keep" => 4 }) }
    assert_predicate Backup, :weekly?, "another day in the same folder is no move"
  end

  test "asks for the consent on the page, in Portas, Saúde and Visão geral, in the words of each case" do
    choose folder
    acting_as(:owner) { DoorSetting.new(door: "backup").turn_on }
    choose place("Google Drive/a")
    sign_in_as_owner

    assert_equal [ "aviso", "o backup semanal espera a sua autorização" ], [ overview_line.level, overview_line.summary ]
    get settings_backup_path
    assert_select "[data-backup-weekly=waiting] a[aria-keyshortcuts=l]", text: "Autorizar em Portas"
    assert_select "[data-backup-weekly=waiting]", text: /o seu sim não vale para a pasta de agora/
    get settings_doors_path(porta: "backup")
    assert_select "[data-door-consent=changed]", text: I18n.t("backups.consent.changed")
    assert_select "button[data-command=door-on]", text: "Autorizar de novo"

    # Turned on before consents were kept: the folder never changed.
    DoorSetting.where(door: "backup").update_all(declaration_fingerprint: nil)
    assert_equal %w[ aviso consent_unregistered ], standing_on_health
    get settings_backup_path
    assert_select "[data-backup-weekly=waiting]", text: /sem o seu consentimento registrado/
    assert_equal I18n.t("auto_sync.steps.backup.waiting"), assert_raises(Run::Skipped) { AutoSync::Steps.backup }.message
  end

  test "never says that a folder goes up to no account, nor that one does, but what Brain sees and that it cannot be sure" do
    sign_in_as_owner
    { "Documents/Backups" => "não tem como ter certeza. Mesa e Documentos, por exemplo, podem ir para o iCloud ou o OneDrive", "Box/copias" => "Pelo endereço, essa pasta é do Box" }.each do |where, words|
      choose place(where)
      post settings_door_switch_path("backup")
      gate = css_select("dialog").text.squish
      get settings_doors_path(porta: "backup")
      card = css_select("[data-door-contract]").text.squish
      get settings_backup_path
      form = css_select("#backup-folder-note").text.squish

      [ gate, card, form ].each do |text|
        assert_includes text.delete("“”").downcase, words.downcase.sub("essa", text == form ? "esta" : "essa")
        assert_no_match(/não sobe|conta nenhuma|ficam no disco/, text)
      end
      assert_includes gate, "cada backup que você pedir ainda apaga as mais antigas"
    end
  end

  test "says when the weekly copy was turned off by somebody else, and not when it was he" do
    { %i[ agent unattended ] => %w[ aviso off_by_another ], %i[ owner relay ] => %w[ ok off ] }.each do |voices, standing|
      voices.each do |who|
        door = DoorSetting.find_or_initialize_by(door: "backup")
        acting_as(:owner) { door.turn_on }
        # An agent alone no longer turns it off (#70), but one did before.
        acting_as(who) { door.update!(enabled: false) && door.track_event(:disabled, particulars: { door: "backup" }, prov: "observado", source: "SRC-0001") }
        assert_equal standing, standing_on_health, who
      end
    end
  end

  # An event of an extension from before its voice was written carries none: it is read by the presence that drove it, so
  # one of his is his word (the review of #70 part a, the safe side).
  test "reads an older extension's word on the weekly copy, driven by the owner's presence, as his" do
    door = DoorSetting.find_or_initialize_by(door: "backup")
    acting_as(:owner) { door.turn_on }
    acting_as(:owner) { door.turn_off }
    said = Event.where(eventable: door, action: "door_setting_disabled").sole
    Event.insert!(said.attributes.except("id").merge("actor_kind" => "extension", "actor_name" => "exemplo"))

    assert_predicate Event.order(:id).last, :by_owner?
    assert_equal %w[ ok off ], standing_on_health
  end

  test "an extension speaking with its own voice is never the owner's, whoever drove it" do
    assert_not Event.new(presence: "owner", actor_kind: "extension", particulars: { "voice" => "extension" }).by_owner?
  end

  test "a copy without all the originals is a warning on the page, on Saúde and on Visão geral, and says which one has them" do
    source
    choose folder
    add_file("um")
    whole = make_copy(at: 2.days.ago)
    stored_path("um").delete
    make_copy

    assert_equal %w[ aviso incomplete ], standing_on_health
    assert_equal [ "aviso", "o último backup ficou sem 1 original" ], [ overview_line.level, overview_line.summary ]
    sign_in_as_owner
    get settings_backup_path
    assert_select "[data-backup-incomplete]", text: /sem um original.*#{Regexp.escape(whole.moment.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M"))}/m
    assert_select "[data-backup-incomplete] a[href='#{settings_health_path}']"

    FileUtils.rm_rf(whole.path)
    get settings_backup_path
    assert_select "[data-backup-incomplete]", text: /Nenhuma cópia desta pasta saiu completa/
    assert_equal %w[ aviso none_whole ], standing_on_health
    assert_no_match(/última que saiu/, Health::Checks.backup.cause)
  end

  test "says all that is wrong in Saúde, none hidden by a copy without an original" do
    source
    choose folder
    make_copy(at: 21.days.ago)
    add_file("um", nil)
    make_copy(at: 20.days.ago)
    acting_as(:owner) { DoorSetting.new(door: "backup").turn_on }
    folder.path.join(".brain-backup-saindo-#{Backup.mark.first(8)}-aa11").mkpath
    assert_equal %w[ incomplete aviso ], [ Health::Checks.backup.reason, Health::Checks.backup.level ]
    [ "ficou sem um original", "há 20 dias", "não deixou apagar inteira" ].each { assert_includes Health::Checks.backup.cause, it }

    choose place("Dropbox/copias").tap { FileUtils.cp_r(folder.path.children, it) }
    assert_equal %w[ aviso consent ], standing_on_health
    [ "o seu sim não vale", "ficou sem um original" ].each { assert_includes Health::Checks.backup.cause, it }

    acting_as(:owner) { DoorSetting.find_by(door: "backup").turn_on }
    # As an unattended run could before #70.
    acting_as(:unattended) { DoorSetting.find_by(door: "backup").then { it.update!(enabled: false) && it.track_event(:disabled, particulars: { door: "backup" }, prov: "observado", source: "SRC-0001") } }
    [ "não por você", "ficou sem um original" ].each { assert_includes Health::Checks.backup.cause, it }
  end

  test "names each old copy that stays and what it stays for, with the count, the space and how it ends, until he deletes them" do
    choose folder
    blobs = 5.times.map { |number| ActiveStorage::Blob.create_and_upload!(io: StringIO.new("bytes #{number}"), filename: "nota #{number}.md") }
    source
    copies = 4.times.map { |day| make_copy(at: (9 - day).days.ago) }
    make_copy
    names = copies.map(&:name)
    held = { names.first => { "documents" => blobs.map(&:id), "versions" => [], "read" => true }, names.second => { "documents" => [ blobs.last.id ], "versions" => [ blobs.first.id ], "read" => false },
      names.third => { "documents" => [], "versions" => [ blobs.first.id ], "read" => true },
      names.fourth => { "documents" => [ blobs.first.id ], "versions" => [ blobs.second.id ], "read" => true }, "brain-backup-2020-01-01-000000" => { "documents" => [ 1 ], "versions" => [], "read" => true } }
    run = Run.create!(kind: "backup", status: Run::STATUSES[:succeeded], presence: "owner", actor_kind: "owner",
      arguments: { "folder" => folder.to_s, "token" => "ab", "why" => Backup::ASKED, "spared" => held })
    sign_in_as_owner
    get settings_backup_path

    assert_select "#backup-copies", text: "Cópias guardadas (1 de 8, e mais 4 guardadas por documentos)"
    assert_select "##{names.first} [data-backup-spared]", text: /só ela tinha, como entraram no Brain, 5 documentos.*“nota 0.md”, “nota 1.md”, “nota 2.md” e mais 2/
    assert_select "##{names.second} [data-backup-spared]", text: /a lista dela diz ter 2 documentos.*“nota 0.md” e “nota 4.md”.*não conseguiu conferir/
    assert_select "##{names.third} [data-backup-spared]", text: /só ela tinha a última versão guardada de “nota 0.md”/
    assert_select "##{names.fourth} [data-backup-spared]", text: /\AFicou além do número .* tinha “nota 0.md” como ele entrou no Brain, onde ele não estava inteiro. Também só ela tinha a última versão guardada de “nota 1.md”/
    size = ActiveSupport::NumberHelper.number_to_human_size(copies.sum(&:bytes), locale: :"pt-BR")
    assert_select "[data-backup-extra]", text: "As 4 cópias além do número ocupam #{size}. Cada uma sai no próximo backup depois que os documentos dela estiverem inteiros no Brain, ou agora, se você apagar a pasta dela."

    packages = { "documents" => [], "versions" => [], "read" => true, "packages" => [ "pedidos_demo" ] }
    run.update!(arguments: run.arguments.merge("spared" => held.merge(names.first => packages, names.second => packages.merge("read" => false, "packages" => %w[ agenda_demo pedidos_demo ]),
      names.third => held[names.third].merge("packages" => [ "pedidos_demo" ]))))
    get settings_backup_path
    assert_select "#backup-copies", text: "Cópias guardadas (1 de 8, e mais 4 que ficam)"
    assert_select "##{names.first} [data-backup-spared]", text: "Ficou além do número no último backup porque, das cópias conferidas, é a mais nova com o pacote da extensão “pedidos_demo”, que a cópia feita naquele dia não tem."
    assert_select "##{names.second} [data-backup-spared]", text: /os pacotes de 2 extensões, .*: “agenda_demo” e “pedidos_demo”. O Brain não conseguiu conferir/
    assert_select "##{names.third} [data-backup-spared]", text: /última versão guardada de “nota 0.md”.* é a mais nova com o pacote da extensão “pedidos_demo”/
    assert_select "[data-backup-extra]", count: 2
    assert_select "[data-backup-extra]", text: /\AAs 2 cópias além do número ocupam/
    assert_select "[data-backup-extra]", text: /\AAs 2 cópias que ficaram por pacotes de extensões ocupam .* O Brain guarda no máximo 3 cópias conferidas por isso\.\z/
    run.update!(arguments: run.arguments.merge("spared" => { names.first => { "last_call" => [ "pedidos_demo" ], "read" => true } }))
    get settings_backup_path
    assert_select "##{names.first} [data-backup-spared]", text: "Sai no próximo backup, e é a última cópia com o pacote da extensão “pedidos_demo”. O Brain guarda no máximo 3 cópias antigas por pacotes. Para não perder este, guarde a pasta desta cópia em outro lugar."
    assert_select "[data-backup-extra]", 0
    run.update!(arguments: run.arguments.merge("spared" => held))

    # What it says is of the last backup, so it stays true once he has put the documents back.
    assert_select "[data-backup-spared]", text: /não está inteiro|não estão inteiros/, count: 0

    run.update!(arguments: run.arguments.merge("folder" => "/outra"))
    assert_empty Backup::Standing.new.spared, "said of another folder"
    run.update!(arguments: run.arguments.merge("folder" => folder.to_s))
    ActiveStorage::Blob.where(id: blobs.map(&:id)).delete_all
    get settings_backup_path
    assert_select "[data-backup-spared], [data-backup-extra]", count: 0
    assert_select "#backup-copies", text: "Cópias guardadas (5 de 8)"
  end

  test "says which copies are newer than the Brain a restore put in place, what they take, and that only he deletes them" do
    source
    choose folder
    copies = 7.times.map { |day| make_copy(at: (9 - day).days.ago) }
    Preference.current.then { |mine| acting_as(:owner) { mine.arrange_backup(Backup::Settings.current.state.merge("keep" => 4)) } }
    names = copies.map(&:name)
    Event.create!(action: "restore_applied", eventable_type: "Backup::Restore", presence: "system", actor_kind: "system", occurred_on: Current.today,
      particulars: { "at" => "01/12/2026 03:00", "newer" => [ *names.values_at(1, 2, 6), "brain-backup-2020-01-01-000000" ] })
    sign_in_as_owner
    get settings_backup_path

    # Of the three, one is among his four and two are beyond them; one of the seven is only the next copy's to take away.
    assert_select "#backup-copies", text: "Cópias guardadas (5 de 4, e mais 2 que ficam)"
    assert_select "[data-backup-newer]", count: 3
    assert_select "##{names[1]} [data-backup-newer]", text: "Mais nova que o Brain de 01/12/2026 03:00, que você pôs no lugar: pode ter o que ele não tem. Fica até você apagar a pasta dela."
    size = ActiveSupport::NumberHelper.number_to_human_size(copies.values_at(1, 2, 6).sum(&:bytes), locale: :"pt-BR")
    assert_select "[data-backup-newer-size]", text: "As 3 cópias mais novas que o Brain restaurado ocupam #{size}. O Brain não as apaga: quando não precisar mais delas, apague você as pastas."

    FileUtils.rm_rf(copies.values_at(1, 2, 6).map(&:path))
    get settings_backup_path
    assert_select "[data-backup-newer], [data-backup-newer-size]", count: 0
    assert_select "#backup-copies", text: "Cópias guardadas (4 de 4)"
  end

  test "says what the form promises of a document lost or changed, and nothing of a copy that stays for good" do
    sign_in_as_owner
    get settings_backup_path
    assert_select "[data-backup-settings]", text: /De um documento que falta ou mudou no Brain, ficam a cópia que o tem como ele entrou e a que tem a última versão dele/
  end

  test "says how many copies a cloud keeps away, which Brain neither counts nor deletes" do
    source
    choose folder
    copy = make_copy
    Rails.cache.clear
    original = Backup::Copy.instance_method(:in_the_cloud?)
    Backup::Copy.define_method(:in_the_cloud?) { |_| true }
    sign_in_as_owner
    get settings_backup_path

    assert_select "[data-backup-away]", text: /Uma cópia parece guardada na nuvem.*não entra na conta e não é apagada/
    assert_select "##{copy.name} [data-backup-state=cloud]"
  ensure
    Backup::Copy.define_method(:in_the_cloud?, original) if original
    Rails.cache.clear
  end

  test "names what the disk did not let go, and one dated ahead of the clock" do
    source
    choose folder
    make_copy
    make_copy(at: 2.years.from_now)
    left = folder.path.join(".brain-backup-saindo-#{Backup.mark.first(8)}-aa11").tap(&:mkpath)

    assert_equal %w[ aviso leftovers ], standing_on_health
    sign_in_as_owner
    get settings_backup_path
    assert_select "[data-backup-leftovers]", text: /#{left.basename}/
    assert_select "[data-backup-last]", text: /Hoje/
    assert_select "[data-backup-copy]", text: /Com data no futuro/, count: 1
  end

  test "says all that is not in a copy, the agents' tokens and the extensions he is writing too" do
    sign_in_as_owner
    get settings_backup_path

    text = css_select("[data-backup-contents]").text
    [ "chaves que você colou", "tokens dos seus agentes", "extensões que você está criando", "índice da memória" ].each { assert_includes text, it }
    adr = Rails.root.join("docs/adr/0025-the-readings-of-the-backup.md").read
    [ "pasted keys", "agents' tokens", "extensions-dev", "memory server's index" ].each { assert_includes adr, it }
  end

  test "Auto-sync's step asks the weekly copy's own question" do
    step = -> { AutoSync::Steps.backup }
    assert_equal I18n.t("auto_sync.steps.backup.off"), assert_raises(Run::Skipped) { step.call }.message

    door = acting_as(:owner) { DoorSetting.new(door: "backup").tap(&:turn_on) }
    assert_match(/\AO próximo backup semanal é em \d\d\/\d\d 03:00\.\z/, assert_raises(Run::Skipped) { step.call }.message)

    door.update_columns(updated_at: 1.month.ago)
    Current.set(presence: "system") do
      assert_equal I18n.t("auto_sync.steps.backup.started"), step.call
      assert_equal I18n.t("auto_sync.steps.backup.running"), step.call
    end
    assert_equal Backup::WEEKLY, Backup.last_run.arguments["why"]

    writing = Backup.last_run
    acting_as(:owner) { writing.cancel }
    Run::Lock.hold(writing) { assert_equal I18n.t("auto_sync.steps.backup.running"), step.call, "a canceled copy whose step is still writing" }
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    def as_token(token, verb, path, body)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        process(verb, path, params: body.to_json, headers: { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" })
      end
    end

    def choose(path)
      acting_as(:owner) { Preference.current.arrange_backup({ "folder" => path.to_s, "weekday" => 7, "time" => "03:00", "keep" => 8 }) }
    end

    def place(path) = @workspace.join(path).tap(&:mkpath)

    def folder_of(copy) = copy.path.dirname.to_s

    def standing_on_health = Health::Checks.backup.then { [ it.level, it.reason ] }

    def overview_line = Configurations::Overview.new.lines.find { it.setting.key == "backup" }
end
