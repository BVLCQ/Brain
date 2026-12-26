require "test_helper"

# "Copiar diagnóstico" (B-06, Q-68 A): what went wrong, whole, and nothing personal. Each thing that must not leave is planted in the
# failed step's message and in the installer's file.
class Setup::DiagnosisTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, SetupMemory

  KEPT = "chave guardada simples".freeze
  PLANTED = {
    "a key Brain keeps, with no shape of a key" => KEPT,
    "a key by its prefix" => "sk-demo-abcdefgh",
    "a named key" => "OPENAI_API_KEY=curta1",
    "a named password" => "senha: forno123",
    "a bearer" => "Bearer abc.def",
    "a long token" => [ *"a".."m" ].zip(1..13).join,
    "an address with a user" => "https://voce:segredo@exemplo.test/x?token=1",
    "an address with none" => "http://painel.exemplo.test/fila",
    "an e-mail" => "voce-demo@exemplo.test",
    "this home" => "#{Dir.home}/padaria",
    "the runtime's home" => "/Users/voce-demo",
    "another home" => "/home/outra-pessoa/.config",
    "a Windows home" => "C:\\Users\\outra-pessoa\\AppData",
    "the user's name" => "usuário voce-demo recusado",
    "the owner's name" => "de Você (demo) agora"
  }.freeze
  LEAKS = [ KEPT, "sk-demo", "curta1", "forno123", "abc.def", "a1b2c3", "segredo", "exemplo.test", "outra-pessoa", "voce-demo", "Você (demo)", Dir.home,
    Etc.getpwuid.name ].freeze

  setup do
    choose "embed"
    Credential.create!(key: "memory.llm", value: KEPT)
    @health_machine.install_status_file.dirname.mkpath
  end

  PLANTED.each do |what, text|
    test "leaves out #{what}" do
      @health_machine.install_status_file.write("result=failed\nstep=Preparar #{text} fim\nmessage=#{text}\nPATH=#{text}\n")
      copied = diagnosis(memory_run(:failed, message: "Parou: #{text} fim"))

      LEAKS.each { assert_not_includes copied.downcase, it.downcase }
      assert_match(/Parou: .+ fim$/, copied, "the words around it stay")
      assert_match(/step=Preparar .+ fim$/, copied)
      assert_no_match(/message=|PATH=/, copied)
    end
  end

  test "drops what nobody sees, before a key can hide behind it" do
    hidden = "\e[31mParou\e[0m: \u202E\u200Bs\u200Bk-demo-abc\u2060defgh fim\a"
    @health_machine.install_status_file.write("step=#{hidden}\n")
    copied = diagnosis(memory_run(:failed, message: hidden))

    assert_no_match Brain::Invisible::HIDDEN, copied
    assert_equal 2, copied.scan("Parou: [chave] fim").size
  end

  test "writes a home that is not in the usual place as ~ too" do
    Memory::Runtime.machine = elsewhere = FakeRuntimeMachine.new(home: Pathname("/srv/casa-dele"))
    copied = diagnosis(memory_run(:failed, message: "Não abriu /srv/casa-dele/pasta"))
    assert_includes copied, "Não abriu ~/pasta"
  ensure
    FileUtils.rm_rf(elsewhere.data_dir)
  end

  test "says the version, the system, each step with its end and time, the reason and the installer's last run" do
    @health_machine.install_status_file.write("result=ok\nstep.1=Conferir o sistema|ok|0\n")
    run = memory_run(:failed)
    run.steps.first.update_columns(started_at: Time.current, finished_at: 12.seconds.from_now)
    lines = diagnosis(run.reload).lines(chomp: true)

    assert_equal "Brain #{Brain::Constants::VERSION} · linux · #{RbConfig::CONFIG["host_cpu"]}", lines.first
    assert_equal "Instalar a memória local (tentativa 1)", lines.second
    assert_match(/\A- Instalar o ambiente .* · falhou · 12 s · O ambiente de contêineres está instalado, mas desligado/, lines.third)
    assert_match(/· a-fazer\z/, lines.fourth)
    assert_equal [ "Última instalação do Brain", "- result=ok", "- step.1=Conferir o sistema|ok|0" ], lines.last(3)
  end

  test "stays one line a step whatever breaks the message has, and needs no installer's file or readable key" do
    Credential.connection.execute("UPDATE credentials SET value = 'ilegível'")
    copied = diagnosis(memory_run(:failed, message: "um\u2028dois\u2029três\u0085quatro\ncinco"))
    assert_includes copied, "um dois três quatro cinco"
    assert_equal 2 + Run.kinds.fetch("memory_install").steps.size, copied.lines.size
  end

  private
    def diagnosis(run) = Setup::Diagnosis.new(run).to_s
end
