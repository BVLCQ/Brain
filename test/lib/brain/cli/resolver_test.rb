require "test_helper"

# `brain <area> <verb> [args] [--flags]` → one call of the catalog Brain serves (spec/03 §4, F-02, P4-02), read from the
# real catalog: the command by its words, the path's params and the required ones from positionals, every flag typed
# by the schema, and anything the schema does not take refused before a byte is sent.
class Brain::Cli::ResolverTest < ActiveSupport::TestCase
  Failure = Brain::Cli::Failure

  setup do
    @resolver = Brain::Cli::Resolver.new(JSON.parse(Brain::Commands::Catalog.as_json.to_json)["commands"])
  end

  test "resolves a command by its words, its required param from a positional and the rest from flags" do
    call = resolve("actions", "open", "Conferir o forno", "--due", "sex", "--priority=alta")

    assert_equal [ "actions.open", "POST", "/tarefas" ], [ call.name, call.method, call.path ]
    assert_equal({ "title" => "Conferir o forno", "due" => "sex", "priority" => "alta" }, call.body)
    assert_nil call.query
  end

  test "takes a hyphen for an underscore, in the words and in the flags" do
    call = resolve("plan", "add-deliverable", "PROJ-91", "Forno novo", "--weight", "3")

    assert_equal [ "plan.add_deliverable", "/planejamento/PROJ-91/entregaveis" ], [ call.name, call.path ]
    assert_equal({ "title" => "Forno novo", "weight" => 3 }, call.params)
  end

  test "fills the path's params first, each one a single escaped segment" do
    assert_equal "/tarefas/TASK-0902", resolve("actions", "update", "TASK-0902", "--title", "x").path
    assert_equal "/tarefas/TASK%201%2F..%3Fa%3D1", resolve("actions", "update", "TASK 1/..?a=1", "--title", "x").path
    assert_equal "/eventos/7/desfazer", resolve("events", "undo", "7").path
  end

  test "resolves the records' writes, a person by slug, a decision and a win by code, the narrative by its kind, and a person by any name" do
    merge = resolve("people", "merge", "heitor-demo-2", "--into", "heitor-demo")
    assert_equal [ "people.merge", "POST", "/pessoas/heitor-demo-2/unificacao" ], [ merge.name, merge.method, merge.path ]
    assert_equal({ "into" => "heitor-demo" }, merge.body)

    aliases = resolve("people", "alias", "caio-demo", "--add", "Caio-demo Obras", "--add", "Caio-demo Reforma")
    assert_equal [ "PATCH", "/pessoas/caio-demo/apelidos" ], [ aliases.method, aliases.path ]
    assert_equal [ "Caio-demo Obras", "Caio-demo Reforma" ], aliases.params["add"]

    assert_equal "/decisoes/DEC-0903/substituicao", resolve("decisions", "supersede", "DEC-0903", "--reason", "mudou").path
    assert_equal [ "decisions.add", "/decisoes" ], resolve("decisions", "add", "Abrir aos domingos").then { [ it.name, it.path ] }
    assert_equal [ "PATCH", "/conquistas/WIN-0901" ], resolve("deliveries", "revise", "WIN-0901", "--impact", "x").then { [ it.method, it.path ] }
    assert_equal({ "kind" => "brief", "body" => "## Hoje" }, resolve("notes", "write", "brief", "## Hoje").params)
    who = resolve("people", "resolve", "Mari-demo")
    assert_equal [ "GET", "/pessoas/nomes/resolucao", { "who" => "Mari-demo" } ], [ who.method, who.path, who.query ]
    assert_equal %w[ people.add people.alias people.merge people.resolve people.update ], @resolver.matching(%w[ people ]).map { it["name"] }.sort
  end

  test "refuses a path param that is empty, a dot or two" do
    [ "", ".", ".." ].each do |value|
      assert_usage(/parâmetro id/) { resolve("actions", "update", value, "--title", "x") }
    end
    assert_usage(/Falta o parâmetro id/) { resolve("actions", "update") }
  end

  test "types each flag by the schema: integers, repeated lists, and text kept as typed" do
    call = resolve("actions", "open", "Pão", "--people", "marina-demo", "--people", "heitor-demo", "--effort", "1h30")
    assert_equal %w[ marina-demo heitor-demo ], call.params["people"]
    assert_equal "1h30", call.params["effort"]

    assert_usage(/weight precisa ser do tipo integer/) { resolve("plan", "add-deliverable", "PROJ-91", "Forno", "--weight", "três") }
    assert_usage(/weight precisa ser do tipo integer/) { resolve("plan", "add-deliverable", "PROJ-91", "Forno", "--weight", "1.5") }
  end

  test "carries a GET's params in the query, typed as the schema says" do
    call = resolve("forms", "preview", "due", "--text", "sexta")

    assert_equal [ "GET", "/formularios/previa" ], [ call.method, call.path ]
    assert_equal({ "kind" => "due", "text" => "sexta" }, call.query)
    assert_nil call.body

    tree = resolve("plan", "tree", "--objetivo", "GOAL-91")
    assert_equal [ "plan.tree", "GET", "/planejamento", { "objetivo" => "GOAL-91" } ], [ tree.name, tree.method, tree.path, tree.query ]
  end

  test "puts the relayed quote beside the params of a write, and refuses one on a read" do
    assert_equal "pode abrir", resolve_quoted("pode abrir", "actions", "open", "Pão").body["quote"]
    assert_usage(/só num comando que grava/) { resolve_quoted("ok", "forms", "preview", "due") }
  end

  test "keeps unicode and line separators in a param as they were typed" do
    title = "Fermento ☕ a\u2028b\u2029c\u0085d"

    assert_equal title, resolve("actions", "open", title).params["title"]
  end

  test "takes everything after -- as positionals, even what looks like a flag" do
    assert_equal "--não-é-flag", resolve("actions", "open", "--", "--não-é-flag").params["title"]
  end

  test "refuses a flag the schema does not take, a missing value, a repeat and too many positionals" do
    assert_usage(/progress não existe/) { resolve("actions", "open", "Pão", "--progress", "1") }
    assert_usage(/due precisa de um valor/) { resolve("actions", "open", "Pão", "--due") }
    assert_usage(/due foi dado mais de uma vez/) { resolve("actions", "open", "Pão", "--due", "sex", "--due", "seg") }
    assert_usage(/argumentos demais para actions.open \(ele recebe: title\)/) { resolve("actions", "open", "Pão", "de", "queijo") }
    assert_usage(/Falta o parâmetro title/) { resolve("actions", "open", "--due", "sex") }
  end

  test "refuses a command the catalog does not list, and names it" do
    assert_usage(/Não conheço o comando tarefas abrir/) { resolve("tarefas", "abrir", "x") }
    assert_usage(/Falta o comando/) { resolve("--due", "sex") }
  end

  test "lists the commands under the words help asks about" do
    names = @resolver.matching(%w[ actions ]).map { it["name"] }
    assert_equal names.grep(/\Aactions\./), names
    assert_includes names, "actions.update"
    assert_includes names, "actions.close"
    assert_equal %w[ actions.open ], @resolver.matching(%w[ actions open ]).map { it["name"] }
    assert_empty @resolver.matching(%w[ act ])
  end

  test "reads a boolean as --flag, --no-flag or an explicit true or false" do
    resolver = Brain::Cli::Resolver.new([ { "name" => "demo.toggle", "method" => "POST", "path" => "/demo",
      "schema" => { "properties" => { "done" => { "type" => "boolean" }, "data" => { "type" => "object" }, "size" => { "type" => "number" } } } } ])

    assert_equal({ "done" => true }, resolver.resolve(%w[ demo toggle --done ]).params)
    assert_equal({ "done" => false }, resolver.resolve(%w[ demo toggle --no-done ]).params)
    assert_equal({ "done" => false }, resolver.resolve(%w[ demo toggle --done false ]).params)
    assert_equal({ "data" => { "a" => 1 } }, resolver.resolve([ "demo", "toggle", "--data", '{"a":1}' ]).params)
    assert_equal({ "size" => 2.5 }, resolver.resolve(%w[ demo toggle --size 2.5 ]).params)
    assert_raises(Failure) { resolver.resolve(%w[ demo toggle --done=talvez ]) }
    assert_raises(Failure) { resolver.resolve([ "demo", "toggle", "--data", "[1]" ]) }
    assert_raises(Failure) { resolver.resolve(%w[ demo toggle --size 1e400 ]) }
  end

  # A secret never goes on the command line (M-05, spec/03 §4): the CLI reads it from the standard input, one line, and a
  # simulation shows only that there is one.
  test "reads a secret param from the standard input, never from a flag or an argument" do
    call = @resolver.resolve(%w[ settings credential-set llm ], stdin: StringIO.new("chave-demo-da-entrada\n"))

    assert_equal [ "settings.credential_set", "PATCH", "/configuracoes/memoria/chaves/llm" ], [ call.name, call.method, call.path ]
    assert_equal({ "secret" => "chave-demo-da-entrada" }, call.params)
    assert_equal({ "secret" => "(segredo)" }, call.shown_params)

    assert_usage(/secret é segredo: ele vem pela entrada padrão/) { resolve("settings", "credential-set", "llm", "--secret", "chave-demo-na-linha") }
    assert_usage(/secret é segredo/) { resolve("settings", "credential-set", "llm", "--secret=chave-demo-na-linha") }
    assert_usage(/Há argumentos demais/) { resolve("settings", "credential-set", "llm", "chave-demo-na-linha") }
    # On a terminal bin/brain reads no standard input, so the refusal says where the key comes from.
    assert_usage(/Falta o segredo secret: ele vem pela entrada padrão, numa linha, de um arquivo \(< arquivo\) ou por um pipe/) { resolve("settings", "credential-set", "llm") }
    assert_usage(/Falta o segredo secret: ele vem pela entrada padrão/) { @resolver.resolve(%w[ settings credential-set llm ], stdin: StringIO.new(" \n")) }
    assert_usage(/passa de/) { @resolver.resolve(%w[ settings credential-set llm ], stdin: StringIO.new("x" * 10_001)) }
  end

  # Two secrets and one line (P5-12): which one it was, nobody can tell, and a wrong guess replaces a key that never comes back.
  test "takes each of a command's many secrets by its name, whatever the order" do
    { "embeddings_secret=chave-demo-b\nsecret=chave=demo-a==\n" => { "secret" => "chave=demo-a==", "embeddings_secret" => "chave-demo-b" },
      "embeddings-secret=chave-demo-b" => { "embeddings_secret" => "chave-demo-b" },
      "\r\nsecret=chave-demo-a\r\n\n" => { "secret" => "chave-demo-a" },
      "\n \n" => {} }.each do |lines, secrets|
      call = mode_set(lines)
      assert_equal({ "mode" => "full", **secrets }, call.params, lines)
      assert_equal secrets.keys.sort, call.shown_params.select { |_, shown| shown == "(segredo)" }.keys.sort, lines
    end
  end

  test "refuses a line that names none of a command's many secrets, one named twice or an empty one, and never says the line" do
    { "chave-demo-a" => /linha 1 da entrada padrão não diz/, "secret=chave-demo-b\nchave-demo-a" => /linha 2 da entrada padrão não diz/,
      "llm=chave-demo-a" => /linha 1 da entrada padrão não diz/, "mode=chave-demo-a" => /linha 1 da entrada padrão não diz/, "chave-demo-a=secret" => /linha 1 da entrada padrão não diz/,
      "secret=chave-demo-a\nsecret=chave-demo-b" => /segredo secret veio mais de uma vez/, "embeddings_secret= " => /segredo embeddings_secret veio vazio/ }.each do |lines, message|
      failure = assert_raises(Failure, lines) { mode_set(lines) }
      assert_equal "usage", failure.code
      assert_match message, failure.message
      assert_no_match(/chave-demo/, failure.message)
    end
    assert_match(/secret=… ou embeddings_secret=…/, assert_raises(Failure) { mode_set("chave-demo-a") }.message)
  end

  # Whoever reads the command's text learns how its keys travel, and a command that gains a second secret has to say it.
  test "says in the text of each command with many secrets how each is named" do
    many = @resolver.entries.select { @resolver.secrets(it).many? }

    assert_equal %w[ memory.mode_set ], many.pluck("name")
    many.each { |entry| @resolver.secrets(entry).each { assert_includes entry["summary"], "#{it}=" } }
  end

  test "leaves a secret out of the example the help prints" do
    entry = @resolver.find("settings.credential_set")

    assert_equal %w[ settings credential-set llm ], Brain::Cli::Help.example_argv(entry, %w[ llm ])
  end

  private
    def mode_set(lines) = @resolver.resolve(%w[ memory mode-set full ], stdin: StringIO.new(lines))

    def resolve(*tokens)
      @resolver.resolve(tokens)
    end

    def resolve_quoted(quote, *tokens)
      @resolver.resolve(tokens, quote:)
    end

    def assert_usage(message)
      failure = assert_raises(Failure) { yield }
      assert_equal "usage", failure.code
      assert_match message, failure.message
    end
end
