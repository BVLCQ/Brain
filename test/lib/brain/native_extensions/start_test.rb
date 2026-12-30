require "test_helper"
require "socket"

# A real start of the server, in a process, a database and a data folder of its own (#375): Rails sets the locale and reads the
# texts after the natives register, which a test's own process, started long ago, never shows.
class Brain::NativeExtensions::StartTest < ActiveSupport::TestCase
  include NativeFixtures, ChildBrain

  START_WITHIN = 90.seconds

  # One native per text looked up while it registers: a rule's sentence, a point's name in it, the Core's name in it, an
  # error's own default sentence, and a sentence of the native's.
  REFUSED = {
    "forno_so" => "Brain::Extensions::Refused: Extensão forno_so: precisa de sumida_demo, que não está instalada.",
    "forno_ponto" => "Brain::Extensions::Refused: Extensão forno_ponto: skill 'Fora do molde' é inválido.",
    "forno_prefixo" => "Brain::Extensions::Refused: Extensão forno_prefixo: o prefixo TASK já é de o Core.",
    "forno_nome" => "Brain::Extensions::Refused: Já existe uma extensão chamada forno_nome.",
    "forno_erro" => "Brain::Error::NotFound: não consta",
    "forno_texto" => "RuntimeError: Falta lenha para este forno."
  }.freeze

  test "a native left out at a start says why in the owner's words, on its row and on his two screens" do
    write_refused
    data = child_brain.join("data").tap(&:mkpath)
    FileUtils.cp_r(native_root, data.join(Brain::NativeExtensions::FOLDER), preserve: true)
    state = Brain::NativeExtensions::State.new(data)
    state.update { it.merge!("developer_mode" => true, "on" => REFUSED.keys) }

    start_server(data) { state.read["failed"].size == REFUSED.size && state.read["booting"].empty? }

    after = child_result(AFTER_THE_START, development(data))
    REFUSED.each do |name, sentence|
      assert_match "Carregou, mas quebrou uma regra ao se registrar. Erro: #{sentence}", after["rows"][name], name
      after["pages"].each { |status, text| assert_equal [ 200, true ], [ status, text.include?(sentence) ], name }
    end
    assert_no_match(/translation missing/i, after.to_json)
  end

  # Issue 288. The process is the same before and after, so whoever started it, a service manager or a terminal, sees no end.
  { "sleeps" => "sleep", "never yields" => "loop { }" }.each do |how, code|
    test "a native that #{how} as it is required leaves a start on the Core alone, and both his screens say so" do
      write_native("forno_preso", top: code)
      data = child_brain.join("data").tap(&:mkpath)
      FileUtils.cp_r(native_root, data.join(Brain::NativeExtensions::FOLDER), preserve: true)
      state = Brain::NativeExtensions::State.new(data)
      state.update { it.merge!("developer_mode" => true, "on" => %w[ forno_preso ]) }

      start_server(data, Brain::NativeExtensions::Watchdog::LIMIT_VARIABLE => "2") { |port| up?(port) }

      assert_equal [ [], nil, [], { "forno_preso" => { "reason" => "hung_loading" } } ], state.read.values_at("on", "loading", "booting", "failed")
      after = child_result(AFTER_THE_START, development(data))
      says = I18n.t("native_extensions.reasons.hung_loading")
      assert_equal says, after["rows"]["forno_preso"]
      after["pages"].each { |status, text| assert_equal [ 200, true ], [ status, text.include?(says) ] }
    end
  end

  private
    def up?(port)
      Net::HTTP.get_response("127.0.0.1", "/up", port).is_a?(Net::HTTPOK)
    rescue SystemCallError
      false
    end

    # What the job after the start does (Extension::NativesJob), then the owner's two screens.
    AFTER_THE_START = <<~'RUBY'
      Rails.cache = ActiveSupport::Cache::MemoryStore.new # Saúde's last report is this checkout's otherwise
      failed = Brain::NativeExtensions.state.failed
      Current.set(presence: "owner") { Preference.current.turn_on_developer_mode(typed: "ok") }
      failed.each_key { Extension.create!(name: it, kind: "native_local", version: "1.0.0", enabled: true) }
      Extension::Natives.sync_now
      rows = Extension.where(name: failed.keys).to_h { [ it.name, it.last_error ] }
      app = ActionDispatch::Integration::Session.new(Rails.application)
      app.host! "127.0.0.1:3000"
      app.get "/dev/session"
      pages = %w[ /configuracoes/extensoes/modo-desenvolvedor /configuracoes/saude ].map { app.get(it); [ app.response.status, Nokogiri::HTML(app.response.body).text.squish ] }
      puts "RESULT" + { rows:, pages: }.to_json
    RUBY

    def write_refused
      write_native("forno_so", manifest: { "requires" => { "sumida_demo" => ">=1.0" } })
      write_native("forno_ponto", engine: "def self.register_points(ext) = ext.skill('Fora do molde')")
      write_native("forno_prefixo", manifest: { "records" => [ "fornada" ] },
        engine: "def self.register_points(ext) = ext.record_type('fornada', model: 'FornoPrefixo::Fornada', prefix: 'TASK')")
      write_native("forno_nome", engine: "def self.register_points(ext) = ext.skill('ask')")
      write_native("forno_erro", engine: "def self.register_points(ext) = raise(Brain::Error::NotFound)")
      texts = write_native("forno_texto", engine: "def self.register_points(ext) = raise(I18n.t('forno_texto.sem_lenha'))").join("config/locales").tap(&:mkpath)
      texts.join("pt-BR.yml").write({ "pt-BR" => { "forno_texto" => { "sem_lenha" => "Falta lenha para este forno." } } }.to_yaml)
      settle_modes(native_root.join("forno_texto"))
    end

    def development(data)
      { "RAILS_ENV" => "development", "BRAIN_DATA_DIR" => data.to_s, "DATABASE_URL" => "sqlite3:#{child_brain.join("brain.sqlite3")}",
        "QUEUE_DATABASE_URL" => "sqlite3:#{child_brain.join("queue.sqlite3")}", "CABLE_DATABASE_URL" => "sqlite3:#{child_brain.join("cable.sqlite3")}" }
    end

    # Starts it, waits until the block says the start is done, and stops the process it started, and only that one.
    def start_server(data, **more)
      port = TCPServer.open("127.0.0.1", 0) { it.addr[1] }
      log = child_brain.join("server.log")
      pid = Process.spawn(development(data).merge("PIDFILE" => nil, "SOLID_QUEUE_IN_PUMA" => nil, **more), "bin/rails", "server", "-b", "127.0.0.1", "-p", port.to_s,
        "-P", child_brain.join("server.pid").to_s, chdir: Rails.root.to_s, in: File::NULL, out: log.to_s, err: [ :child, :out ])
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + START_WITHIN
      until yield(port)
        ended = Process.wait(pid, Process::WNOHANG)
        pid = nil if ended
        flunk "the server did not start: #{log.read.last(3_000)}" if ended || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        sleep 0.1
      end
    ensure
      if pid
        Process.kill(:KILL, pid)
        Process.wait(pid)
      end
    end
end
