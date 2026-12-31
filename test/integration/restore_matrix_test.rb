require "test_helper"

# The page that holds the way back opens, whatever the copy or today's Brain holds (P6-05c, the fourth review's class), and what
# it and the two gates name is true. A row is a kind of opening (Backup::Restore::Side#openings) or a file beside the databases
# (Backup::Restore::Beside); a column, which of the two Brains has it, and whether anything here still knows it or can read it.
# A new kind has no row, and the last test says so.
class RestoreMatrixTest < ActionDispatch::IntegrationTest
  include GateLines, McpCalls, NativeFixtures, Restoring

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/configuracoes/backup" }.freeze
  # In the copy and in today's Brain: `given` as he sets it, `gone` when nothing here declares it any more, `spoilt` when what
  # is written of it cannot be read.
  COLUMNS = { "known on both sides" => %i[ given given ], "only in the copy" => [ :given, nil ], "only today" => [ nil, :given ],
    "in the copy, declared by nobody" => [ :gone, nil ], "today, declared by nobody" => [ nil, :gone ], "declared by nobody on both" => %i[ gone gone ],
    "unreadable in the copy" => [ :spoilt, nil ], "unreadable today" => [ nil, :spoilt ], "unreadable on both" => %i[ spoilt spoilt ] }.freeze

  # How each is put in this process's Brain, and the name he reads for it; nil for one that is not named to him by itself.
  ROWS = {
    "door" => { given: -> { door "docs" }, gone: -> { door "forno_alerta" }, spoilt: -> { door "docs"; sql "UPDATE door_settings SET destinations = '{', declaration_fingerprint = x'ff'" },
      names: { given: "a porta Docs", gone: "a porta forno_alerta" } },
    "extension" => { given: -> { extension "processes" }, gone: -> { extension "padaria_antiga", kind: "native_local" }, spoilt: -> { extension "processes"; sql "UPDATE extensions SET saved_state = '{' WHERE name = 'processes'" },
      names: { given: "a extensão Processos", gone: "a extensão padaria_antiga" } },
    "network" => { given: -> { network "processes" }, gone: -> { network "padaria_antiga", kind: "native_local" }, spoilt: -> { network "processes"; said_again "'{'" },
      names: { given: "a rede da extensão Processos", gone: "a rede da extensão padaria_antiga" } },
    "source" => { given: -> { Source.create!(kind: "slack", key: "forno", window: "7d") }, gone: -> { source_of "jornal" }, spoilt: -> { Source.create!(kind: "slack", key: "forno", window: "7d"); sql "UPDATE sources SET read_tools = '{', \"window\" = 'sempre' WHERE \"key\" = 'forno'" },
      names: { given: "a fonte forno", gone: "a fonte forno" } },
    "repository" => { given: -> { Repository.create!(path: "/srv/receitas-demo") }, gone: -> { Repository.create!(path: "/srv/nao/existe/mais/receitas-demo") }, spoilt: -> { Repository.create!(path: "/srv/x"); sql "UPDATE repositories SET path = CAST(x'2f7372762fff' AS TEXT) WHERE path = '/srv/x'" },
      names: { given: "o repositório receitas-demo", gone: "o repositório receitas-demo" } },
    "agent" => { given: -> { AccessToken.issue(name: "agente-demo", scopes: %w[ read ]) }, gone: -> { token_of "agente-sumido" }, spoilt: -> { AccessToken.issue(name: "agente-demo", scopes: %w[ read ]); sql "UPDATE access_tokens SET name = CAST(x'ff0a' AS TEXT), scopes = '{' WHERE name = 'agente-demo'" },
      names: { given: "agente-demo", gone: "Agente sumido" } },
    "device" => { given: -> { phone }, gone: -> { phone; sql "UPDATE devices SET kind = 'telefone-antigo'" }, spoilt: -> { phone; sql "UPDATE devices SET name = CAST(x'ff0a' AS TEXT), session_digest = x'ff', session_ends_at = 'sempre'" },
      names: { given: "o acesso do celular Celular da bancada", gone: "o acesso do celular Celular da bancada" } },
    "rule" => { given: -> { grant }, gone: -> { grant; sql "UPDATE harnesses SET slug = 'agente-sumido', agent_kind = 'sumido' WHERE slug = 'claude-code'" }, spoilt: -> { grant; sql "UPDATE harnesses SET slug = 'Não é um nome' WHERE slug = 'claude-code'" },
      names: { given: "a permissão Read (Claude Code)" } },
    "approval" => { given: -> { approve }, gone: -> { approve; sql "UPDATE approvals SET approvable_id = 999999" }, spoilt: -> { approve; sql "UPDATE approvals SET created_at = 'ontem'" }, names: {} },
    "memory_setup" => { given: -> { memory }, gone: -> { memory "provedor-antigo" }, spoilt: -> { memory; sql "UPDATE memory_setups SET providers = '{', models = '[]', consents = 'null', mode = 'outro'" }, names: {} },
    "auto_sync" => { given: -> { preference auto_sync: { "enabled" => true } }, gone: -> { preference auto_sync: { "enabled" => true, "de_outra_versao" => [ 1 ] } }, spoilt: -> { preference(auto_sync: {}); sql "UPDATE preferences SET auto_sync = 'null'" },
      names: { given: "o Auto-sync", gone: "o Auto-sync" } },
    "developer_mode" => { given: -> { preference developer_mode: true }, gone: -> { preference developer_mode: true }, spoilt: -> { preference(developer_mode: true); sql "UPDATE preferences SET developer_mode = 'talvez'" },
      names: { given: "o modo desenvolvedor", gone: "o modo desenvolvedor" } },
    "backup_settings" => { given: -> { preference export_defaults: { Backup::Settings::KEY => { "folder" => folder.to_s, "weekday" => 2, "time" => "04:00", "keep" => 4 } } },
      gone: -> { preference export_defaults: { Backup::Settings::KEY => { "folder" => "/Volumes/disco-antigo/copias", "de_outra_versao" => 1 } } }, spoilt: -> { preference(export_defaults: {}); sql "UPDATE preferences SET export_defaults = '[]'" }, names: {} },
    "agent_limits" => { given: -> { preference export_defaults: { Preference::AgentLimits::KEY => { "task_close" => false, "plan_add" => true } } },
      gone: -> { preference export_defaults: { Preference::AgentLimits::KEY => { "de_outra_versao" => true } } }, spoilt: -> { preference(export_defaults: {}); sql "UPDATE preferences SET export_defaults = '{\"agent_limits\": [7]}'" }, names: {} }
  }.freeze

  # A file is of the computer and not of a Brain, so both columns of a pair are the same file: what changes is what is in it.
  FILES = {
    "extensions-dev.json" => { path: -> { Brain::NativeExtensions.state.path }, known: %({"developer_mode":true,"on":["forno_painel"]}), gone: %({"developer_mode":true,"on":["padaria_antiga"]}), other: %([null,{"on":7}]) },
    "agents' rules" => { path: -> { Pathname(rules.path) }, known: "Read\n", gone: "mcp__sumida__ler\n", other: "\xFF\u0000\nBash(*)\n" },
    "agents' rules set aside" => { path: -> { Pathname("#{rules.path}-aside") }, known: "Read\n", gone: "mcp__sumida__ler\n", other: "\xFF\u0000\nBash(*)\n" }
  }.freeze

  setup do
    @native_dir, Brain::NativeExtensions.data_dir = Brain::NativeExtensions.data_dir, data
    AccessToken.where(harness: harnesses(:claude_code)).delete_all
    source
    @copy = make_copy(at: 2.days.ago)
    get dev_session_path
  end

  teardown { Brain::NativeExtensions.data_dir = @native_dir }

  ROWS.each do |kind, row|
    test "#{kind}: the page, both gates, JSON and MCP answer and name it, in every column" do
      COLUMNS.each { |column, sides| cell("#{kind}, #{column}", *sides.map { row[it] }, names: sides.map { row[:names][it] if it }) }
    end
  end

  FILES.each do |file, row|
    test "#{file}: they answer whatever is in it, with the rule granted or not" do
      # Root reads a closed folder.
      closed = (:closed if file.start_with?("agents") && !Process.uid.zero?)
      [ row[:known], row[:gone], row[:other], nil, :folder, *closed ].product([ ROWS["rule"][:given], nil ]).each do |content, today|
        with_the_files_as_they_are do
          put = -> do
            instance_exec(&row[:path]).tap { |path| FileUtils.rm_rf(path); path.dirname.mkpath; content == :folder ? path.mkpath : (path.binwrite(content) if content.is_a?(String)) }
              .then { it.dirname.chmod(0) if content == :closed }
          end
          unread = "não consegue ler o arquivo com as permissões que você deu a Claude Code" if today && file.start_with?("agents") && content.in?(%i[ folder closed ])
          cell("#{file}, #{content.inspect}, #{today ? "granted" : "not granted"}", nil, today, before: put, says: unread)
        ensure
          FileUtils.rm_rf(instance_exec(&row[:path]))
        end
      end
    end
  end

  test "one that is on in both and cannot be kept as he has it is off, and he is told" do
    today = another_brain { source_of("jornal"); sql "UPDATE sources SET \"window\" = '3w' WHERE kind = 'jornal'" }
    in_a_brain(-> { source_of "jornal" }) do
      Backup::Restore::Closing.settle(switched_from(today))
      assert_not Source.find_by!(kind: "jornal").enabled
      opens "refused"
      assert_includes page_said, "a fonte forno"
    end
  end

  test "a restore told by another version names what this one does not know" do
    switched_from(another_brain)
    Event.create!(action: Backup::Restore::Closing::ACTION, eventable_type: "Backup::Restore", prov: "sistema", source: "painel", occurred_on: Current.today, presence: "system", actor_kind: "system",
      particulars: { restore: "x", stays_off: { "campainha:da frente" => nil, "door:forno_alerta" => nil }, goes_off: { "sino" => "o sino da porta" }, kept: [ "letreiro" ], left: {}, words: {} })
    opens "another version"
    [ "campainha:da frente", "a porta forno_alerta", "o sino da porta", "letreiro" ].each { assert_includes page_said, it }
  end

  test "has a row for each kind of opening" do
    assert_equal I18n.t("restores.openings").keys.map(&:to_s).sort, ROWS.keys.sort
  end

  private
    # What the copy holds and what today's Brain holds, each put in this process's Brain by its block: the gate of the restore is
    # asked in today's, and the page and the way back in the restored one.
    def cell(name, in_copy, in_today, names: [], before: -> { }, says: nil)
      copied = with_the_files_as_they_are { another_brain { fill(in_copy) } }
      # The agents' files are the computer's: the Brain that is restored finds them as today's left them.
      granted = []
      today = with_the_files_as_they_are { another_brain { fill(in_today); granted = harnesses(:claude_code).allow_rules } }
      FileUtils.cp(copied, @copy.path.join(Backup::Copy::DATABASE))
      only = (names.compact.first if names.one?)

      in_a_brain(in_today) do
        before.call
        # With his copies' folder on a disk that is gone the copy is not there either, which is said in its place.
        next assert_match(/pasta/, refusal(copy: @copy.name, of: name), name) unless Backup::Settings.current.folder == folder.to_s
        said = gate(copy: @copy.name, of: name)
        [ *only, *says ].each { assert_includes said, it, name }
      end
      in_a_brain(in_copy) do
        rules.write(granted)
        before.call
        state = switched_from(today)
        Backup::Restore::Closing.settle(state)
        Backup::Restore::Beside.follow(state)
        assert_empty on_in(Backup::Restore::Side.live) - Backup::Restore::Side.at(today) { on_in(it) }, "#{name}: nothing is on that was not on today"
        opens name
        assert_includes page_said.downcase, only.downcase, name if only
        gate(kept: "kept-#{state["id"]}", of: name)
      end
    end

    def on_in(side) = side.openings.select { |key, row| row["on"] && Backup::Restore::Openings::ALWAYS.exclude?(key) }.keys

    # His yes to an extension's own hosts, with its key.
    def network(name, **)
      extension(name, **)
      Credential.create!(key: "extension.#{name}.api.forno-demo.example", value: "chave-demo")
      Event.create!(action: Extension::Network::YES, eventable: Extension.find_by!(name:), prov: "declarado", source: "painel", occurred_on: Current.today, presence: "owner", actor_kind: "owner",
        particulars: { extension: name, declaration: "a" * 64 })
    end

    # The last event once more, with other particulars: an event is never changed.
    def said_again(particulars)
      columns = Event.column_names - %w[ id particulars ]
      sql "INSERT INTO events (#{columns.join(", ")}, particulars) SELECT #{columns.join(", ")}, #{particulars} FROM events ORDER BY id DESC LIMIT 1"
    end

    def in_a_brain(fill)
      with_the_files_as_they_are do
        ApplicationRecord.transaction(requires_new: true) do
          fill(fill)
          yield
          raise ActiveRecord::Rollback
        end
      end
    ensure
      FileUtils.rm_rf(restores.glob("kept-*"))
    end

    def fill(fill) = fill && in_person { instance_exec(&fill) }

    def opens(name)
      get settings_backup_path
      assert_response :success, name
      @page = css_select("section[data-restore]").text.squish.delete("“”")
      assert_select "button[data-command=restore-back]", { minimum: 1 }, name
      get settings_backup_path(format: :json)
      assert_response :success, name
      _, error = mcp_call("brain_health", { action: "checks" }, token: mcp_token(:read))
      assert_not error, name
    end

    def page_said = @page

    # The gate, open, as he reads it: values without the quotation that sets them apart.
    def gate(of:, **params)
      post settings_backup_restore_path, params:, headers: PAGE
      assert_response :unprocessable_entity, of
      assert_select "dialog#gate-dialog", 1, of
      gate_lines_shown.join("\n").delete("“”")
    end

    def refusal(of:, **params)
      post settings_backup_restore_path, params:, headers: PAGE
      assert_response :unprocessable_entity, of
      css_select("[data-restore-refusal]").text
    end

    def sql(statement) = ApplicationRecord.connection.execute(statement)
    def door(name) = DoorSetting.find_or_initialize_by(door: name).tap { it.enabled = true }.save!(validate: false)
    def extension(name, kind: "official") = Extension.find_or_initialize_by(name:).tap { it.assign_attributes(kind:, version: "1.0.0", enabled: true) }.save!(validate: false)
    def source_of(kind) = Source.new(kind:, key: "forno", window: "7d").save!(validate: false)
    def preference(**values) = Preference.current.tap { it.assign_attributes(**values) }.save!(validate: false)
    def approve = DoorSetting.find_or_create_by!(door: "docs").then { Approval.create!(approvable: it, presence: "owner", via: "ui") }
    def phone = Device.create!(status: "autorizado", name: "Celular da bancada", kind: "iphone", session_digest: "a" * 64, session_ends_at: 30.days.from_now)
    def rules = harnesses(:claude_code).rules_file

    def token_of(slug)
      agent = Harness.new(slug:, name: "Agente sumido", agent_kind: "sumido").tap { it.save!(validate: false) }
      AccessToken.issue(name: "x", scopes: %w[ read ]).then { AccessToken.where(name: "x").update_all(harness_id: agent.id) }
    end

    def memory(provider = "hindsight")
      MemorySetup.new.tap { it.providers = { "retain" => provider } }.save!(validate: false)
      Credential.create!(key: "memory.llm", value: "chave-a")
    end

    def grant
      run = Run.create!(kind: "question_resume", status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "harness" => harnesses(:claude_code).id, "question" => "ASK-1" })
      Question.record_denials([ Harness::AllowRule::Denial.new(tool: "Read", detail: nil) ], run:).sole.respond(answer: Question::ALLOW_ALWAYS)
    end
end
