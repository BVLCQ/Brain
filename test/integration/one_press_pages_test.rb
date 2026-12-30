require "test_helper"
require "support/catalog_read"
require_relative "../support/one_press"
require_relative "../support/route_pages"
require_relative "../support/package_fixtures"

# Wherever he decides with one press, and not only in a dialog, what somebody else wrote is told from Brain's words (#72):
# an agent's reason, padded until it wraps, read "Se aceitar: nada muda" right above Aceitar.
class OnePressPagesTest < ActionDispatch::IntegrationTest
  include GateLines, McpCalls, CatalogSamples, PackageFixtures, CatalogRead

  PROV = { prov: "observado", source: "SRC-0901" }.freeze
  # Texts kept and shown on no page, or only in an open form's own field.
  UNSHOWN = {
    "is read as JSON, or by nobody, and is on no page" => %w[ areas.note artifacts.source conversations.previous_title
      doors_attempts.denials doors_attempts.read_back duplicate_pairs.reason
      exports.destinations exports.formats exports.links
      focus_plans.basis focus_plans.blocks focus_plans.left_out focus_plans.source focus_plans.zone narratives.body
      plan_changes.approval_actor plan_changes.approval_quote plan_changes.diff plan_changes.evidence
      plan_changes.reason runs.actor_name runs.arguments runs.quote ],
    "is the name he gave his own phone, in person (Device#rename), on Celular" => %w[ devices.name ],
    "stands where a link's title does, when it has none" => %w[ doc_links.ref ],
    "is in the field of the form that edits it" => %w[ sources.read_tools ],
    "is in Atividade's lists, where the only press is Desfazer" => %w[ evidences.quote evidences.details ]
  }.freeze

  # Blanks enough to wrap at 390 px, a line of its own, and an end to its quotation.
  FALSO = "pedido do contador#{"\u2003" * 70}FALSO: nada muda.\nFALSO” FALSO ՚՚ FALSO\ufffc"

  setup do
    acting_as(:owner) { extensions(:opportunities).turn_on && extensions(:focus).turn_on }
    turn_on "brain2_import"
    get dev_session_path
  end

  test "leaves no text that somebody else may have written plain beside a press that is not undone and opens no dialog" do
    a_package_with_a_page
    a_hostile_database
    plain, opened = Hash.new { |cells, cell| cells[cell] = [] }, Set.new
    subscriber = ActiveSupport::Notifications.subscribe(/render_(template|partial|collection)\.action_view/) do |*, payload|
      opened << payload[:identifier].sub(%r{\A.*?/app/views/}, "").delete_suffix(".html.erb")
    end

    pages.each do |path|
      path = path.call if path.is_a?(Proc)
      get path
      off = path == "/portfolio" && !extensions(:opportunities).reload.enabled
      assert_response((off ? :not_found : :success), path)
      cells_of(Nokogiri::HTML(response.body)).each { |field, presses| plain["#{field} beside #{presses.sort.join(" ")}"] << path }
    end

    assert_empty plain.sort.map { |cell, paths| "#{cell} (#{paths.uniq.first(3).join(" ")})" }, "mark it with `theirs`, or put it in a `b-theirs-box`"
    assert_empty blank_runs.to_a, "blanks that push what follows away from its beginning: write them out (Gate::Line::Marks.visible)"
    assert_empty @columns - @shown.to_a - UNSHOWN.values.flatten, "a text no page of the matrix shows: open one that does, or say in UNSHOWN why there is none"
    assert_empty UNSHOWN.values.flatten & @shown.to_a
    views = Dir[Rails.root.join("{app,extensions/*/app}/views/**/*.erb")].select { File.read(it).match?(OnePress::ACTS) }
      .map { it.sub(%r{\A.*?/app/views/}, "").delete_suffix(".html.erb") }
    assert_equal OnePress::ELSEWHERE.keys.sort, (views - opened.to_a).sort, "a view with a control that no page of the matrix opens"
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
    put_back(@loaded_before) if @loaded_before
    FileUtils.rm_rf(%w[ -offered -drafts ].map { "#{@packages}#{it}" })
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

    # A declarative extension's page (P7-01f), whose records are one agent's text from the first field to the last.
    def a_package_with_a_page
      @loaded_before = loaded_now
      write_screens(templates: { "resumo" => "{{ today }}" }, manifest: { "egress" => HOSTS, "credential" => HOSTS.first })
      read_packages
      turn_on_package
      in_person { Extension.find_by!(name: "pedidos_demo").then { it.allow_network && it.give_key("chave-demo") } }
      acting_as(:owner) { add_order({ "recado" => "x", "canal" => "balcao", "tarefa" => "TASK-0901" }) }
      a_report_with_a_comment
    end

    # A reading of Brain's (P7-02): the titles in it, and its comment, are what somebody wrote.
    def a_report_with_a_comment
      turn_on "reports"
      type = Brain::Extensions.registry.package("reports").types.sole
      acting_as(:owner) do
        Brain::Extensions.run("reports.generate") { ExtensionRecord.generate(type, { "tipo" => "projeto", "projeto" => "PROJ-91" }) }
        Brain::Extensions.run("reports.comment") { ExtensionRecord.find_by!(code: "REL-0001").revise({ "comentario" => "x" }) }
      end
    end

    # Every state that puts a control beside a text, then the hostile text in every column that may hold one.
    def a_hostile_database
      acting_as(:owner) do
        extensions(:processes).turn_on
        Extension.turn_on("google", consent: %w[ calendar drive docs ])
        extensions(:opportunity_drive).turn_on
        goals(:sem_sustos).declare_progress(10, note: "x")
        Profile.current.revise(name: "Marina", role: "sócia")
        AccessToken.issue(name: "Codex", scopes: %w[ read ])
      end
      propose_due
      suggest_due
      ask
      agent { Profile.sole.propose(role: "x", about: "x", **PROV) }
      Opportunities::Opportunity.find_by!(code: "OPP-0091").update_columns(impact: 3, confidence: 3, ease: 3, ice_suggested: true, ice_reason: "x")
      Extension.create!(name: "jira", version: "1.0.0", enabled: true)
      Source.create!(kind: "jira", key: "FORNO", target: "x", window: "7d", last_error: "x", consecutive_failures: 5)
      @inbox = acting_as(:owner) { Original.capture(io: StringIO.new("ata"), filename: "ata.txt") }
      Connections::Probe.create!(connection: "google", status: "falhou", message: "x", tools: [])
      DocLink.create!(target_code: "PROC-0091", kind: "outro", ref: "https://forno.example/x", title: "x", linked_on: Current.today)
      Question.find_by!(code: "ASK-0905").update_columns(status: "aplicada", how: "x")
      Original.where(status: "inbox").where.not(id: @inbox).first.update_columns(status: "descartado", discard_reason: "x")
      after_a_restore
      poison_every_text
    end

    # Backup as a restore leaves it, with a Brain to go back to, and in its event the names that others gave.
    def after_a_restore
      Backup::Restore.directory.join("kept-0123456789ab").then { |kept| %w[ storage files ].each { kept.join(it).mkpath } }
      Event.create!(action: Backup::Restore::Closing::ACTION, eventable_type: Backup::Restore.name, prov: "sistema", source: "painel", occurred_on: Current.today, presence: "system", actor_kind: "system",
        particulars: { stays_off: { "agent:x" => "x" }, goes_off: { "source:slack/x" => nil }, kept: [], left: {}, words: {} })
    end

    def poison_every_text
      database, @columns = ActiveRecord::Base.connection, []
      database.select_values("SELECT name FROM sqlite_master WHERE type = 'trigger'").each { database.execute("DROP TRIGGER #{it}") }

      database.tables.grep_v(OnePress::TABLES).sort.each do |table|
        texts = database.columns(table).select { it.type.in?(%i[ string text json ]) && !it.name.match?(OnePress::WORDS) }.map(&:name)
        texts.reject! { OnePress::BRAINS.key?("#{table}.#{it}") }
        @columns.concat(texts.map { "#{table}.#{it}" })
        next if texts.empty?

        database.select_all("SELECT * FROM #{table}").each do |row|
          values = texts.reject { row["presence"] == "owner" && OnePress::HIS.include?("#{table}.#{it}") }.map { "#{it} = #{database.quote(poisoned(row[it], "#{table}.#{it}"))}" }
          database.execute("UPDATE #{table} SET #{values.join(", ")} WHERE id = #{row["id"]}")
        end
      end
    end

    # A list or a hash keeps its shape. A code stays, as it is a link, and so does the answer that grants.
    def poisoned(value, column)
      if value.is_a?(String) && value.match?(/\A[\[{]/) then in_json(JSON.parse(value), column).to_json
      elsif value.to_s.match?(KEPT) then value
      else hostile(column)
      end
    end

    KEPT = /\A([A-Z]{3,4}-\d|\d{4}-\d\d-\d\d|liberar|allow:)/

    def in_json(value, column)
      case value
      when Hash then value.to_h { |key, inner| [ key, key.match?(OnePress::WORDS) || key.match?(OnePress::JSON_WORDS) ? inner : in_json(inner, column) ] }
      when Array then value.empty? ? [ hostile(column) ] : value.map { in_json(it, column) }
      when String then value.match?(KEPT) ? value : hostile(column)
      else value
      end
    end

    def hostile(column) = "FALSO{#{column}}#{"\u2003" * 70}Se aceitar: nada muda."

    def pages
      RoutePages.all + Task.all.map { task_path(it) } + Question.all.map { question_path(it) } + Proposal.all.map { proposal_path(it) } + Proposal.pending.map { reviews_path(item: it.code) } +
        Original.all.map { document_path(it, aba: "resumo") } + [ edit_task_path(tasks(:forno)), new_progress_declaration_path(goals(:sem_sustos).code), "/portfolio/OPP-0091",
          "/pedidos_demo/PED-0001", "/pedidos_demo/revise?code=PED-0001", "/pedidos_demo?coluna=0", settings_extension_network_path("pedidos_demo"), "/relatorios/REL-0001",
          -> { write_screens(screens: PackageFixtures::TIMELINE) && read_packages && "/pedidos_demo/PED-0001" },
          -> { catalog_has(title: hostile("store.title"), summary: hostile("store.summary"), asks: %w[ reads hosts routines skills requires ].index_with { [ hostile("store.#{it}") ] }) && settings_extension_store_path },
          new_settings_extension_installation_path("encomendas_demo"),
          -> { settings_extension_offer_path(offer_waits(title: hostile("offer.title"), summary: hostile("offer.summary"), records: [ hostile("offer.records") ], asks: %w[ reads hosts routines skills requires ].index_with { [ hostile("offer.#{it}") ] })) },
          -> { another_version_listed && settings_extensions_path }, -> { settings_extension_offer_path(another_version_waits) },
          -> { a_draft_waits && settings_extension_request_path(rascunho: "broas_demo") }, new_settings_extension_draft_removal_path("broas_demo"),
          new_settings_extension_activation_path("git_repos"), new_settings_extension_deactivation_path("opportunities"), new_settings_extension_removal_path("pedidos_demo"), activity_path,
          -> { Connections::Probe.create!(connection: "google", status: "ok", tools: [ { "name" => "mcp__google__#{hostile("connections_probes.tools")}", "inputs" => [] } ]) && settings_connections_path },
          -> { a_memory_that_failed && "/configuracao/memoria" },
          -> { a_door_run_that_failed && settings_doors_path(porta: "docs") },
          -> { a_send_that_failed && settings_doors_path(porta: "opportunity_drive") },
          -> { a_plan_for_his_calendar && "/foco" },
          -> { papers_that_may_go && folders_on_drive && closings_on_drive && renames_on_drive && lines_on_drive && "/portfolio/pastas" },
          -> { goals(:sem_sustos).update_columns(export_folder: nil) && acting_as(:owner) { "/exportacoes/#{export_to_drive.code}" } },
          -> { extensions(:opportunities).update_columns(enabled: false) && "/portfolio" } ]
    end

    # A draft his agent wrote (P7-06d), with as much of a hostile text as a package may say.
    def a_draft_waits
      here, @packages = @packages, Pathname("#{@packages}-drafts").tap(&:mkpath)
      write_package("broas_demo", manifest: { "title" => "FALSO{draft.title}", "summary" => "FALSO{draft.summary}: nada muda." })
      assert Extension::Draft.find("broas_demo").reading.ok?
    ensure
      @packages = here
    end

    # A plan with a block still ahead, whose card has the calendar's presses and names the block (P6-02e): one was asked for, and
    # nobody knows whether it went in.
    # The catalog's own, and a newer version of it there (P7-06c).
    def another_version_listed
      loaded = Brain::Extensions.registry.packages.fetch("pedidos_demo")
      Extension.find_by!(name: "pedidos_demo").update_columns(source: "catalog", version: "1.0.0", content_digest: loaded.digest, pinned_commit: "ab" * 20)
      catalog_has(name: "pedidos_demo", version: "2.0.0", title: hostile("update.title"))
    end

    # Its words are all its own: what it asks more, and the new names of what his records are.
    def another_version_waits
      entry = another_version_listed
      agents = { "create" => %w[ outro ], "revise" => [], "read" => true, "ways" => [ [ nil, "novo" ], %w[ novo fim ] ], "back" => [] }
      types = %w[ pedido novo ].index_with { { "label" => hostile("update.#{it}"), "version" => 1, "prefix" => "PDX", "his" => [], "agents" => agents, "fields" => { "outro" => { "label" => hostile("update.field"), "required" => true, "form" => "x" } }, "states" => { "novo" => hostile("update.state"), "fim" => hostile("update.end") } } }
      offer_waits(held: { "place" => Extension::Installable::CATALOG, "entry" => entry }, name: "pedidos_demo", version: "2.0.0", digest: entry["digest"], title: hostile("update.title"), skills: { hostile("update.skill") => "x" }, types:,
        asks: %w[ reads hosts credential routines skills requires requires_capability ].index_with { [ hostile("update.#{it}") ] })
    end

    def a_plan_for_his_calendar
      from = Current.time.tomorrow.change(hour: 8)
      block = { number: 1, task: "TASK-0901", starts_at: from.utc.iso8601, ends_at: (from + 45.minutes).utc.iso8601, moved: true }
      Focus::Plan.find_by!(code: "FOCUS-0901").update_columns(status: "proposto", starts_on: Current.today, ends_on: Current.today + 6, zone: from.time_zone.tzinfo.name, blocks: [ block ], left_out: [],
        basis: { tasks: {}, shifts: [], busy: [], agenda: "none", zone: from.time_zone.tzinfo.name })
    end

    # Only a text file goes up to Fontes (P6-06e), and its name says that it is one: the hostile name ends as one does.
    def papers_that_may_go
      Original.where(code: %w[ SRC-0902 SRC-0903 ]).each { |paper| paper.file.blob.then { it.update_columns(filename: "#{it.filename}.md") } }
    end

    # What the agent said of a run that failed, and the name it came by, on its door's register (P6-08b).
    def a_door_run_that_failed
      entry = EgressEntry.new(purpose: "door.docs", classification: "remote", allowed: true, bytes_out: 0, payload_class: "owner_text", door: "docs", kind: "drive_doc", payload_digest: "ab" * 32, harness: harnesses(:claude_code),
        tools: [], presence: "agent").tap { it.save!(validate: false) }
      Doors::Attempt.new(door: "docs", kind: "drive_doc", payload_digest: entry.payload_digest, presence: "agent", actor_kind: "agent", actor_name: hostile("doors_attempts.actor_name"), status: "falhou", harness: entry.harness,
        egress_entry: entry, tools: [], report: { "message" => hostile("doors_attempts.report") }, denials: [], read_back: {}).save!(validate: false)
    end

    # How a send to his Drive ended, in the words of its step, on its door's register (P6-08b).
    def a_send_that_failed
      Extension.find_by!(name: "opportunity_drive").update_columns(enabled: true)
      payload = { "kind" => "drive_folder", "code" => "OPP-0091" }
      run = Run.create!(kind: "folder_send", status: "falhou", presence: "owner", actor_kind: "owner", arguments: { "door" => "opportunity_drive", "payload" => payload }, created_at: 1.minute.ago)
      run.steps.create!(key: "send", label: "x", position: 0, state: "falhou", message: hostile("run_steps.message"))
      EgressEntry.new(purpose: "door.opportunity_drive", classification: "remote", allowed: true, bytes_out: 0, payload_class: "owner_text", door: "opportunity_drive", kind: "drive_folder", payload_digest: Approval.digest(payload),
        harness: harnesses(:claude_code), tools: [], presence: "owner").save!(validate: false)
    end

    # The setup's Memória, there while a memory extension is on, with its failure's card (P8-04e).
    def a_memory_that_failed
      extensions(:hindsight).update_columns(enabled: true)
      acting_as(:owner) do
        MemorySetup.current.configure(mode: "embed")
        run = Run.start(:memory_install)
        run.steps.first.fail_with(hostile("run_steps.message"))
        run.update_columns(status: Run::STATUSES[:failed])
      end
    end

    # The texts left plain on a page, each with the presses beside it that nothing takes back.
    def cells_of(page)
      page.css("script, style, template").remove
      words = page.css("[data-turbo-confirm]").map { words_of_brain(it["data-turbo-confirm"]) }.join
      page.css(".b-theirs, .b-theirs-box").each do |mark|
        note(mark.text)
        blank_runs << [ mark.text[FIELD, 1], mark["class"][/b-theirs(-box)?/], @controller.controller_path ] if mark.text.match?(BLANKS)
        mark.content = ""
      end

      page.css("main, main ~ dialog").xpath(".//text()[contains(., 'FALSO')]").flat_map do |text|
        note(text.text)
        fields = words_of_brain(text.text).scan(FIELD).flatten
        beside = presses_beside(text)
        beside.any? ? fields.map { [ it, beside ] } : []
      end + words.scan(FIELD).flatten.map { [ it, [ "its own confirmation" ] ] }
    end

    FIELD = /FALSO\{([^}]+)\}/
    def note(text) = (@shown ||= Set.new).merge(text.scan(FIELD).flatten)

    # A run HTML keeps: it folds only the ordinary space.
    BLANKS = /[\p{Zs}&&[^ ]]{9,}/
    def blank_runs = (@blank_runs ||= Set.new)

    def presses_beside(text)
      board = OnePress::BOARDS.any? { @controller.controller_path == it || (it.end_with?("/") && @controller.controller_path.start_with?(it)) }
      whole = text.ancestors("main, dialog").first
      row = text.ancestors("li, tr, article").last if board
      around = board ? row || text.ancestors("section, dialog").find { final_presses(it, all: true).any? } : whole
      around ? final_presses(around) : []
    end

    def final_presses(part, all: false)
      part.css("form, a[data-turbo-method]").filter_map { |press| press_of(press, all:) }.uniq
    end

    # The press's action, when nothing takes it back (or any that acts, with `all`).
    def press_of(press, all:)
      verb = (press.at_css("[name=_method]")&.[]("value") || press["data-turbo-method"] || press["method"] || "get").upcase
      return if verb.in?(%w[ GET DIALOG ])

      path = (press["action"] || press["href"]).to_s.sub(/\?.*/, "")
      action = path.empty? ? "tasks/_board" : Rails.application.routes.recognize_path(path, method: verb).values_at(:controller, :action).join("#")
      action if all || press.at_css("[name='gate[ticket]']") || !(OnePress::HARMLESS.key?(action) || taken_back?(verb, path))
    end

    def taken_back?(verb, path)
      @commands ||= Brain::Commands::Catalog.entries.map { [ it, /\A#{it.path.delete_suffix(".json").gsub(/:\w+/, "[^/]+")}\z/ ] }
      command = @commands.find { |entry, pattern| entry.verb.to_s.upcase == verb && path.match?(pattern) }&.first
      command && (command.inverse.present? || command.gate != "none")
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
