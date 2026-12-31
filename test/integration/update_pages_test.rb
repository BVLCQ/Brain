require "test_helper"

# Atualização e Novidades (B-08, B-15; the owner's pick B of `cfg-atualizacao`, "Versão em destaque"): the versions in big
# numbers with their buttons, the live job's steps, how an update ended in plain words, and Novidades with the changelog
# behind a toggle. The updater never starts here: a fake spawner records what would have.
class UpdatePagesTest < ActionDispatch::IntegrationTest
  include MachineZone, ActiveJob::TestHelper

  FEED = Update::Source::DEFAULT_URL

  setup do
    travel_to Time.utc(2026, 12, 16, 15)
    @data_dir = @health_machine.data_dir
    @defaults = [ Update::Apply.spawner, Update::Apply.availability, Update::Apply.systemd ]
    # No service manager to ask, on Linux too (RealServiceManager).
    Update::Apply.systemd = -> { false }
    @spawned = []
    Update::Apply.spawner = ->(argv, env:) { @spawned << argv }
    Update::Apply.availability = -> { true }
  end

  teardown { Update::Apply.spawner, Update::Apply.availability, Update::Apply.systemd = @defaults }

  test "shows the installed version with nothing waiting, and its search button" do
    sign_in_as_owner

    get settings_update_path

    assert_select "h1", text: "Atualização e Novidades"
    assert_select "header p", text: "Versão #{Brain::Constants::VERSION}"
    assert_select "[data-stat=installed] [data-version]", text: Brain::Constants::VERSION
    assert_select "[data-stat=installed] [data-checked]", text: "ainda não checada"
    assert_select "[data-stat=available] [data-available]", text: "—"
    assert_select "[data-stat=available] .stat-desc", text: "nada novo"
    assert_select "button[data-command=update-check][aria-keyshortcuts=p]", text: "Procurar atualização"
    assert_select "button[data-command=update-apply]", count: 0
    assert_select "[data-update-job]", count: 0
    assert_select "#novidades [data-news] li[data-version='#{Brain::Constants::VERSION}']"
    assert_no_broken_text
  end

  test "looks at the feed on the button and shows the version waiting, its sentence, and the apply button" do
    sign_in_as_owner
    stub_request(:get, FEED).to_return(body: JSON.generate([ release("3.0.1") ]))

    post settings_update_check_path
    follow_redirect!

    assert_select ".alert", text: /A versão 3.0.1 está disponível/
    assert_select "header p", text: "#{Brain::Constants::VERSION} → 3.0.1"
    assert_select "[data-stat=available] [data-available]", text: "3.0.1"
    assert_select "[data-stat=installed] [data-checked]", text: "checada agora"
    assert_select "button[data-command=update-apply][aria-keyshortcuts=a]", text: "Atualizar agora"
    assert_select "#novidades li[data-version='3.0.1'] .badge", text: "nova"
  end

  test "says when the feed could not be read, and when the version is already the newest" do
    sign_in_as_owner
    stub_request(:get, FEED).to_timeout

    post settings_update_check_path
    follow_redirect!
    assert_select ".alert", text: /Não consegui falar com o lugar das versões/
    assert_select "[data-update-error=offline]"

    stub_request(:get, FEED).to_return(body: JSON.generate([ release(Brain::Constants::VERSION) ]))
    post settings_update_check_path
    follow_redirect!
    assert_select ".alert", text: /Você já está na versão mais nova/
  end

  test "lists Novidades with one sentence per version and the full changelog behind a toggle" do
    Update.state.write("available" => available("3.0.1"), "news" => [
      { "version" => "3.0.1", "date" => "2026-12-20", "sentence" => "O Brain volta sozinho se uma atualização falhar.", "changes" => [ "Atualização: volta automática.", "<b>x</b>" ] }
    ])
    sign_in_as_owner

    get settings_update_path

    assert_select "#novidades li[data-version='3.0.1'] p", text: /O Brain volta sozinho se uma atualização falhar\./
    assert_select "#novidades li[data-version='3.0.1'] details[data-changelog]:not([open]) summary", text: "Todas as mudanças"
    assert_select "#novidades li[data-version='3.0.1'] details li", count: 2
    assert_select "#novidades li[data-version='3.0.1'] details li b", count: 0, message: "a release's text is never markup"
    assert_select "#novidades li[data-version='#{Brain::Constants::VERSION}'] .badge", text: "instalada"

    get Nav::NEWS_PATH
    assert_select "h1", text: "Novidades"
    assert_select "[data-news] li[data-version='#{Brain::Constants::VERSION}']"
  end

  test "starts the update for the owner and shows the job's steps; leaving is fine, the job is a file" do
    Update.state.write("available" => available("3.0.1"))
    sign_in_as_owner

    assert_enqueued_with(job: Update::ApplyJob) { post settings_update_installation_path }
    follow_redirect!

    assert_select "[data-update-job][data-status=running] h2", text: "Atualizando para a 3.0.1"
    assert_select "[data-update-job] li[data-step]", count: Brain::Updater::Job::STEPS.size
    assert_select "[data-update-job] li[data-step=download][data-state=pending]"
    assert_select "[data-controller~=update-job][data-update-job-url-value$='.json']"
    assert_select "button[data-command=update-apply]", count: 0
    assert_select "button[data-command=update-check][disabled]"
    assert_equal "update_started", Event.order(:id).last.action
  end

  test "answers the job's steps and signature as JSON, for the page's poll" do
    sign_in_as_owner
    job = Update.job
    job.start({ "version" => "3.0.1", "from" => "3.0.0" })
    job.step(:download, :done)
    job.step(:verify, :running)

    get settings_update_path(format: :json)

    data = response.parsed_body["data"]
    assert_equal [ true, "3.0.0" ], [ data["running"], Brain::Constants::VERSION == "3.0.0" ? "3.0.0" : Brain::Constants::VERSION ]
    assert_equal %w[ done running pending ], data["steps"].first(3).pluck("state")
    first = data["signature"]
    job.step(:verify, :done)
    get settings_update_path(format: :json)
    assert_not_equal first, response.parsed_body.dig("data", "signature")
  end

  test "tells how an update ended in plain words: updated, switched back, refused" do
    sign_in_as_owner
    job = Update.job
    job.start({ "version" => "3.0.1", "from" => "3.0.0" })
    job.finish(:rolled_back, reason: :health)

    get settings_update_path
    assert_select "[data-outcome=rolled_back][data-reason=health]", text: /A versão 3.0.1 não passou: A checagem de saúde do Core falhou\. O Brain voltou sozinho para a versão 3.0.0, com seus dados como estavam antes/
    assert_equal 1, Event.where(action: "update_rolled_back").count

    job.start({ "version" => "3.0.1", "from" => "3.0.0" }) rescue nil
    Update.job.path.delete
    job.start({ "version" => "3.0.1", "from" => "3.0.0" })
    job.finish(:failed, reason: :checksum)
    get settings_update_path
    assert_select "[data-outcome=failed][data-reason=checksum]", text: /não confere com a impressão digital.*Nada mudou no seu Brain/
    assert_select "[data-update-job] li[data-step]"

    Update.job.path.delete
    job.start({ "version" => "3.0.1", "from" => "3.0.0" })
    job.finish(:succeeded)
    get settings_update_path
    assert_select "[data-outcome=succeeded]", text: "Atualizado para a versão 3.0.1."
    travel_to 2.days.from_now
    get settings_update_path
    assert_select "[data-outcome]", count: 0
  end

  test "says the old version did not start by itself after the way back, beside the outcome it keeps (#270)" do
    sign_in_as_owner
    Update.job.start({ "version" => "3.0.1", "from" => "3.0.0" })
    Update.job.finish(:rolled_back, reason: :health, rollback: "done")
    Update.job.update { it["start_failed"] = true }

    get settings_update_path

    assert_select "[data-outcome=rolled_back][data-reason=health]", text: /O Brain voltou sozinho para a versão 3\.0\.0.*não ligou sozinho: ele só abriu quando você clicou no ícone/m
    assert_equal({ "from" => "3.0.0", "to" => "3.0.1", "reason" => "health", "start_failed" => true }, Event.find_by!(action: "update_rolled_back").particulars)
  end

  test "tells, beside Atualizado, that the updater had judged the new version failed before it passed (#270)" do
    sign_in_as_owner
    Update.job.start({ "version" => "3.0.1", "from" => "3.0.0" })
    Update.job.update { it.merge!("failure" => "health") }
    Update.job.complete

    get settings_update_path

    assert_select "[data-outcome=succeeded]", text: /Atualizado para a versão 3\.0\.1\..*a checagem tinha falhado \(A checagem de saúde do Core falhou\.\)/m
  end

  test "says so, and offers no apply button, on a Brain that was not installed here" do
    Update::Apply.availability = -> { false }
    Update.state.write("available" => available("3.0.1"))
    sign_in_as_owner

    get settings_update_path

    assert_select "[data-update-unavailable]", text: /não foi instalado nesta máquina/
    assert_select "button[data-command=update-apply]", count: 0
  end

  test "refuses to apply with nothing new, with an update running, or when the Brain was not installed here" do
    sign_in_as_owner

    post settings_update_installation_path
    assert_redirected_to settings_update_path
    assert_equal "Não há versão nova para instalar. Procure uma atualização primeiro.", flash[:alert]

    Update.state.write("available" => available("3.0.1"))
    Update.job.start({ "version" => "3.0.1", "from" => "3.0.0" })
    post settings_update_installation_path
    assert_equal "Já há uma atualização em andamento.", flash[:alert]

    Update.job.path.delete
    Update::Apply.availability = -> { false }
    post settings_update_installation_path
    assert_match "não foi instalado nesta máquina", flash[:alert]
    assert_empty enqueued_jobs
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    def release(version)
      name = "brain-#{version}-#{Update.platform}.tar.gz"
      { "tag_name" => "v#{version}", "assets" => [ { "name" => name, "browser_download_url" => "https://github.com/BVLCQ/Brain/releases/download/v#{version}/#{name}" },
        { "name" => "SHA256SUMS", "browser_download_url" => "https://github.com/BVLCQ/Brain/releases/download/v#{version}/SHA256SUMS" } ] }
    end

    def available(version)
      { "version" => version, "tag" => "v#{version}", "package" => "brain-#{version}-#{Update.platform}.tar.gz", "package_url" => "https://github.com/x",
        "sums_url" => "https://github.com/y", "signature_url" => nil }
    end
end
