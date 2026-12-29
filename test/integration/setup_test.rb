require "test_helper"

# The setup wizard's pages (spec/08 §4, P8-04a): the launcher opens it on a Brain with no owner and on no other, Início
# never does, a shift added from it comes back to it and to nowhere else, and who the owner is stays his to say.
class SetupPagesTest < ActionDispatch::IntegrationTest
  include TestExtension

  setup do
    @data_dir = Dir.mktmpdir
    @previous_data_dir, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], @data_dir
    get dev_session_path
  end

  teardown do
    # A setup that failed early made no folder, and the one in the environment is not this test's.
    if @data_dir
      FileUtils.remove_entry(@data_dir)
      ENV["BRAIN_DATA_DIR"] = @previous_data_dir
    end
  end

  test "opens the wizard from the launcher only while there is no owner, and Atualização wins" do
    get new_session_path(code: LaunchCode.mint)
    assert_redirected_to "/"

    forget_the_owner
    get new_session_path(code: LaunchCode.mint)
    assert_redirected_to "/configuracao"
    follow_redirect!
    assert_redirected_to "/configuracao/voce", "there is work here already, so nothing starts from zero"
    get new_session_path(code: LaunchCode.mint, to: "update")
    assert_redirected_to settings_update_path

    get root_path
    assert_response :success, "Início never sends him to the wizard, or he could not leave it"
  end

  test "keeps the way back to the setup on every page while there is no owner, and on none after" do
    [ root_path, settings_routine_path ].each do |path|
      get path
      assert_select "[data-setup]", count: 0
    end

    forget_the_owner
    pages = RoutePages.all.select { RoutePages.shell?(it) }
    assert_operator pages.size, :>=, 40
    pages.each do |path|
      get path
      assert_select "#shell-sidebar a[data-setup][href='/configuracao']", { count: 1, text: "Continuar a configuração" }, path
      assert_select "[aria-keyshortcuts~=q]", { count: 1 }, "#{path}: its key is its own"
    end
  end

  test "offers no setup when the people cannot be read" do
    Person.define_singleton_method(:find_by) { |*| raise ActiveRecord::StatementInvalid, "database disk image is malformed" }
    get settings_routine_path
    assert_response :success
    assert_select "[data-setup]", count: 0
  ensure
    Person.singleton_class.remove_method(:find_by)
  end

  test "comes back through the launcher to the step he saw last, which is all that crosses to the new session" do
    forget_the_owner
    get "/configuracao/inicio"
    before = session.to_hash
    get new_session_path(code: LaunchCode.mint)

    assert_equal %w[ owner setup_step ], session.to_hash.keys.sort - %w[ _csrf_token flash session_id ]
    assert_not_equal before["session_id"], session["session_id"]
    follow_redirect!
    assert_redirected_to "/configuracao/inicio"
  end

  test "comes back to the step he saw last, and sends an address that is no step there" do
    get "/configuracao/voce"
    assert_response :success
    get "/configuracao/inicio", headers: { "X-Sec-Purpose" => "prefetch" }
    get "/configuracao"
    assert_redirected_to "/configuracao/voce", "a page Turbo read ahead is not one he saw"
    get "/configuracao/memoria"
    assert_redirected_to "/configuracao"
  end

  test "draws the frame with the ways to begin, the import's among them" do
    get "/configuracao/inicio"

    assert_select "h1", count: 1, text: "Bem-vindo ao Brain"
    assert_select "nav [aria-current=step]", text: "Boas-vindas"
    assert_equal (1..Setup.new.steps.size).map(&:to_s), css_select("[data-step]").map { it["data-content"] }
    assert_equal %w[ novo brain2 ver-a-demo ], css_select("[data-beginning]").map { it["data-beginning"] }
    assert_select "main", text: /em breve/i, count: 0
    assert_select "a[href='/configuracao/voce'][aria-keyshortcuts='Meta+Enter Control+Enter']", text: "Continuar"
    assert_select "a[href='/'][aria-keyshortcuts=q]", text: "Sair e continuar depois"
  end

  test "marks a step he is past as done or missing, in words too" do
    turn_on_test_extension
    shown = -> { css_select("[data-step]").map { [ it["data-content"], it.text.squish ] } }

    get "/configuracao/batches"
    assert_equal [ [ "✓", "Boas-vindas · feito" ], [ "!", "Você e sua rotina falta preencher" ] ], shown.call.first(2)
    current = Setup.new.then { it.steps.index(it.find("batches")) }
    assert_equal (current + 1).to_s, shown.call[current].first
    acting_as(:owner) { Setup::Introduction.new(name: "Você (demo)", called: Person.owner.name).save }
    get "/configuracao/batches"
    assert_equal [ "✓", "Você e sua rotina · feito" ], shown.call.second
  end

  test "begins by an extension that is off: choosing changes nothing, Continuar turns it on and opens its step" do
    registry = Brain::Extensions.registry
    Brain::Extensions::Points.new(registry, registry.manifest("batches")).wizard_step :mudanca, label: "batches.wizard.label", template: "batches/wizard/step", at: :inicio

    get "/configuracao/inicio?caminho=mudanca"
    assert_select "[data-beginning=mudanca] a[aria-current=true][aria-keyshortcuts=c]", text: "Escolhido"
    assert_not Brain::Extensions.on?("batches")
    # It asks for a door the first time, so its dialog comes before; once he consented, Continuar turns it on at once.
    onward = css_select("main footer a[aria-keyshortcuts^=Meta]").sole
    assert_equal new_settings_extension_activation_path("batches", return_to: "/configuracao/mudanca"), onward["href"]
    get onward["href"]
    assert_select "dialog input[name=return_to][value='/configuracao/mudanca']"
    acting_as(:owner) { Extension.turn_on("batches", consent: %w[ batch_board ]) && Extension.find_by!(name: "batches").turn_off }
    get "/configuracao/inicio?caminho=mudanca"
    assert_select "main footer form[action=?] input[name=return_to][value='/configuracao/mudanca']", settings_extension_activation_path("batches")

    post settings_extension_activation_path("batches"), params: { return_to: "/configuracao/mudanca" }
    assert_redirected_to "/configuracao/mudanca"
    follow_redirect!
    assert_select "main", text: /As fornadas aparecem em Fornadas/
    get "/configuracao/inicio?caminho=mudanca"
    assert_select "main footer a[href='/configuracao/mudanca']", text: "Continuar"
  end

  test "introduces the owner, then goes on" do
    forget_the_owner

    post setup_introduction_path, params: { introduction: { name: "Você da Silva-demo", called: "Mestre-demo", role: "", email: "" } }
    assert_redirected_to after_voce
    assert_equal "Mestre-demo", Person.owner.name
    follow_redirect!
    assert_select "#toasts", text: /Pronto, Mestre-demo\./
    get "/configuracao/voce"
    assert_select "input[name='introduction[name]'][value='Você da Silva-demo']"
  end

  # The shell asks who the owner is before the action runs, and the request keeps that answer: the other tab's write, made
  # past this connection's cache as another connection's is, lands right after it.
  test "corrects the owner another tab made after this request read there was none" do
    owner = Person.owner
    forget_the_owner
    raced = false
    Shell.define_singleton_method(:new) do |**options|
      super(**options).tap do
        raced ||= Person.connection.raw_connection.execute("UPDATE people SET owner = 1 WHERE id = #{owner.id}")
      end
    end

    post setup_introduction_path, params: { introduction: { name: "Você da Silva-demo", called: "Mestre-demo", role: "", email: "" } }
    assert raced
    assert_redirected_to after_voce, "he loses nothing of what he typed"
    assert_equal [ [ owner.id, "Mestre-demo" ] ], Person.where(owner: true).pluck(:id, :name)
  ensure
    Shell.singleton_class.remove_method(:new)
  end

  test "keeps what he typed when it is refused, his name as text" do
    post setup_introduction_path, params: { introduction: { name: "<script>alert(1)</script>", called: "", role: "", email: "voce@" } }

    assert_response :unprocessable_entity
    assert_no_match "<script>alert(1)", response.body
    assert_select "input[name='introduction[name]'][value='<script>alert(1)</script>']"
    assert_select "input[aria-invalid=true][aria-describedby=introduction_called_error]"
    assert_select "#introduction_called_error", text: "Diga como você quer ser chamado"
    assert_select "#introduction_email_error", text: "Confira o e-mail: falta algo antes ou depois do @"
  end

  test "keeps who he is out of the log, and refuses a form with none of it" do
    filtered = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters).filter("introduction" => { "name" => "Você da Silva-demo" })
    assert_equal({ "introduction" => "[FILTERED]" }, filtered)

    [ {}, { introduction: "x" }, { introduction: { other: "x" } } ].each do |params|
      post setup_introduction_path, params: params
      assert_response :bad_request
    end
  end

  test "comes back to the step a shift was added or taken away from, and to nowhere else it may name" do
    get "/configuracao/voce"
    assert_select "form[data-shift-form] input[name=return_to][value='/configuracao/voce']"

    { "/configuracao/voce" => "/configuracao/voce", "https://evil.example.com/configuracao/voce" => settings_routine_path, "/tarefas" => settings_routine_path }.each do |asked, landed|
      post settings_routine_shifts_path, params: { return_to: asked, shift: { days: "7", start_time: "08:00", end_time: "12:00" } }
      assert_redirected_to landed
      delete settings_routine_shift_path(Shift.find_by!(weekday: 7)), params: { return_to: asked }
      assert_redirected_to landed
    end
  end

  test "keeps return_to a form's: the JSON face refuses it as any param it does not know" do
    assert_no_difference -> { Shift.count } do
      post settings_routine_shifts_path(format: :json), params: { return_to: "/configuracao/voce", days: "7", start_time: "08:00", end_time: "12:00" }, as: :json
    end
    assert_response :bad_request
    assert_equal "return_to", response.parsed_body.dig("error", "field")
  end

  test "draws a night shift on both of its days" do
    Shift.delete_all
    Shift.create!(weekday: 7, start_time: "22:00", end_time: "02:00")
    Shift.create!(weekday: 2, start_time: "22:00", end_time: "00:00")

    get "/configuracao/voce"
    assert_equal %w[ 0h 6h 12h 18h 24h ], css_select("[data-hour-marks] span").map(&:text)
    assert_equal %w[ 00:00–02:00 22:00–24:00 22:00–24:00 ], css_select("[data-stretch]").map { it["data-stretch"] }
    assert_select "[data-week] [role=img][aria-label='segunda: 00:00–02:00']"
    assert_select "[data-week] [role=img][aria-label='quarta: sem turno']"
  end

  test "answers a request of his that asks for no format, which gets no shell" do
    Setup.new.steps.map(&:path).each do |path|
      get path, headers: { "Accept" => "*/*" }
      assert_response :success, path
      assert_select "h1", 1
    end
  end

  test "answers no agent's token, whatever it may do" do
    Brain::BearerAuth.with_tokens("setup-agent-token" => { scopes: %w[ read write relay ] }) do
      headers = { "Authorization" => "Bearer setup-agent-token" }
      assert_no_difference [ -> { Person.count }, -> { Profile.count }, -> { Event.count } ] do
        post setup_introduction_path(format: :json), params: { introduction: { name: "a", called: "a" }, quote: "pode registrar" }, headers:, as: :json
      end
      assert_response :forbidden
      get setup_path(format: :json), headers: headers
      assert_response :forbidden
    end
  end

  private
    def after_voce
      Setup.new.then { it.after(it.find("voce")).path }
    end

    def forget_the_owner
      Person.where(owner: true).update_all(owner: false)
    end
end
