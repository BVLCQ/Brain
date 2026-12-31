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

  # The digests the release publishes against this version's, and the file as it is on this machine (spec/08 §5).
  test "says before the press that this version changes how the system starts Brain, only when it does" do
    sign_in_as_owner
    ours = Brain::Launcher::ServiceFiles.fingerprints
    ServiceFilesRig::HOSTS.each do |system, host|
      path, today = installed_service(system, host)
      older = @files.text("service", without: %w[ BRAIN_DEMO ExitTimeOut ])
      another = ours.merge(system => ours[system].merge("service" => "f" * 64))
      {
        "the same file" => [ ours, today, nil ], "another file" => [ another, today, "changes" ],
        "only service.env, which does not count here" => [ ours.merge(system => ours[system].merge("environment" => "f" * 64)), today, nil ],
        "only another system's" => [ ours.merge("another" => { "service" => "f" * 64 }), today, nil ],
        "another, and not as Brain writes it" => [ another, "#{today}<!-- meu -->", "other" ], "the same, and not as Brain writes it" => [ ours, "#{today}#", nil ],
        "the same, over an older installer's" => [ ours, older, "changes" ], "a release that does not say" => [ nil, today, nil ],
        "another, and closed" => [ another, today, "closed", 0o400 ], "the same, over an older one, and closed" => [ ours, older, "closed", 0o400 ],
        "the same, and closed" => [ ours, today, nil, 0o400 ]
      }.each do |what, (digests, file, said, mode)|
        path.chmod(0o600)
        path.binwrite(file)
        path.chmod(mode || 0o600)
        assert_equal [ said ].compact, notices(digests), "#{system}: #{what}"
      end
      path.chmod(0o600)
    end

    assert_equal %w[ changes ], notices("linux" => { "service" => "f" * 64 })
    assert_select "[data-update-service-files=changes]", text: /muda como o sistema liga o Brain.*A sua escolha de abrir ou não o Brain com o sistema continua a mesma/m
    assert_no_broken_text
    Update::Apply.availability = -> { false }
    assert_empty notices("linux" => { "service" => "f" * 64 })
  end

  test "counts service.env where no service manager has a file, and says when it cannot be read" do
    sign_in_as_owner
    path, = installed_service("linux", "linux-gnu")
    another = { "linux" => { "service" => "f" * 64, "environment" => "f" * 64 } }
    @instance.service_env_path.chmod(0o644)
    assert_equal %w[ unread ], notices(another)
    assert_empty notices(Brain::Launcher::ServiceFiles.fingerprints)

    @instance.service_env_path.chmod(0o600)
    path.delete
    assert_empty notices("linux" => { "service" => "f" * 64 })
    assert_equal %w[ changes ], notices(another)

    @instance.service_env_path.delete
    assert_empty notices(another)
  end

  test "opens with digests of a shape it does not know" do
    sign_in_as_owner
    installed_service("linux", "linux-gnu")
    [ { "linux" => 3 }, { "linux" => "f" * 64 }, { "linux" => { "service" => 3 } }, {} ].each { |digests| assert_empty notices(digests) }
  end

  test "tells after the update what became of the file that starts Brain" do
    sign_in_as_owner
    installed_service("linux", "linux-gnu").first.binwrite("[Service]\n")
    both = { "service" => {}, "environment" => {} }
    {
      [ :succeeded, { "changed" => both } ] => /também foi trocado pelo desta versão/,
      [ :succeeded, { "changed" => { "environment" => {} }, "left" => { "service" => "other" } } ] => /não estava como a versão anterior o escreve.*instalar o Brain de novo por cima/m,
      [ :succeeded, { "left" => { "service" => "closed" } } ] => /estava fechado para mudanças.*abrir o arquivo para mudanças e instalar/m,
      [ :succeeded, { "left" => { "service" => "unread" } } ] => /não conseguiu ler como foi instalado.*instalar o Brain de novo por cima/m,
      [ :succeeded, { "left" => { "service" => "unsaid" } } ] => /não disse como o sistema deve ligar o Brain/,
      [ :succeeded, { "changed" => both, "owed" => "new" } ] => /ainda é o da versão antiga/,
      [ :rolled_back, { "changed" => both, "owed" => "old" } ] => /ainda é o da versão que não passou/,
      [ :succeeded, { "changed" => { "service" => {} }, "left" => { "environment" => "other" } } ] => /também foi trocado pelo desta versão/
    }.each do |(ending, files), words|
      ended(ending, files)
      get settings_update_path
      assert_select "[data-outcome=#{ending}]", text: words
      assert_no_broken_text
    end

    ended(:rolled_back, { "changed" => both })
    get settings_update_path
    assert_select "[data-outcome=rolled_back]", text: /o arquivo que diz/i, count: 0
    ended(:failed, nil, reason: :service_file)
    get settings_update_path
    assert_select "[data-outcome=failed][data-reason=service_file]", text: /o disco está cheio, ou o computador não deixou\.\s+Nada mudou no seu Brain/
  end

  test "stops telling him to install again once the file is as this version writes it" do
    sign_in_as_owner
    path, today = installed_service("macos", "darwin27")
    { "#{today}<!-- meu -->" => 1, today => 0 }.each do |file, told|
      path.binwrite(file)
      %w[ other closed unread ].each do |why|
        ended(:succeeded, { "left" => { "service" => why } })
        get settings_update_path
        assert_select "[data-outcome=succeeded]", text: /não mexeu n/, count: 1
        assert_select "[data-outcome=succeeded]", text: /instalar o Brain de novo/, count: told
      end
    end
  end

  private
    # What the page says before the press, of a release with these digests.
    def notices(digests)
      Update.state.write("available" => available("3.0.1").merge("service_files" => digests))
      get settings_update_path
      assert_response :success
      css_select("[data-update-service-files]").map { it["data-update-service-files"] }
    end

    # The files an installer of this version left in the scratch home, on the system given.
    def installed_service(system, host)
      data, home = @data_dir, @data_dir.join("home-#{system}")
      @instance = instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => data.to_s, "BRAIN_APP_DIR" => home.join("app").to_s }, home:, host_os: host, kernel_release: "6.8.0")
      Uninstall.launcher = -> { instance }
      @files = Brain::Launcher::ServiceFiles.from([ "system=#{system}", "label=app.brain3.default", "data_dir=#{data}", "app_dir=#{home.join("app")}", "port=8791", "ruby=/r/bin/ruby" ])
      instance.service_env_path.binwrite(@files.text("environment"))
      instance.service_env_path.chmod(0o600)
      path = instance.service_file("app.brain3.default").tap { it.dirname.mkpath }
      [ path, @files.text("service").tap { |text| path.binwrite(text) } ]
    end

    def ended(status, files, reason: :health)
      Update.job.path.delete if Update.job.path.exist?
      Update.job.start({ "version" => "3.0.1", "from" => "3.0.0" })
      Update.job.update { it["service_files"] = files.merge("starts" => "service") } if files
      Update.job.finish(status, **(status == :succeeded ? {} : { reason: }))
    end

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
