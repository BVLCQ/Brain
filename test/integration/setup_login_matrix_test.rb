require "test_helper"
require_relative "../support/login_service"

# The page's row of the matrix (Brain::Launcher::LoginMatrixTest): in each meeting of what the file says, what the system
# says and whose the service is, what A máquina shows, what the switch sends, and what is recorded.
class SetupLoginMatrixTest < ActionDispatch::IntegrationTest
  STEP = "/configuracao/maquina"
  # Why there is no switch, in words that are true of each: another folder's Brain has the icon as well.
  ELSEWHERE = { none: "Neste computador o Brain não liga sozinho: abra pelo ícone.",
    other: "Quem liga junto com o sistema é o Brain de outra pasta de dados, e o ícone abre aquele. Este não liga sozinho.",
    unreadable: "O Brain não consegue ler o arquivo do serviço de login, então não muda isso aqui. Peça ao seu agente para reinstalar o Brain." }.freeze

  setup { get dev_session_path }

  %w[ darwin24 linux-gnu ].each do |os|
    test "shows what the next login does, and turns it on and off, on #{os}" do
      [ false, true ].each do |wanted|
        LoginService.each_cell(@health_machine.data_dir.join(wanted.to_s), os) do |fake, file, system, service, cell|
          cell = "#{cell} · #{wanted ? "turn on" : "turn off"}"
          @health_machine.login_start = fake.login_start
          ours = service == :ours && system != :absent
          shows cell, ours ? system : :elsewhere, still_on: ours && file == :off && system == :on

          why = ELSEWHERE.fetch(service == :ours ? :none : service)
          assert_select "[data-login-start=elsewhere]", { text: why }, cell unless ours

          acts, answer = expected(wanted, file, system, ours)
          before = [ fake.opens_at_login, choice_of(fake) ]
          assert_difference -> { changes_recorded }, answer == :changed ? 1 : 0, cell do
            patch setup_login_start_path, params: { enabled: wanted.to_s }, headers: { "Referer" => "http://127.0.0.1#{STEP}" }
          end

          assert_equal acts, fake.acts, cell
          assert_equal before, [ fake.opens_at_login, choice_of(fake) ], "#{cell}: a refusal changed something" if answer.in?(%i[ refused elsewhere ])
          assert_equal [ wanted, wanted ? :on : :off ], [ fake.opens_at_login, fake.instance.login_choice || file ], cell if answer == :changed
          says cell, answer, why
        end
      end
    end
  end

  test "asks the system again when it kept opening Brain after he turned it off" do
    fake = LoginService.new(@health_machine.data_dir.join("home"), file: :off)
    @health_machine.login_start = fake.login_start
    fake.refuses = true
    patch setup_login_start_path, params: { enabled: "false" }, headers: { "Referer" => "http://127.0.0.1#{STEP}" }
    assert_match(/nada mudou/, flash[:alert])
    shows "refused again", :on, still_on: true

    fake.refuses = false
    patch setup_login_start_path, params: { enabled: "false" }
    shows "asked again", :off, still_on: false
  end

  test "says it was done when the system did it and its answer was lost" do
    fake = LoginService.new(@health_machine.data_dir.join("home"))
    @health_machine.login_start = fake.login_start
    fake.loses_answers = true
    patch setup_login_start_path, params: { enabled: "false" }
    assert_nil flash[:alert]
    assert_equal [ :off, false, 1 ], [ fake.instance.login_choice, fake.opens_at_login, changes_recorded ]
    shows "after", :off, still_on: false
  end

  private
    # The commands, and what comes of them: the file that cannot be read cannot be written either, and the system is put back.
    def expected(wanted, file, system, ours)
      verb = wanted ? "enable" : "disable"
      return [ [], :elsewhere ] unless ours
      return [ wanted ? [ "enable", *("disable" if system == :off) ] : [], :refused ] if file == :unreadable
      return [ [], :settled ] if (file == :off) == !wanted && (system == :on) == wanted

      [ [ verb ], :changed ]
    end

    def shows(cell, state, still_on:)
      get STEP
      assert_response :success, cell
      assert_select "[data-login-start=#{state}]", { count: 1 }, cell
      assert_select "[data-login-still-on]", { count: still_on ? 1 : 0 }, cell
    end

    def says(cell, answer, why)
      assert_redirected_to STEP, cell
      case answer
      when :elsewhere then assert_equal why, flash[:alert].upcase_first, cell
      when :refused then assert_match(/nada mudou/, flash[:alert], cell)
      else assert_nil flash[:alert], cell
      end
    end

    def changes_recorded = Event.where(action: "preference_login_start_changed").count

    def choice_of(fake) = fake.instance.login_start_path.then { it.file? ? it.read : it.exist? }
end
