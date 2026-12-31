require_relative "fake_launcher_runner"

# An installed Brain's login service in a scratch home, for "Iniciar o Brain com o sistema" (P8-04f): the files are real,
# under the folder given, and the service manager is a fake that keeps what login opens and what is loaded, and refuses what
# the real one refuses (launchd loads no disabled service). Nothing reaches this computer's.
class LoginService
  FILES = %i[ on off missing unreadable ].freeze
  SYSTEMS = %i[ on off absent ].freeze
  SERVICES = %i[ ours other none unreadable ].freeze
  # What only looks.
  READS = %w[ print print-disabled show-environment is-enabled is-active ].freeze

  attr_reader :instance, :runner
  # `loses_answers`: a change takes effect and its command fails all the same. `silent`: what login opens is not said.
  # `lingers`: how many looks an agent taken out is still there for.
  attr_accessor :lingers, :refuses, :loses_answers, :silent, :opens_at_login, :loaded, :answers

  # The service's file as script/install writes it for a data folder (InstallerTest reads one it wrote).
  def self.file(folder, macos:)
    macos ? "    <key>BRAIN_DATA_DIR</key>\n    <string>#{folder}</string>\n" : %([Service]\nEnvironment="BRAIN_DATA_DIR=#{folder}"\n)
  end

  # A command of ~/.local/bin as script/install writes it for a data folder.
  def self.command(folder)
    "#!/bin/sh\n# brain3-command: the installed Brain 3.\nBRAIN_DATA_DIR='#{folder.to_s.gsub("'") { "'\\''" }}'\n"
  end

  # Every meeting of what the file says, what the system says and whose service it is, each in a home of its own.
  def self.each_cell(root, os)
    FILES.product(SYSTEMS, SERVICES).each_with_index do |(file, system, service), at|
      yield new(Pathname(root).join("#{os}-#{at}"), os:, file:, system:, service:), file, system, service, [ os, file, system, service ].join(" · ")
    end
  end

  def initialize(home, os: "darwin24", file: :missing, system: :on, service: :ours, data_dir: nil)
    @instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => data_dir&.then { Pathname(home).join(it).to_s } }.compact, home: Pathname(home), host_os: os, kernel_release: "6.8.0")
    @opens_at_login, @answers, @loaded = system != :off, system != :absent, false
    @runner = FakeLauncherRunner.new { answer(it) }
    write_choice file
    write_service service
  end

  def login_start = Brain::Launcher::LoginStart.new(instance, runner:)

  def service = Brain::Launcher::Service.new(instance, runner:, up: -> { true })

  # What was asked of the service manager that is more than a look, without the program and the name.
  def acts
    runner.calls.map(&:argv).select { it.first.in?(%w[ launchctl systemctl ]) }.map { it.drop(1) - %w[ --user ] }.reject { it.first.in?(READS) }
      .map { |argv| argv.reject { |word| word.include?("/") || word.include?(instance.label) }.join(" ") }
  end

  # Those of them that change what login opens.
  def changes = acts & %w[ enable disable ]

  def write_choice(file)
    instance.data_dir.mkpath
    path = instance.login_start_path
    file == :unreadable ? path.mkpath : (path.write("#{file}\n") unless file == :missing)
  end

  def write_service(whose, name: instance.label)
    path = instance.macos? ? instance.launchd_plist(name) : instance.systemd_unit(name)
    path.dirname.mkpath
    folder = whose == :ours ? instance.data_dir : instance.home.join("outra")
    case whose
    when :none then FileUtils.rm_f(path)
    when :unreadable then path.write("cortado")
    else path.write(self.class.file(folder, macos: instance.macos?))
    end
  end

  # What a start with no service needs: the recorded environment and a release.
  def write_release
    instance.service_env_path.write("PORT=8792\n")
    instance.service_env_path.chmod(0o600)
    instance.current_dir.join("bin").mkpath
    instance.current_dir.join("bin/rails").write("")
  end

  private
    def answer(argv)
      return nil unless argv.first.in?(%w[ launchctl systemctl ]) && answers

      whole = argv.last.count("/") == 1
      case (argv.drop(1) - %w[ --user ]).first
      when "enable", "disable" then !refuses && (self.opens_at_login = argv.include?("enable")).then { !loses_answers }
      when "is-enabled", "print-disabled" then silent ? nil : says_login(argv)
      when "print" then whole || loaded || lingering?
      when "is-active" then loaded
      when "bootstrap" then opens_at_login && !loaded && (self.loaded = true)
      when "bootout" then loaded && !(self.loaded = false)
      else true
      end
    end

    def lingering?
      return false unless lingers.to_i.positive? && runner.calls.any? { it.argv.include?("bootout") }

      self.lingers -= 1
      true
    end

    def says_login(argv)
      state = opens_at_login ? "enabled" : "disabled"
      argv.first == "systemctl" ? "#{state}\n" : %(\t\t"#{instance.label}" => #{state}\n)
    end
end
