require "test_helper"

# The owner's forms over the commands (E-15, L-06, U11; P3-03): drawn by the server from the params a command declares,
# judged by the same schema as the JSON face, with a date or a duration read by the server, an edit that changes only what
# it is sent, and a refusal that puts the form back with every word the owner typed. Monday 14 December 2026, in the
# machine's zone.
class FormsTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone

  TOKENS = { "escrita" => { client_id: "claude-code", scopes: %w[ read write ] }, "leitura" => { client_id: "claude-code", scopes: %w[ read ] } }.freeze

  setup { sign_in_as_owner }

  # -- the preview ------------------------------------------------------------------------------------------------------

  test "says what a typed due date means, in the envelope, as the server reads it" do
    get form_preview_path(format: :json, kind: "due", text: "sex")

    assert_response :success
    assert_equal true, response.parsed_body["ok"]
    assert_equal({ "kind" => "due", "text" => "sex", "status" => "ok", "value" => "2026-12-18", "label" => "sex 18/12 · em 4 dias" }, response.parsed_body["data"])
  end

  test "answers a text it cannot read with the reason, as a preview and not as a failure" do
    get form_preview_path(format: :json, kind: "effort", text: "meia hora")

    assert_response :success
    assert_equal [ "error", "duração inválida: 'meia hora' (ex.: 90m, 2h, 1h30, 1d)" ], response.parsed_body["data"].values_at("status", "label")
  end

  test "answers nothing typed as blank, and a kind or a param it does not know as usage" do
    get form_preview_path(format: :json, kind: "due", text: "")
    assert_equal "blank", response.parsed_body.dig("data", "status")

    get form_preview_path(format: :json, kind: "weight", text: "1")
    assert_response :bad_request
    assert_equal "usage", response.parsed_body.dig("error", "code")

    get form_preview_path(format: :json, kind: "due", extra: "1")
    assert_response :bad_request
  end

  test "reads a preview in the machine's zone: the same instant is another day elsewhere" do
    travel_to Time.utc(2026, 12, 15, 1, 30) do
      get form_preview_path(format: :json, kind: "due", text: "hoje")
      assert_equal "2026-12-14", response.parsed_body.dig("data", "value")

      ENV["TZ"] = "Pacific/Auckland"
      Current.reset
      get form_preview_path(format: :json, kind: "due", text: "hoje")
      assert_equal "2026-12-15", response.parsed_body.dig("data", "value")
    end
  end

  test "lets an agent with a read token ask what a date means, and refuses a page of the owner's" do
    Brain::BearerAuth.with_tokens(TOKENS) do
      reset!
      get form_preview_path(format: :json, kind: "due", text: "+3d"), headers: { "Authorization" => "Bearer leitura" }
      assert_response :success
      assert_equal "2026-12-17", response.parsed_body.dig("data", "value")

      get new_task_path(format: :json), headers: { "Authorization" => "Bearer leitura" }
      assert_response :forbidden
    end
  end

  # -- the combobox's options -------------------------------------------------------------------------------------------

  test "lists the people a text finds, with nova pessoa last when the text is nobody yet" do
    get form_options_path("people", q: "Marina-demo")
    assert_select "li[role=option][data-value=marina-demo]", text: /Marina-demo/
    assert_select "li[data-create]", count: 0

    get form_options_path("people", q: "Marina")
    assert_select "li[role=option][data-value=marina-demo]"
    assert_select "li[data-create=?]", "Marina"

    get form_options_path("people", q: "Fulana de Tal")
    assert_select "li[role=option][data-value]", count: 0
    assert_select "li[role=option][data-create=?]", "Fulana de Tal", text: /Nova pessoa: Fulana de Tal/
  end

  test "searches a text longer than a name by its start, and offers no nova pessoa for it" do
    get form_options_path("people", q: "Marina-demo#{"x" * 10_000}")

    assert_response :success
    assert_select "li[data-create]", count: 0

    get form_options_path("people", q: "a" * 200)
    assert_select "li[data-create=?]", "a" * 200
  end

  test "escapes what it lists: a person named like markup is text" do
    acting_as(:owner) { Person.add(name: "<img src=x onerror=alert(1)> Silva") }
    get form_options_path("people", q: "silva")

    assert_select "img", count: 0
    assert_select "li[role=option]", text: /<img src=x/
  end

  test "lists projects, deliverables of a project and areas, and answers 404 to a source it does not have" do
    get form_options_path("projects", q: "reforma")
    assert_select "li[data-value=PROJ-91]", text: /Reforma da loja/

    get form_options_path("deliverables", project: "PROJ-91")
    assert_select "li[data-value^='PROJ-91.']"
    assert_select "li[data-value^='PROJ-92.']", count: 0

    get form_options_path("areas", q: "produ")
    assert_select "li[data-value=producao]"

    # The plan's goals and the processes extension's records (P3-11b) are sources too; an unknown one is not found.
    get form_options_path("goals", q: "sustos")
    assert_select "li[data-value=GOAL-91]"

    get "/formularios/opcoes/wins"
    assert_response :not_found
  end

  # -- Nova tarefa ------------------------------------------------------------------------------------------------------

  test "opens Nova tarefa over the board, its fields drawn from the command's params, with the key and the words from the locale" do
    get new_task_path

    assert_response :success
    assert_select "h1", text: "Tarefas"
    assert_select "dialog#form-dialog[data-form-dialog='actions.open']" do
      assert_select "h2", text: "Nova tarefa"
      assert_select "form[action=?][method=post]", tasks_path
      assert_select "form[data-controller=form][data-form-changed-only-value=false]"
      assert_select "input[name='task[title]'][required][maxlength=300]"
      assert_select "select[name='task[list]'] option[selected][value=mine]", text: "Minhas · eu devo"
      assert_select "input[name='task[due]'][placeholder=?]", "hoje · amanhã · sex · +3d · 20/10 · 2026-10-20"
      assert_select "input[name='task[effort]'][placeholder=?]", "90m · 2h · 1h30 · 1d"
      assert_select "[data-form-preview=due]", text: "sem prazo"
      assert_select "[data-form-preview=effort]", text: "sem estimativa"
      assert_select "select[name='task[priority]'] option[selected][value=normal]"
      assert_select "[data-controller=combobox] input[role=combobox]", count: 5
      assert_select "[data-controller=combobox][data-combobox-create-url-value=?]", "/pessoas.json", count: 2
      assert_select "input[name='task[people][]'][type=hidden]"
      assert_select "[data-controller=combobox][data-combobox-url-value=?][data-combobox-name-value=?]", form_options_path("tasks"), "task[blocked][]"
      assert_select "button[aria-keyshortcuts=?]", "Meta+Enter Control+Enter", text: /Criar tarefa/
      assert_select "a[aria-keyshortcuts=Escape][href=?]", tasks_path, text: /Cancelar/
    end
    assert_select "a[aria-keyshortcuts=n][href=?]", new_task_path, text: "Nova tarefa"
  end

  test "shows no field of the provenance, which a browser cannot assert" do
    get new_task_path

    assert_select "[name$='[prov]'], [name$='[source]']", count: 0
  end

  test "opens a task from the form: the due date and the effort read by the server, the people, the project and its deliverable" do
    assert_difference [ -> { Task.count }, -> { Event.where(action: "task_opened").count } ], 1 do
      post tasks_path, params: { task: { title: "Ligar para a farinheira", list: "mine", due: "sex", effort: "1h30", project: "PROJ-91", deliverable: "PROJ-91.1",
        priority: "alta", people: [ "", "marina-demo", "heitor-demo" ], owner: "", link: "" }, commit: "Criar tarefa" }
    end

    task = Task.order(:id).last
    assert_redirected_to task_path(task)
    assert_equal [ "Ligar para a farinheira", "mine", Date.new(2026, 12, 18), 90, "PROJ-91", "PROJ-91.1", "alta", "voce" ],
      [ task.title, task.list, task.due_on, task.effort_minutes, task.project.code, task.deliverable.code, task.priority, task.owner.slug ]
    assert_equal %w[ heitor-demo marina-demo ], task.people.map(&:slug).sort
    follow_redirect!
    assert_select "#toasts", text: /Tarefa #{task.code} criada\./
  end

  test "opens a task for someone else in Aguardando, owned by them" do
    post tasks_path, params: { task: { title: "Receber a nota do forno", list: "waiting", owner: "caio-demo", due: "20/12" } }

    task = Task.order(:id).last
    assert_equal [ "waiting", "caio-demo" ], [ task.list, task.owner.slug ]
  end

  test "puts the form back, with everything typed and the refusal beside the field, when the due date cannot be read" do
    assert_no_difference -> { Task.count } do
      post tasks_path, params: { task: { title: "Conferir a farinha", due: "depois de amanhã", effort: "1h", project: "PROJ-91", people: [ "marina-demo" ] } }
    end

    assert_response :unprocessable_content
    assert_select "h1", text: "Tarefas"
    assert_select "input[name='task[title]'][value=?]", "Conferir a farinha"
    assert_select "input[name='task[due]'][value=?][aria-invalid=true]", "depois de amanhã"
    assert_select "[data-field=due] [data-field-error]", text: /data não reconhecida: 'depois de amanhã'/
    assert_select "[data-form-preview=due]", text: "", count: 1
    assert_equal 1, css_select("[data-field=due]").text.scan("data não reconhecida").size, "the refusal is said once"
    assert_select "input[name='task[effort]'][value=?]", "1h"
    assert_select "[data-combobox-target=chip][data-value='PROJ-91']"
    assert_select "[data-combobox-target=chip][data-value='marina-demo']"
  end

  test "refuses a day the calendar lacks with the month's own words" do
    post tasks_path, params: { task: { title: "Fechar o mês", due: "31/02" } }

    assert_response :unprocessable_content
    assert_select "[data-field=due] [data-field-error]", text: "data inexistente: '31/02' não existe no calendário de 2026"
  end

  test "refuses a duration it cannot read beside the effort field, and one longer than a working year" do
    post tasks_path, params: { task: { title: "Fechar o mês", effort: "1,5h" } }
    assert_select "[data-field=effort] [data-field-error]", text: /duração inválida: '1,5h'/

    post tasks_path, params: { task: { title: "Fechar o mês", effort: "999d" } }
    assert_select "[data-field=effort] [data-field-error]", text: /duração inválida/
  end

  test "refuses a missing title, a title longer than the field and a param the command does not have, by the same schema as the JSON face" do
    post tasks_path, params: { task: { title: "" } }
    assert_response :unprocessable_content
    assert_select "[data-field=title] [data-field-error]", text: "Título não pode ficar em branco"

    post tasks_path, params: { task: { title: "x" * 301 } }
    assert_response :unprocessable_content
    assert_select "[data-field=title] [data-field-error]", text: /300/

    post tasks_path, params: { task: { title: "Algo", progress: "100", health: "ok" } }
    assert_response :unprocessable_content
    assert_select "[data-form-error]", text: /progress/

    assert_no_difference -> { Task.count } do
      post tasks_path, params: { task: { title: "Algo", list: "geladeira" } }
    end
    assert_select "[data-field=list] [data-field-error]", text: /list/
  end

  test "refuses a list longer than the cap, as the JSON face does" do
    post tasks_path, params: { task: { title: "Algo", people: Array.new(201) { "marina-demo" } } }

    assert_response :unprocessable_content
    assert_select "[data-field-error], [data-form-error]", text: /200 itens/
  end

  test "refuses a second copy of the params, beside the first, as the JSON face does" do
    post tasks_path, params: { task: { title: "Algo" }, title: "Outra" }

    assert_response :unprocessable_content
    assert_select "[data-field=title] [data-field-error]", text: /title/
  end

  test "refuses a write in a format it does not answer before anything is written, a title over the field included" do
    forno = tasks(:forno)

    assert_no_difference [ -> { Task.count }, -> { Event.count } ] do
      post "/tarefas.xml", params: { task: { title: "a" * 400, status: "fechada" } }
      assert_response :not_acceptable

      post tasks_path, params: { task: { title: "b" * 400 } }, headers: { "Accept" => "text/plain" }
      assert_response :not_acceptable

      post tasks_path, params: { task: { title: "Curto e bom" } }, headers: { "Accept" => "application/xml" }
      assert_response :not_acceptable

      patch task_path(forno, format: :xml), params: { task: { title: "c" * 400 } }
      assert_response :not_acceptable
    end
    assert_equal forno.title, forno.reload.title
  end

  test "judges a Turbo submit, whose answer may be a stream, by the schema as a form" do
    assert_no_difference -> { Task.count } do
      post tasks_path, params: { task: { title: "d" * 400 } }, headers: { "Accept" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml" }
    end

    assert_response :unprocessable_content
    assert_select "[data-field=title] [data-field-error]", text: "O parâmetro title passa de 300 caracteres."
  end

  test "refuses a task too like another, with the candidates, and keeps the form" do
    post tasks_path, params: { task: { title: "Conferir o forno a lenha" } }

    assert_response :unprocessable_content
    assert_select "input[name='task[title]'][value=?]", "Conferir o forno a lenha"
    assert_select "[data-form-error], [data-field-error]", text: /TASK-0901.*mude o título para dizer o que a distingue/m
    assert_no_match "not_duplicate_of", response.body
  end

  test "drops the browser's own keys, a blank choice and a blank number, and a list with a blank in it" do
    post tasks_path, params: { authenticity_token: "x", utf8: "✓", _method: "post", commit: "Criar", task: { title: "Lavar as formas", priority: "", list: "", people: [ "" ] } }

    assert_redirected_to task_path(Task.order(:id).last)
    assert_equal [ "normal", "mine" ], Task.order(:id).last.then { [ it.priority, it.list ] }
  end

  test "opens a task by the JSON face the way an agent does, with its source, and shows it only to an agent with the write scope" do
    Brain::BearerAuth.with_tokens(TOKENS) do
      reset!
      post tasks_path(format: :json), params: { title: "Ligar para a farinheira", due: "sex", due_reason: "a farinheira fecha no sábado", effort: "30m", source: "conversa de 14/12", prov: "declarado" }.to_json,
        headers: { "Authorization" => "Bearer escrita", "Content-Type" => "application/json" }

      assert_response :created
      assert_equal "TASK", response.parsed_body.dig("data", "task", "code")[0, 4]
      assert_equal [ "2026-12-18", true, "a farinheira fecha no sábado", 30 ], response.parsed_body["data"]["task"].values_at("due_on", "due_suggested", "due_reason", "effort_minutes")
      assert_equal [ "conversa de 14/12", "declarado", "agent" ], Task.order(:id).last.then { [ it.source, it.prov, it.events.sole.presence ] }

      reset!
      post tasks_path(format: :json), params: { title: "Sem fonte" }.to_json, headers: { "Authorization" => "Bearer escrita", "Content-Type" => "application/json" }
      assert_response :unprocessable_content

      reset!
      post tasks_path(format: :json), params: { title: "Leitura" }.to_json, headers: { "Authorization" => "Bearer leitura", "Content-Type" => "application/json" }
      assert_response :forbidden
    end
  end

  test "never lets the owner's own form assert a provenance" do
    post tasks_path, params: { task: { title: "Ligar para a farinheira", prov: "doc", source: "SRC-0901" } }

    task = Task.order(:id).last
    assert_equal [ "declarado", "painel" ], [ task.prov, task.source ]
  end

  # -- Editar -----------------------------------------------------------------------------------------------------------

  test "opens Editar over the task with its fields as they are, sending only what changes" do
    get edit_task_path("TASK-0902")

    assert_response :success
    assert_select "h1", text: /TASK-0902/
    assert_select "dialog#form-dialog[data-form-dialog='actions.update']" do
      assert_select "h2", text: "Editar TASK-0902"
      assert_select "form[action=?][method=post][data-form-changed-only-value=true]", task_path("TASK-0902")
      assert_select "input[name=_method][value=patch]"
      assert_select "input[name='task[title]'][value=?]", "Encomendar o forno novo"
      assert_select "fieldset[data-field=title][data-form-original=?]", '"Encomendar o forno novo"'
      assert_select "input[name='task[due]'][value=?]", "2026-12-20" if tasks(:forno_novo).due_on
      assert_select "[data-combobox-target=chip][data-value='PROJ-91']"
      assert_select "fieldset[data-field=people][data-form-original=?]", "[]"
      assert_select "fieldset[data-field=blocked][data-form-original=?]", '["TASK-0903"]'
      assert_select "fieldset[data-field=blocked] [data-combobox-target=chip][data-value='TASK-0903']"
    end
    assert_select "a[aria-keyshortcuts=e][href=?]", edit_task_path("TASK-0902"), text: "Editar"
    assert_select "a[aria-keyshortcuts=t][href=?]", due_task_path("TASK-0902"), text: "Prazo"
    assert_select "a[aria-keyshortcuts=d][href=?]", new_task_closure_path("TASK-0902"), text: /Concluir/
  end

  test "opens Prazo with the due date alone, at its own address" do
    get due_task_path("TASK-0901")

    assert_select "dialog h2", text: "Prazo de TASK-0901"
    assert_select "[data-field]", count: 1
    assert_select "form[action=?]", due_task_path("TASK-0901")
    assert_select "input[name='task[due]'][value=?]", "2026-12-18"
    assert_select "[data-form-preview=due]", text: "→ sex 18/12 · em 4 dias"
    assert_select "button", text: /Salvar prazo/
  end

  test "saves a due date from Prazo, and puts the Prazo dialog back, not Editar, when the date is refused" do
    patch due_task_path("TASK-0901"), params: { task: { due: "31/02" } }

    assert_response :unprocessable_content
    assert_select "dialog h2", text: "Prazo de TASK-0901"
    assert_select "[data-field]", count: 1
    assert_select "form[action=?]", due_task_path("TASK-0901")
    assert_select "input[name='task[due]'][value=?]", "31/02"
    assert_select "[data-field=due] [data-field-error]", text: "data inexistente: '31/02' não existe no calendário de 2026"
    assert_equal 1, css_select("[data-field=due]").text.scan("data inexistente").size, "the refusal is said once"
    assert_equal Date.new(2026, 12, 18), tasks(:forno).reload.due_on

    patch due_task_path("TASK-0901"), params: { task: { due: "20/12" } }
    assert_redirected_to task_path("TASK-0901")
    assert_equal Date.new(2026, 12, 20), tasks(:forno).reload.due_on
  end

  test "changes only what it is sent: a field that is absent stays, one that is blank clears" do
    task = tasks(:forno_novo)
    travel_to Time.utc(2026, 12, 14, 15)

    assert_difference -> { Event.where(eventable: task).count }, 1 do
      patch task_path(task), params: { task: { effort: "2h", project: "" } }
    end

    task.reload
    assert_redirected_to task_path(task)
    assert_equal [ 120, nil, nil, "Encomendar o forno novo", "normal" ], [ task.effort_minutes, task.project, task.deliverable, task.title, task.priority ]
    event = task.events.order(:id).last
    assert_equal %w[ deliverable effort project ], event.particulars["before"].keys.sort
  end

  test "sets and clears the due date through its own verbs, in one transaction with the rest" do
    task = tasks(:forno)

    patch task_path(task), params: { task: { due: "20/12", effort: "45" } }
    assert_equal [ Date.new(2026, 12, 20), 45 ], task.reload.then { [ it.due_on, it.effort_minutes ] }
    assert_equal %w[ task_due_set task_updated ], task.events.order(:id).last(2).map(&:action).sort

    patch task_path(task), params: { task: { due: "" } }
    assert_nil task.reload.due_on
    assert_equal "task_due_cleared", task.events.order(:id).last.action
  end

  test "records nothing, and says so, when every field is sent as it was (no JavaScript)" do
    task = tasks(:forno)

    assert_no_difference -> { Event.count } do
      patch task_path(task), params: { task: { title: task.title, list: "mine", priority: "alta", due: "2026-12-18", effort: "1h30", project: "", deliverable: "", owner: "", link: "" } }
    end

    assert_redirected_to task_path(task)
    follow_redirect!
    assert_select "#toasts", text: /Nada mudou em TASK-0901\./
  end

  test "puts the edit back with the typed words and the original in the dialog when a field is refused" do
    patch task_path("TASK-0901"), params: { task: { due: "ontem à noite", effort: "2h" } }

    assert_response :unprocessable_content
    assert_select "h1", text: /TASK-0901/
    assert_select "input[name='task[due]'][value=?]", "ontem à noite"
    assert_select "fieldset[data-field=due][data-form-original=?]", '"2026-12-18"'
    assert_select "input[name='task[effort]'][value=?]", "2h"
    assert_select "fieldset[data-field=effort][data-form-original=?]", '"1h30"'
    assert_select "[data-field=due] [data-field-error]"
  end

  test "refuses a field an edit does not have (people, status), and says which" do
    patch task_path("TASK-0901"), params: { task: { status: "fechada" } }

    assert_response :unprocessable_content
    assert_select "[data-field-error], [data-form-error]", text: /status/
    assert_equal "aberta", tasks(:forno).reload.status
  end

  test "edits by the JSON face the way an agent does" do
    Brain::BearerAuth.with_tokens(TOKENS) do
      reset!
      patch task_path("TASK-0901", format: :json), params: { effort: "2h", source: "conversa de 14/12", prov: "declarado" }.to_json,
        headers: { "Authorization" => "Bearer escrita", "Content-Type" => "application/json" }

      assert_response :success
      assert_equal 120, response.parsed_body.dig("data", "task", "effort_minutes")
    end
  end

  # -- Nova pessoa ------------------------------------------------------------------------------------------------------

  test "opens Nova pessoa over Pessoas, with the key" do
    get new_person_path

    assert_select "dialog[data-form-dialog='people.add'] h2", text: "Nova pessoa"
    assert_select "input[name='person[name]'][required][placeholder=?]", "Nome Sobrenome"
    assert_select "input[name='person[slug]'][placeholder=?]", "derivado do nome"
    assert_select "input[name='person[aliases]'][placeholder=?]", "Lu, Lu M."
    assert_select "a[aria-keyshortcuts=n][href=?]", new_person_path
  end

  test "adds a person from the form, with aliases split on commas" do
    assert_difference [ -> { Person.count }, -> { Event.where(action: "person_added").count } ], 1 do
      post people_path, params: { person: { name: "Fulana de Tal", aliases: "Fu, Fulaninha ,", role: "contadora", relation: "fornecedora", email: "" } }
    end

    person = Person.find_by!(slug: "fulana-de-tal")
    assert_redirected_to person_path(person)
    assert_equal %w[ Fu Fulaninha ], person.aliases.map(&:name).sort
  end

  test "adds a person inline, the way the combobox does, through the JSON face with the owner's session" do
    assert_difference -> { Event.where(action: "person_added").count }, 1 do
      post people_path(format: :json), params: { person: { name: "Beltrana Souza" } }.to_json, headers: { "Content-Type" => "application/json" }
    end

    assert_response :created
    assert_equal({ "slug" => "beltrana-souza", "name" => "Beltrana Souza", "role" => nil, "relation" => nil, "email" => nil, "aliases" => [] },
      response.parsed_body.dig("data", "person"))
  end

  test "refuses a person someone already is, beside the name, and keeps what was typed" do
    assert_no_difference -> { Person.count } do
      post people_path, params: { person: { name: "marina-demo", role: "sócia" } }
    end

    assert_response :unprocessable_content
    assert_select "[data-field=name] [data-field-error]",
      text: "'marina-demo' já é marina-demo; se for outra pessoa, adicione-a com um id curto próprio, diferente de marina-demo"
    assert_select "input[name='person[role]'][value=?]", "sócia"
  end

  test "adds a true homonym the way the refusal says: the same name, with an id curto of its own" do
    assert_no_difference -> { Person.count } do
      post people_path, params: { person: { name: "Marina-demo", role: "confeiteira" } }
    end
    assert_response :unprocessable_content
    assert_select "[data-field=name] [data-field-error]",
      text: "'Marina-demo' já é marina-demo; se for outra pessoa, adicione-a com um id curto próprio, diferente de marina-demo"

    assert_no_difference -> { Person.count } do
      post people_path, params: { person: { name: "Marina-demo", slug: "marina-demo" } }
    end
    assert_select "[data-field=slug] [data-field-error]", text: "já existe uma pessoa com o id curto 'marina-demo'"

    assert_difference [ -> { Person.count }, -> { Event.where(action: "person_added").count } ], 1 do
      post people_path, params: { person: { name: "Marina-demo", slug: "marina-outra", role: "confeiteira" } }
    end
    assert_redirected_to person_path("marina-outra")
    assert_equal [ "Marina-demo", "Marina-demo" ], [ people(:marina_demo).reload.name, Person.find_by!(slug: "marina-outra").name ]
  end

  test "refuses an inline person with a name that is already someone, in the envelope, in the owner's words" do
    post people_path(format: :json), params: { person: { name: "Sônia-demo" } }.to_json, headers: { "Content-Type" => "application/json" }

    assert_response :unprocessable_content
    assert_equal [ "validation", "name", "'Sônia-demo' já é sonia-demo; se for outra pessoa, adicione-a com um id curto próprio, diferente de sonia-demo" ],
      response.parsed_body["error"].values_at("code", "field", "message")
  end

  test "keeps the name of the refused event for an agent, which reads which command was refused" do
    Brain::BearerAuth.with_tokens(TOKENS) do
      reset!
      post people_path(format: :json), params: { name: "Sônia-demo", source: "conversa de 14/12", prov: "declarado" }.to_json,
        headers: { "Authorization" => "Bearer escrita", "Content-Type" => "application/json" }

      assert_response :unprocessable_content
      assert_equal "person_added: 'Sônia-demo' já é sonia-demo; se for outra pessoa, adicione-a com um id curto próprio, diferente de sonia-demo",
        response.parsed_body.dig("error", "message")
    end
  end

  test "never shows the owner the name of the event a refusal is named for, beside a field or above the form" do
    {
      -> { post people_path, params: { person: { name: "Nova Pessoa", slug: "Nova" } } } =>
        [ "slug", "id curto inválido 'Nova' (letras minúsculas, números e hífens, até 48; 'eu' e 'nova' não valem)" ],
      -> { post tasks_path, params: { task: { title: "Fechar", project: "PROJ-91", deliverable: "PROJ-92.1" } } } =>
        [ "deliverable", "o entregável PROJ-92.1 não é do projeto PROJ-91" ],
      -> { post project_deliverables_path("PROJ-91"), params: { deliverable: { title: "Contrato", weight: "0" } } } =>
        [ "weight", "peso: use um inteiro de 1 a 1000" ],
      -> { post project_deliverables_path("PROJ-91"), params: { deliverable: { title: " " } } } =>
        [ "title", "título: use uma linha só, não vazia" ]
    }.each do |request, (field, words)|
      request.call

      assert_response :unprocessable_content
      assert_select "[data-field=#{field}] [data-field-error]", text: words
      css_select("[data-field-error], [data-form-error]").each { assert_no_match(/\A\s*[a-z]+(?:_[a-z]+)+: /, it.text) }
    end
  end

  # -- Novo entregável --------------------------------------------------------------------------------------------------

  test "opens Novo entregável over the project's branch, and adds it with a due date read by the server" do
    get new_project_deliverable_path("PROJ-91")

    assert_response :success
    assert_select "h1", text: "Planejamento"
    assert_select "dialog[data-form-dialog='plan.add_deliverable'] h2", text: "Novo entregável"
    assert_select "input[name='deliverable[weight]'][type=number][min=1][value=1]"
    assert_select "a[aria-keyshortcuts=n][href=?]", new_project_deliverable_path("PROJ-91")

    assert_difference -> { Event.where(action: "deliverable_added").count }, 1 do
      post project_deliverables_path("PROJ-91"), params: { deliverable: { title: "Contrato do fornecedor", due: "20/12", weight: "2" } }
    end

    deliverable = projects(:reforma).deliverables.order(:id).last
    assert_equal [ "Contrato do fornecedor", Date.new(2026, 12, 20), 2 ], [ deliverable.title, deliverable.due_on, deliverable.weight ]
    assert_redirected_to "/planejamento/#{deliverable.code}"
  end

  test "refuses a weight that is not a whole number from 1, beside the field" do
    post project_deliverables_path("PROJ-91"), params: { deliverable: { title: "Contrato", weight: "0" } }

    assert_response :unprocessable_content
    assert_select "[data-field=weight] [data-field-error], [data-form-error]"
    post project_deliverables_path("PROJ-91"), params: { deliverable: { title: "Contrato", weight: "1.5" } }
    assert_response :unprocessable_content
  end

  test "answers 404 to a project Brain does not hold" do
    get new_project_deliverable_path("PROJ-999")

    assert_response :not_found
  end

  # -- Registrar conquista ----------------------------------------------------------------------------------------------

  test "records a win from the form, with its ref, and refuses a ref that is no record" do
    get new_win_path
    assert_select "dialog[data-form-dialog='deliveries.record'] h2", text: "Registrar conquista"
    assert_select "textarea[name='win[result]']"
    assert_select "a[aria-keyshortcuts=n][href=?]", new_win_path

    assert_difference -> { Win.count }, 1 do
      post wins_path, params: { win: { title: "Primeira fornada vendida", ref: "TASK-0901", result: "42 pães", impact: "", evidence: "" } }
    end
    win = Win.order(:id).last
    assert_redirected_to win_path(win)
    assert_equal [ "TASK-0901", "42 pães", nil ], [ win.ref.code, win.result, win.impact ]

    post wins_path, params: { win: { title: "Outra", ref: "TASK-9999" } }
    assert_response :unprocessable_content
    assert_select "input[name='win[ref]'][value=?]", "TASK-9999"
  end

  # -- a form that is not the owner's ---------------------------------------------------------------------------------

  test "keeps the forms behind the owner's session" do
    reset!
    get new_task_path
    assert_response :unauthorized

    post tasks_path, params: { task: { title: "Sem sessão" } }
    assert_includes [ 401, 403 ], response.status
  end

  # -- a text over its limit, which is refused before the form's record is loaded ----------------------------------------
  test "puts the form back, with what he typed, when a text is over its limit" do
    long = "forno " * 400

    {
      task_closure_path("TASK-0901") => [ :post, { task: { how: long } }, "Como foi" ],
      person_merge_path("caio-demo") => [ :post, { merge: { into: "heitor-demo", why: long } }, "Caio-demo" ],
      person_aliases_path("caio-demo") => [ :patch, { aliases: { add: Array.new(51) { "Caio-demo #{it}" }.join(", ") } }, "Caio-demo" ],
      decision_supersession_path("DEC-0903") => [ :post, { supersession: { title: long, rationale: "o forno novo" } }, "DEC-0903" ]
    }.each do |path, (verb, params, words)|
      assert_no_difference -> { Event.count }, path do
        public_send verb, path, params:
      end

      assert_response :unprocessable_content, path
      assert_select "dialog form[action=?]", path do
        assert_select "[data-field-error]", { minimum: 1 }, path
      end
      assert_select "dialog", { text: /#{words}/ }, path
      assert_match params.values.first.values.first.first(20), response.body
    end
  end

  test "answers a text over its limit for a record nobody has as any address nobody has" do
    post task_closure_path("TASK-9999"), params: { task: { how: "forno " * 400 } }

    assert_response :not_found
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
