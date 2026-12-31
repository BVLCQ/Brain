require "test_helper"

# P8-05's proof, with two fake releases and no real network or machine: a release whose checksum or signature does not
# hold is refused and nothing of it is unpacked or switched; a release that downloads and checks fine but is broken is
# switched back, the databases as they were. The feed and the assets are WebMock stubs of the public mirror's; the
# detached updater runs in this process on a scratch installation.
class Update::ChainTest < ActiveSupport::TestCase
  include TaskTestHelper, ActiveJob::TestHelper, NativeFixtures

  FEED = "https://api.github.com/repos/BVLCQ/Brain/releases"
  ASSETS = "https://github.com/BVLCQ/Brain/releases/download"

  setup do
    @installation = FakeInstallation.new
    @health_machine.data_dir = @installation.data_dir
    Brain::NativeExtensions.data_dir = @installation.data_dir
    @health_machine.installed = true
    @defaults = [ Update.app_dir_source, Update::Apply.spawner, Update::Apply.availability, Update.version_source, Update::Apply.systemd ]
    # No service manager to ask, on Linux too (RealServiceManager).
    Update::Apply.systemd = -> { false }
    Update.app_dir_source = -> { @installation.app_dir }
    Update::Apply.availability = -> { true }
    @spawned = []
    Update::Apply.spawner = ->(argv, env:) { @spawned << [ argv, env ]; run_updater }
    ENV["BRAIN_DATA_DIR"] = @installation.data_dir.to_s
    @public_key = ENV.delete("BRAIN_UPDATE_PUBLIC_KEY")
    # The same whether this tree ships its key yet or not (P8-12a): each test says which key there is.
    Update::Source.shipped_key = @installation.root.join("release_signing_key.pem")
  end

  teardown do
    Update.app_dir_source, Update::Apply.spawner, Update::Apply.availability, Update.version_source, Update::Apply.systemd = @defaults
    Update::Source.shipped_key = nil
    ENV.delete("BRAIN_DATA_DIR")
    ENV["BRAIN_UPDATE_PUBLIC_KEY"] = @public_key if @public_key
    @installation.remove
  end

  test "finds the newest release with a package for this machine, and ignores drafts, other platforms and what is not newer" do
    stub_feed(
      release("3.0.3", draft: true), release("3.0.2", platform: "linux-riscv"), release("3.0.1"), release("3.0.0"),
      release("3.0.4", prerelease: true), { "tag_name" => "nightly", "assets" => [] }
    )

    found = Update::Check.run

    assert_equal "3.0.1", found["version"]
    assert_equal found, Update.state.available
    assert_equal "brain-3.0.1-#{Update.platform}.tar.gz", found["package"]
    assert_nil Update.state.error
    assert Update.state.checked_at
  end

  test "records why a look failed, keeps the last answer, and never raises" do
    stub_feed(release("3.0.1"))
    Update::Check.run
    stub_request(:get, FEED).to_timeout

    assert_nil Update::Check.run

    assert_equal "offline", Update.state.error
    assert_equal "3.0.1", Update.state.available["version"]
    stub_request(:get, FEED).to_return(status: 200, body: "<html>not json</html>")
    Update::Check.run
    assert_equal "unreadable", Update.state.error
  end

  test "reads Novidades from the release's CHANGELOG.md only when its SHA256SUMS vouches for it" do
    changelog = "## 3.0.1 - 2026-12-20\n\nO Brain atualiza sozinho e volta se algo falhar.\n\n- Atualização: volta automática.\n"
    stub_feed(release("3.0.1", changelog:))
    stub_request(:get, "#{ASSETS}/v3.0.1/SHA256SUMS").to_return(body: FakeRelease.new("3.0.1", changelog:).sums)
    stub_request(:get, "#{ASSETS}/v3.0.1/CHANGELOG.md").to_return(body: changelog)

    Update::Check.run

    version = Update::News.versions.find { it.version == "3.0.1" }
    assert_equal [ "O Brain atualiza sozinho e volta se algo falhar.", [ "Atualização: volta automática." ], :available ], [ version.sentence, version.changes, version.state ]

    stub_request(:get, "#{ASSETS}/v3.0.1/CHANGELOG.md").to_return(body: changelog.sub("volta se algo falhar", "faz outra coisa"))
    Update.state.write({})
    Update::Check.run
    assert_nil Update::News.versions.find { it.version == "3.0.1" }&.sentence.presence, "a changelog the list does not vouch for is not read"
  end

  test "refuses a package whose checksum does not hold: nothing is unpacked, switched or stopped" do
    good = FakeRelease.new("3.0.1")
    stub_feed(release("3.0.1"))
    serve(good, sums: good.sums.sub(/\A\h{64}/, "0" * 64))
    Update::Check.run

    apply_as_owner

    state = Update.job.read
    assert_equal [ "failed", "checksum" ], state.values_at("status", "reason")
    assert_equal %w[ done failed pending ], state["steps"].values_at(*%w[ download verify unpack ]).map { it["state"] }
    assert_nothing_changed
    assert_empty @spawned
  end

  test "refuses a release whose signature does not verify when a key is configured, and one with no signature" do
    key = OpenSSL::PKey.generate_key("ED25519")
    write_key(key)
    good = FakeRelease.new("3.0.1")
    stub_feed(release("3.0.1", signed: true))
    serve(good, signature: OpenSSL::PKey.generate_key("ED25519").sign(nil, good.sums))
    Update::Check.run

    apply_as_owner

    assert_equal [ "failed", "signature" ], Update.job.read.values_at("status", "reason")
    assert_nothing_changed

    stub_feed(release("3.0.1"))
    Update::Check.run
    Update.job.path.delete
    apply_as_owner

    assert_equal [ "failed", "signature" ], Update.job.read.values_at("status", "reason"), "a key is configured, so an unsigned list is refused"
    assert_nothing_changed
  end

  test "tells a download that fails on the network as a download, not as something unexpected" do
    good = FakeRelease.new("3.0.1")
    stub_feed(release("3.0.1"))
    serve(good)
    Update::Check.run
    stub_request(:get, "#{ASSETS}/v3.0.1/SHA256SUMS").to_timeout

    apply_as_owner

    assert_equal [ "failed", "download" ], Update.job.read.values_at("status", "reason")
    assert_nothing_changed
  end

  test "stops reading a package that grows past its limit, and the feed past its own" do
    good = FakeRelease.new("3.0.1")
    stub_feed(release("3.0.1"))
    serve(good)
    Update::Check.run
    stub_const_limit(Update::Apply, :MAX_PACKAGE, 100) do
      apply_as_owner
    end

    assert_equal [ "failed", "download" ], Update.job.read.values_at("status", "reason")
    assert_empty Update.directory.join("downloads").children
    assert_nothing_changed

    stub_const_limit(Update::Check, :MAX_FEED_BYTES, 10) { Update::Check.run }
    assert_equal "unreadable", Update.state.error
  end

  test "refuses to apply when BRAIN_UPDATE_PUBLIC_KEY names a key that cannot be read, instead of checking nothing" do
    good = FakeRelease.new("3.0.1")
    stub_feed(release("3.0.1"))
    serve(good)
    Update::Check.run
    ENV["BRAIN_UPDATE_PUBLIC_KEY"] = @installation.root.join("no-such-key.pem").to_s

    apply_as_owner

    assert_equal [ "failed", "signature" ], Update.job.read.values_at("status", "reason")
    assert_nothing_changed
  end

  test "applies a release that checks out, signed with the configured key" do
    key = OpenSSL::PKey.generate_key("ED25519")
    write_key(key)
    good = FakeRelease.new("3.0.1")
    stub_feed(release("3.0.1", signed: true))
    serve(good, signature: key.sign(nil, good.sums))
    Update::Check.run

    apply_as_owner

    assert_equal "succeeded", Update.job.read["status"]
    assert_equal "brain-3.0.1-#{Update.platform}", @installation.current_name
    assert_equal "primary rows|migrated-by-3.0.1", @installation.database
    assert_empty Update.directory.join("downloads").children, "the download is removed"
    assert_equal({ "update.check" => 1, "update.download" => 4 }, EgressEntry.group(:purpose).count)
    assert_equal %w[ api.github.com github.com release-assets.githubusercontent.com ], EgressEntry.distinct.pluck(:host).sort
    assert EgressEntry.all.all?(&:allowed)
  end

  test "asks for a signature from the day the running version ships a key, and takes the one its pair made" do
    assert_nil Update::Source.public_key
    key = OpenSSL::PKey.generate_key("ED25519")
    Update::Source.shipped_key.write(key.public_to_pem)
    good = FakeRelease.new("3.0.1")
    stub_feed(release("3.0.1"))
    serve(good)
    Update::Check.run
    apply_as_owner
    assert_equal [ "failed", "signature" ], Update.job.read.values_at("status", "reason")
    assert_nothing_changed

    stub_feed(release("3.0.1", signed: true))
    serve(good, signature: "#{[ key.sign(nil, good.sums) ].pack("m0")}\n")
    Update::Check.run
    Update.job.path.delete
    apply_as_owner

    assert_equal "succeeded", Update.job.read["status"]
  end

  test "switches a broken release back on its own, with the databases as they were" do
    broken = FakeRelease.new("3.0.1", breaks: :health)
    stub_feed(release("3.0.1"))
    serve(broken)
    Update::Check.run

    apply_as_owner

    state = Update.job.read
    assert_equal [ "rolled_back", "health" ], state.values_at("status", "reason")
    assert_nothing_changed
    assert_equal "primary rows", @installation.database
    assert @installation.service.running
    assert @installation.app_dir.join("versions", broken.name).directory?, "the broken release stays unpacked, ready to look at"
  end

  test "a migration that fails leaves the live data byte for byte and the old Brain running: the update failed, nothing to recover" do
    broken = FakeRelease.new("3.0.1", breaks: :migration)
    stub_feed(release("3.0.1"))
    serve(broken)
    Update::Check.run
    original = @installation.live_bytes

    apply_as_owner

    assert_equal [ "failed", "migration", "none" ], Update.job.read.values_at("status", "reason", "rollback")
    assert_equal original, @installation.live_bytes
    assert @installation.service.running
    assert_difference -> { Event.where(action: "update_failed").count }, 1 do
      Update::Outcome.settle
    end
  end

  test "an updater that dies after the new version started: the running app closes the job as done and nothing is rolled back" do
    good = FakeRelease.new("3.0.1")
    stub_feed(release("3.0.1"))
    serve(good)
    Update::Check.run
    killed = Class.new(Exception) # rubocop:disable Lint/InheritException
    job = Update.job
    job.define_singleton_method(:journal!) { |state| super(state); raise killed if state == "started" }
    Update::Apply.spawner = ->(_argv, env:) { assert_raises(killed) { run_updater } }
    replacing(Update, :job, -> { job }) { apply_as_owner }
    @installation.service.running = true
    @installation.service.define_singleton_method(:release) { "brain-3.0.1-#{Update.platform}" }

    replacing(Update, :installed_version, -> { "3.0.1" }) { Update::Outcome.settle }

    state = Update.job.read
    assert_equal [ "succeeded", "done" ], state.values_at("status", "journal")
    assert_equal "brain-3.0.1-#{Update.platform}", @installation.current_name
    assert_equal "primary rows|migrated-by-3.0.1", @installation.database
    assert_not Update.job.unsettled?
  end

  test "records the outcome once, as an event of its own" do
    broken = FakeRelease.new("3.0.1", breaks: :health)
    stub_feed(release("3.0.1"))
    serve(broken)
    Update::Check.run
    apply_as_owner

    assert_difference -> { Event.where(action: "update_rolled_back").count }, 1 do
      2.times { Update::Outcome.settle }
    end
    event = Event.find_by!(action: "update_rolled_back")
    assert_equal({ "from" => "3.0.0", "to" => "3.0.1", "reason" => "health" }, event.particulars.except("backup"))
    assert_equal "update_started", Event.where(action: %w[ update_started ]).sole.action
  end

  # P8-06's proof (spec/11 §8): three native local extensions across an update, one fine, one that fails to load, one whose
  # migration fails. The update lands, judged on the Core alone; the fine one comes back on; each failing one stays off by
  # itself with its error, its state and its data, which Saúde and Modo desenvolvedor show.
  test "an update with three native extensions lands; the fine one comes back on, and each failing one stays off with its error" do
    good = FakeRelease.new("3.0.1")
    stub_feed(release("3.0.1"))
    serve(good)
    Update::Check.run
    natives_on_before_the_update
    core_alone = nil
    Update::Apply.spawner = ->(argv, env:) { core_alone = native_state.read["on"]; @spawned << [ argv, env ]; run_updater }

    apply_as_owner

    state = Update.job.read
    assert_equal "succeeded", state["status"], "a native extension never stops nor switches back the update"
    assert_empty core_alone, "the new version came up on the Core alone"
    assert_equal %w[ forno_migra forno_painel forno_quebrado ], state.dig("native", "saved").map { it["name"] }
    assert_equal [ true, ">=3.0 <4" ], state.dig("native", "saved", 0).values_at("on", "api")
    assert_equal({ "forno_migra" => true, "forno_painel" => true, "forno_quebrado" => false }, state.dig("native", "precheck").transform_values { it["ok"] })
    release_folder = @installation.app_dir.join("versions", good.name).to_s
    assert @checks.select { it.first == "load" }.all? { it.last == release_folder }, "the pre-check runs the new release"
    assert_equal({ "id" => state["id"], "names" => %w[ forno_migra forno_painel forno_quebrado ], "passed" => [] }, native_state.read["restore"])

    restarts = @restarts
    Update.version_source = -> { "3.0.1" } # the Brain that turns them back on is the version the update landed
    perform_enqueued_jobs(only: Extension::NativesJob) { Extension::NativesJob.perform_now }

    assert_equal [ "forno_painel" ], native_state.read["on"], "the fine one loads at the next start"
    assert_nil native_state.read["restore"]
    assert_equal restarts + 1, @restarts, "one restart, to load it"
    assert_equal [ "enable", "forno_migra" ], @checks.find { it.first == "enable" && it[1] == "forno_migra" }&.first(2), "migrations run after the Core's"
    assert_not @checks.any? { it.first(2) == [ "enable", "forno_quebrado" ] }, "one that failed its pre-check is not loaded again"
    assert Extension.find_by!(name: "forno_painel").enabled
    broken, migrating = Extension.find_by!(name: "forno_quebrado"), Extension.find_by!(name: "forno_migra")
    assert_equal [ false, "Não carregou. Erro: ArgumentError: o forno não acende" ], [ broken.enabled, broken.last_error ]
    assert_equal [ false, "Uma migração dela falhou e foi desfeita. Erro: RuntimeError: a estufa esquentou demais" ], [ migrating.enabled, migrating.last_error ]
    assert_equal({ "stage_labels" => [ "fermento" ] }, migrating.saved_state["settings"], "its state is kept")
    assert_equal %w[ native.forno_migra native.forno_quebrado ], Health::Checks.natives.map(&:check)
    assert native_root.join("forno_migra").directory?, "its folder is never touched"
  end

  test "a broken release is switched back on the Core alone, and the native extensions come back on the old version" do
    broken = FakeRelease.new("3.0.1", breaks: :health)
    stub_feed(release("3.0.1"))
    serve(broken)
    Update::Check.run
    natives_on_before_the_update
    write_native("forno_velho")
    acting_as(:owner) { Extension::Natives.turn_on("forno_velho") }
    fail_check("forno_velho", "load_failed", "NameError: uninitialized constant Brain::SoNaNova", mode: "load")

    apply_as_owner

    assert_equal [ "rolled_back", "health" ], Update.job.read.values_at("status", "reason")
    assert_equal false, Update.job.read.dig("native", "precheck", "forno_velho", "ok"), "it fails on the new version only"
    perform_enqueued_jobs(only: Extension::NativesJob) { Extension::NativesJob.perform_now }
    assert_equal %w[ forno_painel forno_velho ], native_state.read["on"], "back on the old version, the new version's pre-check is not its judge"
    velho = Extension.find_by!(name: "forno_velho")
    assert_equal [ true, nil ], [ velho.enabled, velho.last_error ]
  end

  test "waits to turn them back on while the update still runs, and looks again later" do
    natives_on_before_the_update
    Update.job.start({ "version" => "3.0.1", "name" => "x", "from" => "3.0.0" })
    native_state.update { it.merge!("on" => [], "restore" => { "id" => Update.job.read["id"], "names" => [ "forno_painel" ] }) }
    clear_enqueued_jobs

    Extension::NativesJob.perform_now

    assert_equal [ "forno_painel" ], native_state.read.dig("restore", "names")
    assert_enqueued_jobs 1, only: Extension::NativesJob
  end

  private
    def release(version, platform: Update.platform, draft: false, prerelease: false, signed: false, changelog: nil)
      base = "#{ASSETS}/v#{version}"
      assets = { "brain-#{version}-#{platform}.tar.gz" => "#{base}/brain-#{version}-#{platform}.tar.gz", "SHA256SUMS" => "#{base}/SHA256SUMS" }
      assets["SHA256SUMS.sig"] = "#{base}/SHA256SUMS.sig" if signed
      assets["CHANGELOG.md"] = "#{base}/CHANGELOG.md" if changelog
      { "tag_name" => "v#{version}", "draft" => draft, "prerelease" => prerelease,
        "assets" => assets.map { |name, url| { "name" => name, "browser_download_url" => url } } }
    end

    def stub_feed(*releases)
      stub_request(:get, FEED).to_return(body: JSON.generate(releases), headers: { "Content-Type" => "application/json" })
    end

    # The assets GitHub serves behind a redirect to its CDN, as it does.
    def serve(release, sums: release.sums, signature: nil)
      base = "#{ASSETS}/v#{release.version}"
      cdn = "https://release-assets.githubusercontent.com/#{release.version}"
      bytes = release.tarball
      stub_request(:get, "#{base}/#{release.tarball_name}").to_return(status: 302, headers: { "Location" => "#{cdn}/package" })
      stub_request(:get, "#{cdn}/package").to_return(body: bytes)
      stub_request(:get, "#{base}/SHA256SUMS").to_return(body: sums)
      stub_request(:get, "#{base}/SHA256SUMS.sig").to_return(body: signature.to_s)
    end

    # `owner.name` answers `value` for the block (modules only).
    def replacing(owner, name, value)
      original = owner.method(name)
      owner.singleton_class.send(:define_method, name) { |*| value.call }
      yield
    ensure
      owner.singleton_class.send(:define_method, name, original)
    end

    def stub_const_limit(owner, name, value)
      old = owner.const_get(name)
      owner.send(:remove_const, name)
      owner.const_set(name, value)
      yield
    ensure
      owner.send(:remove_const, name)
      owner.const_set(name, old)
    end

    def write_key(key)
      path = @installation.root.join("release-key.pem")
      path.write(key.public_to_pem)
      ENV["BRAIN_UPDATE_PUBLIC_KEY"] = path.to_s
    end

    def apply_as_owner
      clear_enqueued_jobs
      acting_as(:owner) { assert Update::Apply.new.save }
      assert_enqueued_jobs 1, only: Update::ApplyJob
      Update::Apply.new.perform
    end

    # What the detached updater would do, run here against the scratch installation.
    def run_updater
      installation = @installation
      Brain::Updater::Applier.new(instance: installation.launcher, job: Update.job, service: installation.service, rails: installation.rails,
        up: -> { installation.up? }, served_version: -> { installation.served_version }, sleeper: ->(_) { }, up_timeout: 1).call
    end

    # Developer mode on and the bakery's three native extensions on, as their checks passed before the update; then the
    # checker answers as the throwaway process does on these fixtures (test/lib/brain/native_extensions/check_test.rb).
    def natives_on_before_the_update
      %w[ forno_painel forno_quebrado forno_migra ].each { place_native(it) }
      developer_mode_on
      acting_as(:owner) { %w[ forno_migra forno_painel forno_quebrado ].each { Extension::Natives.turn_on(it) } }
      Extension.find_by!(name: "forno_migra").update!(saved_state: { "api" => ">=3.0 <4", "settings" => { "stage_labels" => [ "fermento" ] } })
      @checks.clear
      fail_check("forno_quebrado", "load_failed", "ArgumentError: o forno não acende")
      fail_check("forno_migra", "migration_failed", "RuntimeError: a estufa esquentou demais", mode: "enable")
    end

    def assert_nothing_changed
      assert_equal "brain-3.0.0-#{Update.platform}", @installation.current_name
      assert_equal "primary rows", @installation.database
      assert_equal [ "brain-3.0.0-#{Update.platform}" ].sort, @installation.app_dir.join("versions").children.map { it.basename.to_s }.reject { it.start_with?("brain-3.0.1") }.sort
    end
end
