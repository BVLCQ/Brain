require "test_helper"
require_relative "../support/brain2_folder"
require_relative "../support/empty_brain"

# The keys of Brain 2 on the import's page (P9-02, spec/09 §1): one press reads their names, one yes stores the ones that come, and no
# value is ever anywhere else.
class ImportKeysTest < ActionDispatch::IntegrationTest
  include Brain2Folder, EmptyBrain, GateLines, DiskFixtures

  PAGE = "/configuracoes/instancia/importar"
  KEYS = "#{PAGE}/chaves"
  STREAM = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1#{PAGE}" }.freeze
  LLM, EMBEDDINGS = "HINDSIGHT_API_LLM_API_KEY", "HINDSIGHT_API_EMBEDDINGS_OPENAI_API_KEY"
  VALUE = "fw-segredo-demo-0001" # secret-scan: allow
  FULL = "llm_provider = \"fireworks\"\nembeddings_provider = \"openai\"\n".freeze

  setup do
    empty_the_brain
    MemorySetup.delete_all
    Credential.delete_all
    acting_as(:owner) { Extension.turn_on("brain2_import") }
    @folders = Pathname(Dir.mktmpdir("brain2-folder-"))
    @folder = write_bakery(@folders.join("padaria"))
    Area.create!(slug: "producao", name: "Produção")
    get dev_session_path
  end

  teardown { FileUtils.rm_rf(@folders) }

  test "names what comes and what does not, stores on his yes, and shows the value nowhere" do
    write_keys "#{LLM}=#{VALUE}\n#{EMBEDDINGS}=#{VALUE}\nGOOGLE_CLIENT_SECRET=#{VALUE}\nCHAVE_DEMO_KEY=#{VALUE}\nSK_LIVE_DEMOFARINHA=#{VALUE}\nsk-demo-0001=\n#{VALUE}\n"
    pages = []
    log = logging do
      open_gate
      pages << response.body
      confirm
      assert_redirected_to PAGE
      pages << response.body
      get PAGE
      pages << response.body
    end

    [ "Entra HINDSIGHT_API_LLM_API_KEY: a chave do modelo de IA. fireworks passa a ser o provedor escolhido. Nada sai agora", "api.fireworks.ai", "Não entra HINDSIGHT_API_EMBEDDINGS_OPENAI_API_KEY: aqui o provedor escolhido para os vetores é outro",
      "Não entra 1 nome do Google", "GOOGLE_CLIENT_SECRET", "Só o brain.toml diz que ela é desse provedor", "3 linhas têm nomes que o Brain não conhece: elas não entram", "1 linha do arquivo não deu para entender", "Não tem Desfazer" ].each { assert_includes @lines.gsub(/[“”]/, ""), it }
    assert_select "#toasts", text: /Chave do modelo de IA guardada, criptografada/
    assert_equal [ [ "memory.llm", VALUE ] ], Credential.all.map { [ it.key, it.value ] }
    assert_equal [ "embed", "fireworks", "local" ], MemorySetup.current.then { [ it.mode, it.provider_of("llm"), it.provider_of("embeddings") ] }
    assert_equal "brain2.keys", Approval.last.command
    assert_no_match(/#{VALUE}|sk-demo|DEMOFARINHA|CHAVE_DEMO/, [ *pages, log, written_in_the_clear, cookies.to_hash.to_json ].join("\n"))
    assert_not_includes log, LLM
    assert_empty Run.all
  end

  test "brings no key that his file gives to another provider than brain.toml, of the LLM or of the embeddings" do
    acting_as(:owner) { MemorySetup.current.configure(slots: { "embeddings" => { "provider" => "openai" } }) }
    { "HINDSIGHT_API_LLM_PROVIDER=anthropic" => LLM, "HINDSIGHT_API_LLM_BASE_URL=https://api.z.ai/v4" => LLM,
      "HINDSIGHT_API_EMBEDDINGS_OPENAI_BASE_URL=https://api.fireworks.ai/inference/v1" => EMBEDDINGS, "HINDSIGHT_API_EMBEDDINGS_PROVIDER=\"openai" => EMBEDDINGS }.each do |line, name|
      write_keys "#{line}\n#{name}=#{VALUE}\n"
      ask
      assert_select "[data-import-keys-names]", { text: /Não entra .#{name}.: o config\/.env e o brain.toml não dizem o mesmo provedor/ }, line
      assert_select "input[name='gate[ticket]']", { count: 0 }, line
      assert_no_match(/anthropic|z\.ai|inference/, response.body)
    end
  end

  test "brings the keys both files give to the same provider" do
    acting_as(:owner) { MemorySetup.current.configure(slots: { "embeddings" => { "provider" => "openai" } }) }
    write_keys <<~ENV
      HINDSIGHT_API_LLM_PROVIDER=openai
      HINDSIGHT_API_LLM_BASE_URL=https://api.fireworks.ai/inference/v1
      #{LLM}=#{VALUE}
      HINDSIGHT_API_EMBEDDINGS_PROVIDER=openai
      #{EMBEDDINGS}=#{VALUE}
    ENV
    open_gate
    confirm

    assert_equal %w[ memory.embeddings memory.llm ], Credential.pluck(:key).sort
  end

  test "says that brain.toml names no provider, and not that Brain 2 did not use the key" do
    write_keys "HINDSIGHT_API_LLM_PROVIDER=anthropic\n#{LLM}=#{VALUE}\n#{EMBEDDINGS}=#{VALUE}\n", memory: "llm_provider = \"\"\n"
    ask

    assert_select "[data-import-keys-names]", text: /Não entram 2 chaves: o brain.toml não diz de que provedor elas são/
    assert_select "[data-import-keys-names]", text: /não (é|são) os? escolhidos?/, count: 0
  end

  test "stores no blank value, and does not say that it did" do
    [ "\"   \"", "\u00A0", "'\u2003'" ].each do |blank|
      write_keys "#{LLM}=#{blank}\n"
      ask
      assert_select "[data-import-keys-none]", { count: 1 }, blank.inspect
      assert_select "input[name='gate[ticket]']", { count: 0 }, blank.inspect
    end
  end

  test "says that an address of his own does not come, instead of finding it wrong" do
    write_keys "HINDSIGHT_API_LLM_BASE_URL=https://llm.example.com/v1\n#{LLM}=#{VALUE}\n", memory: "llm_provider = \"custom\"\n"
    ask

    assert_select "[data-import-keys-names]", text: /Não entra .#{LLM}.: ela é de um provedor com endereço seu, que o Brain não traz do Brain 2/
    assert_select "[data-import-keys-names]", text: /não serve aqui|llm\.example/, count: 0
  end

  test "stores nothing beside a backup, and speaks of no import" do
    write_keys "#{LLM}=#{VALUE}\n"
    open_gate
    Run.new(kind: Backup::KIND, status: "na-fila", presence: "owner", actor_kind: "owner", arguments: {}).save!(validate: false)
    confirm

    assert_select "[data-import-refusal]", text: "Um backup está em andamento: espere ele terminar e tente de novo."
    assert_not Credential.exists?
  end

  test "asks again when the file, a key or a provider changed since, and stores nothing" do
    changes = [ -> { write_keys "#{LLM}=outra-demo-0002\n" }, -> { acting_as(:owner) { MemorySetup.current.configure(slots: { "llm" => { "provider" => "openai" } }) } } ]
    changes.each do |change|
      write_keys "#{LLM}=#{VALUE}\n"
      open_gate
      change.call
      confirm
      assert_response :unprocessable_entity
      assert_not Credential.exists?
    end
  end

  test "stores nothing when a key is set here while the act waits for its turn" do
    write_keys "#{LLM}=#{VALUE}\n"
    open_gate
    just_after(Brain2::Import::Keys, :look) { Credential.create!(key: "memory.llm", value: "daqui-demo") } # secret-scan: allow
    confirm

    assert_response :unprocessable_entity
    assert_select "[data-import-refusal]", text: /mudaram enquanto você decidia/
    assert_not_includes Credential.pluck(:value), VALUE
  end

  test "says that the folder went away under the act, and writes its address in no log" do
    write_keys "#{LLM}=#{VALUE}\n"
    open_gate
    log = logging do
      just_before(Brain2Import::Arrival, :key_values) { raise Errno::EIO, @folder.to_s }
      confirm
    end

    assert_select "[data-import-refusal]", text: /não conseguiu ler essa pasta/
    assert_not Credential.exists?
    assert_not_includes log.lines.grep_v(/flash|INSERT|SELECT/).join, @folder.to_s
  end

  test "keeps the key and the provider he has here, and says why with no gate when none comes" do
    acting_as(:owner) { MemorySetup.current.configure(slots: { "llm" => { "provider" => "fireworks", "key" => "daqui-demo" } }) } # secret-scan: allow
    write_keys "#{LLM}=#{VALUE}\n"
    ask

    assert_select "[data-import-keys-none]", text: /Nenhuma chave entra/
    assert_select "[data-import-keys-names]", text: /já há uma chave do modelo de IA aqui, e fica a daqui/
    assert_select "input[name='gate[ticket]']", 0
    assert_equal "daqui-demo", Credential.sole.value
  end

  test "brings a key to the provider he already chose here, though the mode uses it" do
    acting_as(:owner) { MemorySetup.current.configure(slots: { "embeddings" => { "provider" => "openai" } }) }
    write_keys "#{EMBEDDINGS}=#{VALUE}\n"
    open_gate
    assert_includes @lines, "que já é o provedor escolhido aqui"
    assert_no_difference -> { Event.where(action: "memory_setup_consented").count } do confirm end

    assert_equal [ "memory.embeddings", VALUE ], Credential.sole.then { [ it.key, it.value ] }
  end

  test "takes an address of his own by Brain's rule, and none that it refuses" do
    acting_as(:owner) { MemorySetup.current.configure(mode: "none") }
    { "https://vetores.example.com/v1" => "custom", "http://127.0.0.1:9/v1" => "custom", "http://vetores.example.com/v1" => nil, URI::HTTPS.build(host: "vetores.example.com", userinfo: "a:b").to_s => nil }.each do |url, provider|
      write_keys "#{EMBEDDINGS}=#{VALUE}\n", memory: "embeddings_provider = \"custom\"\nembeddings_model = \"modelo-demo\"\nembeddings_base_url = \"#{url}\"\n"
      ask
      assert_select "[data-import-keys-names]", { text: /o endereço ou o modelo.*não serve aqui/, count: provider ? 0 : 1 }, url
      next unless provider

      here = url.include?("127.0.0.1")
      assert_equal [ !here, here ], [ "Nada sai agora", "que fica neste computador, passa a ser o provedor escolhido" ].map { gate_lines_shown.join.include?(it) }, url
    end
    write_keys "#{EMBEDDINGS}=#{VALUE}\n", memory: "embeddings_provider = \"assinatura-demo\"\n"
    ask
    assert_select "[data-import-keys-names]", text: /não oferece para os vetores o provedor/
    assert_not Credential.exists?
  end

  # LM Studio does not run there (P5-12): his Brain 2's local vectors never come, and the keys do.
  test "brings to an Intel Mac the keys and never the local vectors of his file" do
    Brain::Platform.as("intel_mac") do
      write_keys "#{LLM}=#{VALUE}\n#{EMBEDDINGS}=#{VALUE}\n", memory: "llm_provider = \"fireworks\"\nembeddings_provider = \"local\"\n"
      open_gate
      confirm
      assert_redirected_to PAGE
      assert_equal [ "none", "fireworks", nil, nil ], MemorySetup.sole.then { [ it.mode, it.provider_of("llm"), it.providers["embeddings"], it.unsupported ] }
      assert_equal "memory.llm", Credential.sole.key

      write_keys "#{EMBEDDINGS}=#{VALUE}\n"
      open_gate
      confirm
      assert_equal [ "none", "openai" ], MemorySetup.sole.then { [ it.mode, it.provider_of("embeddings") ] }
    end
  end

  test "keeps a key of his own address from another one, though both are his" do
    acting_as(:owner) { MemorySetup.current.configure(mode: "none", slots: { "embeddings" => { "provider" => "custom", "base_url" => "https://a.example.com/v1", "model" => "m" } }) }
    { "https://b.example.com/v1" => 0, "https://a.example.com/v1" => 1 }.each do |url, gates|
      write_keys "#{EMBEDDINGS}=#{VALUE}\n", memory: "embeddings_provider = \"custom\"\nembeddings_model = \"m\"\nembeddings_base_url = \"#{url}\"\n"
      ask
      assert_select "input[name='gate[ticket]']", { count: gates }, url
    end
  end

  test "is refused to an agent, a relay and an unattended run, which see no name" do
    write_keys "#{LLM}=#{VALUE}\n"
    seen = acting_as(:owner) { Brain2::Import::Keys.look(@folder.to_s) }
    %i[ agent relay unattended ].each do |who|
      assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { Brain2::Import::Keys.look(@folder.to_s) } }
      assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { seen.choices } }
    end

    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write relay ]) }.token
    reset!
    post KEYS, params: { brain2_folder: @folder.to_s, quote: "pode trazer" }, headers: { "Authorization" => "Bearer #{token}", "Accept" => "application/json" }
    assert_includes [ 401, 403, 404, 406, 422 ], response.status
    assert_not_includes response.body, LLM
    assert_not Credential.exists?
  end

  test "is offered once there is something here, with the folder he imported, and imports nothing again" do
    Area.delete_all
    get PAGE
    assert_select "[data-import-keys]", 0

    write_keys "#{LLM}=#{VALUE}\n"
    post PAGE, params: { brain2_folder: @folder.to_s }, headers: STREAM
    post PAGE, params: { brain2_folder: @folder.to_s, gate: { ticket: ticket_shown } }, headers: STREAM
    Run.where(kind: Brain2::Import::KIND).sole.execute_now
    assert_not Credential.exists?, "the import brings no key"
    get PAGE
    get PAGE
    assert_select "[data-import-keys] input[name=brain2_folder][value=?]", @folder.to_s
    assert_no_difference([ -> { Task.count }, -> { Run.count } ]) { open_gate; confirm }
    assert_equal VALUE, Credential.sole.value
  end

  test "says beside the field what is wrong with the folder" do
    { "" => "Escreva o endereço", @folders.to_s => "não parece ser a do Brain 2" }.each do |typed, words|
      post KEYS, params: { brain2_folder: typed }, headers: STREAM
      assert_response :unprocessable_entity
      assert_select "[data-import-refusal]", { text: /#{words}/, count: 1 }
    end
    @folder.join("config/.env").delete
    ask
    assert_select "[data-import-refusal]", text: /não tem o arquivo de chaves/
  end

  private
    def write_keys(env, memory: FULL)
      @folder.join("config/.env").write(env)
      @folder.join("config/brain.toml").write("#{BRAIN_TOML}[memory]\n#{memory}")
    end

    def ask
      post KEYS, params: { brain2_folder: @folder.to_s }, headers: STREAM
      assert_response :unprocessable_entity
    end

    def open_gate
      ask
      @ticket, @lines = ticket_shown, gate_lines_shown.join("\n")
    end

    def confirm = post(KEYS, params: { brain2_folder: @folder.to_s, gate: { ticket: @ticket } }, headers: STREAM)
    def ticket_shown = Nokogiri::HTML(response.body).at_css("input[name='gate[ticket]']")["value"]

    # Every row of every table, as SQLite has it.
    def written_in_the_clear
      connection = ActiveRecord::Base.connection
      connection.tables.flat_map { connection.select_rows("SELECT * FROM #{connection.quote_table_name(it)}") }.to_s
    end

    def logging
      io = StringIO.new
      logger = ActiveSupport::Logger.new(io).tap { it.level = :debug }
      loggers = [ ActionController::Base, ActiveRecord::Base ].to_h { [ it, it.logger ] }
      loggers.each_key { it.logger = logger }
      Rails.logger.broadcast_to(logger)
      yield
      io.string
    ensure
      Rails.logger.stop_broadcasting_to(logger)
      loggers&.each { |owner, original| owner.logger = original }
    end
end
