require "test_helper"
require "yaml"
require "json"

# The clean-install jobs (B-06, A-12; P8-02): each builds a release from the commit under test, so it never waits on a
# published release, then runs script/install from it with no compiler, and a browser goes through the setup by the link
# the installer gives (P8-08). Forgejo's runs on the PR; GitHub's run after the merge, on macOS and on Windows with WSL2.
# Their shape is held here, like release.yml's.
class InstallWorkflowTest < ActiveSupport::TestCase
  INSTALLER = Rails.root.join("script/install").read
  SCENARIO = JSON.parse(Rails.root.join("test/evidence/install-wizard.json").read)

  setup do
    @forgejo = YAML.safe_load_file(Rails.root.join(".forgejo/workflows/install.yml")).dig("jobs", "install-ubuntu")
    jobs = YAML.safe_load_file(Rails.root.join(".github/workflows/install.yml"))["jobs"]
    @github, @intel, @release, @windows = jobs.values_at("install-macos", "install-macos-intel", "release-linux", "install-windows")
  end

  test "Forgejo builds with the installer's own mise pins, verified by SHA-256" do
    build = step(@forgejo, "Build the release tarball from this commit")

    %w[MISE_VERSION MISE_SHA256_LINUX_ARM64 MISE_SHA256_LINUX_X64].each do |pin|
      assert_equal INSTALLER[/^#{pin}=(\S+)$/, 1], build.dig("env", pin), pin
    end
    assert_equal "false", build.dig("env", "MISE_RUBY_COMPILE")
    assert_includes build["run"], "sha256sum -c -"
    assert_includes build["run"], 'script/release build --platform "$platform" --out /opt/brain-dist'
    assert_includes build["run"], "script/release checksums /opt/brain-dist"
  end

  test "Forgejo removes the compilers and Node, then installs as a plain user from the built release" do
    names = @forgejo["steps"].map { it["name"] }
    purge = step(@forgejo, "Remove the compilers, and keep the actions' Node from the plain user")
    install = step(@forgejo, "Install as a plain user, with no compiler")

    assert_operator names.index(purge["name"]), :<, names.index(install["name"])
    assert_includes purge["run"], "apt-get purge"
    assert_includes purge["run"], "for tool in gcc cc g++ c++ make"
    assert_includes purge["run"], 'su brain -c "node --version"'
    assert_includes install["run"], "su brain -c"
    assert_includes install["run"], "BRAIN_INSTALL_NO_OPEN=1 BRAIN_RELEASE_URL=file:///opt/brain-dist"
    assert_includes install["run"], "sh script/install"
  end

  test "GitHub builds the macOS tarball with the release's mise and installs it with no compiler" do
    mise = @github["steps"].find { it["uses"].to_s.start_with?("jdx/mise-action@") }
    install = step(@github, "Install on a clean runner")

    assert_equal INSTALLER[/^MISE_VERSION=(\S+)$/, 1], mise.dig("with", "version")
    assert_equal "false", mise.dig("env", "MISE_RUBY_COMPILE")
    build = step(@github, "Build the release tarball from this commit")
    assert_includes build["run"], "script/release build --platform macos-arm64"
    assert_equal mise.dig("env", "MISE_DATA_DIR"), build.dig("env", "MISE_DATA_DIR")
    assert_match %r{\A\$\{\{ runner\.temp \}\}/brain-build-mise/}, build.dig("env", "MISE_DATA_DIR")
    assert build["run"].strip.end_with?('rm -rf "$RUNNER_TEMP/brain-build-mise"'), "the build's Ruby must be gone before the install"
    assert_equal "/nonexistent", install.dig("env", "CC")
    assert_equal "1", install.dig("env", "BRAIN_INSTALL_NO_OPEN")
    assert_includes install["run"], 'BRAIN_RELEASE_URL="file://$RUNNER_TEMP/brain-dist"'
    assert_includes install["run"], "env PATH=/usr/bin:/bin:/usr/sbin:/sbin"
    assert_operator install["run"].index('"command -v node"'), :<, install["run"].index("sh script/install")
  end

  test "GitHub builds Intel's Ruby and tarball, and installs them twice with no compiler and none of the build's Ruby" do
    build = step(@intel, "Build the Ruby and the release tarball from this commit")
    install = step(@intel, "Install on a clean runner, then again")

    assert_equal "macos-15-intel", @intel["runs-on"]
    assert_equal "14.0", build.dig("env", "MACOSX_DEPLOYMENT_TARGET")
    assert_match(%r{script/release-ruby "\$RUNNER_TEMP/brain-dist".*script/release build --platform macos-x86_64 .*script/release checksums}m, build["run"])
    assert build["run"].strip.end_with?('rm -rf "$RUNNER_TEMP/brain-build-ruby"'), "the build's Ruby must be gone before the install"
    assert_equal [ "/nonexistent", "/nonexistent", "1" ], install["env"].values_at("CC", "CXX", "BRAIN_INSTALL_NO_OPEN")
    assert_match(%r{for _ in 1 2; do\n +env PATH=/usr/bin:/bin:/usr/sbin:/sbin BRAIN_RELEASE_URL="file://\$RUNNER_TEMP/brain-dist" sh script/install\n}, install["run"])
    assert_includes install["run"], "/brain-app/ruby/"
    assert_no_match(/brain\.log|install-\*|set -x/, @intel["steps"].map { it["run"] }.join("\n"), "the mirror's logs are public")
    assert_empty @intel["steps"].select { it.key?("continue-on-error") }
  end

  test "Windows installs in a WSL2 Ubuntu of its own, from a release built elsewhere, never on WSL 1" do
    ubuntu = step(@windows, "A clean Ubuntu under WSL2, with a plain user")["run"]

    assert_equal "windows-2025", @windows["runs-on"]
    assert_equal "release-linux", @windows["needs"]
    assert_equal "ubuntu-22.04", @release["runs-on"], "glibc 2.35 is the baseline, as in release.yml"
    assert_includes step(@release, "Build the release tarball from this commit")["run"], "script/release build --platform linux-x86_64"
    mise = @release["steps"].find { it["uses"].to_s.start_with?("jdx/mise-action@") }
    assert_equal INSTALLER[/^MISE_VERSION=(\S+)$/, 1], mise.dig("with", "version")
    assert_includes ubuntu, "wsl --install $env:DISTRO --no-launch --web-download --version 2"
    assert_includes ubuntu, "--set-default-user brain"
    assert_includes step(@windows, "No compiler and no Node in it")["run"], '"gcc", "cc", "g++", "c++", "make", "node"'
    assert_includes step(@windows, "Install as a plain user, with no compiler")["run"], "BRAIN_INSTALL_NO_OPEN=1 BRAIN_RELEASE_URL=file:///home/brain/check/brain-dist sh script/install"
    names = @windows["steps"].map { it["name"] }
    assert_operator names.index("Keep the checkout's line ends as they are, for Linux's shell"), :<, names.index("Checkout code")
  end

  # PowerShell goes on after a program that failed, and a step ends with its last one's result.
  test "no Windows step hides a command that failed" do
    @windows["steps"].select { it["run"].to_s.lines.count { |line| line.strip.start_with?("wsl ") } > 1 }.each do |step|
      assert step["run"].start_with?("$PSNativeCommandUseErrorActionPreference = $true\n"), step["name"]
    end
  end

  test "the browser comes after the first install, then takes the installer's own link, on the three platforms" do
    { @forgejo => "Install as a plain user, with no compiler", @github => "Install on a clean runner",
      @windows => "Install as a plain user, with no compiler" }.each do |job, install|
      order = [ install, "The browser, after the install", "Install again, and go through the setup by the link the installer gives",
        "An extension, from the installed command to the records it leaves", "The logs, checked before they are kept", "Keep the log, the pictures and the video" ]
      again = step(job, order[2])["run"]

      assert_equal order, job["steps"].map { it["name"] }.last(order.size)
      assert_includes step(job, order[1])["run"], "script/evidence/install-wizard tools"
      assert_includes again, "script/evidence/install-wizard run"
      assert_includes again, "BRAIN_RELEASE_URL="
      assert_not_includes again, "BRAIN_INSTALL_NO_OPEN", "the installer has to open the browser here"
      assert_match(/script\/evidence\/install-wizard extension"?$/, step(job, order[3])["run"].strip)
      assert_match(/install -y -q --no-install-recommends libatomic1\n.*install-wizard tools/, step(job, order[1])["run"], "Linux's pinned Node does not start without it") unless job == @github
      job["steps"][0...-order.size].each { |step| assert_no_match(/evidence\/(install-wizard|setup|capture) |playwright/, step["run"].to_s, step["name"]) }
    end
  end

  test "the container gets what a desktop has to know an address by, before the install that registers it" do
    assert_match(/^ *apt-get install .*\bxdg-utils\b/, step(@forgejo, "The browser, after the install")["run"])
  end

  # The mirror's logs and artifacts are public: what is uploaded is the folder that `logs` checked, and nothing else.
  test "each job keeps the checked folder alone, whatever became of the run" do
    { @forgejo => "tmp/install-evidence", @github => "tmp/install-evidence", @windows => "install-evidence" }.each do |job, folder|
      logs, upload = job["steps"].last(2)

      assert_equal %w[always() always()], [ logs["if"], upload["if"] ]
      assert_includes logs["run"], "script/evidence/install-wizard logs"
      assert_equal folder, upload.dig("with", "path")
      assert_equal "error", upload.dig("with", "if-no-files-found")
      assert_no_match(/brain\.log|install-\*|launch-code|set -x/, job["steps"].map { it["run"] }.join("\n"), "a log is printed only by `install-wizard logs`")
      assert_empty job["steps"].select { it.key?("continue-on-error") }
    end
  end

  test "the setup opens by the launcher's link, once, and reaches every step" do
    steps = SCENARIO["steps"]
    reached = steps.flat_map { [ it["sign_in"], it["expect_url"], it["goto"] ] }.compact

    assert_equal({ "sign_in" => "/configuracao/inicio" }, steps.first)
    assert_equal 1, steps.count { it.key?("sign_in") }
    assert_equal [ 1, 1, true ], [ SCENARIO["viewports"].size, SCENARIO["themes"].size, SCENARIO["video"] ], "the link works once"
    assert_not_includes steps.to_json, "/dev/session"
    assert_empty Setup::CORE.map(&:path) - reached
  end

  # P7-07b: the owner's acts are the browser's, on the pages, and the extension they name is the one the installed command made.
  test "an extension goes in and out by the owner's pages, from the one folder, and each scenario reaches Windows" do
    names = %w[install-extension-preview install-extension install-extension-restarted]
    before, after = names.last(2).map { |name| JSON.parse(Rails.root.join("test/evidence/#{name}.json").read)["steps"] }
    clicked = ->(steps) { steps.filter_map { it["click"]&.[](/\[data-command=(\S+)\]\z/, 1) } }

    assert_equal %w[demo-open offer-read store-confirm package-create extension-remove-open extension-remove offer-read store-confirm], clicked.(before)
    assert_equal %w[package-create extension-remove-open extension-remove offer-read], clicked.(after)

    # What shows that the record came back: it is read after the extension is in again, and after Brain started again before anything is
    # written; and the offer counts what is kept, each time.
    record = before.find { it["fill"].to_s.start_with?("[data-package-form]") }["value"]
    again = before.drop(before.rindex { it["click"] == "#extension-offer [data-command=store-confirm]" })
    assert_equal [ record ], again.filter_map { it["expect_text"] }
    assert_equal [ { "sign_in" => "/" }, { "goto" => "/forno_demo" }, { "expect_text" => record } ], after.first(3).map { it.except("timeout") }
    counted = ->(steps) { steps.drop(steps.rindex { it["click"].to_s.end_with?("[data-command=offer-read]") }).filter_map { it["wait_for"]&.[](/\A\[data-records-kept=same\]\[data-records-count='(\d)'\]\z/, 1) } }
    assert_equal [ %w[1], %w[2] ], [ counted.(before), counted.(after) ]

    assert_equal [ "/tmp/forno-demo/forno_demo" ], (before + after).filter_map { it["value"] if it["fill"] == "#extension-source" }.uniq

    copied = step(@windows, "A clean Ubuntu under WSL2, with a plain user")["run"].scan(%r{test/evidence/(\S+)\.json})
    assert_equal [ "install-wizard", *names ].sort, copied.flatten.sort
    assert_equal copied.flatten.sort, Rails.root.glob("test/evidence/install-*.json").map { it.basename(".json").to_s }.sort
    runner = Rails.root.join("script/evidence/install-wizard").read
    assert_no_match(/extensions (install|remove)|store-confirm|settings_extension/, runner, "a command never stands in for his press")
  end

  # What `wsl -e` starts has no login's PATH, and useradd is in /usr/sbin (the first run on GitHub, 2026-12-29).
  test "gives root's commands on Windows a PATH with root's programs" do
    lines = @windows["steps"].flat_map { it["run"].to_s.lines.grep(/--user root/) }

    assert_operator lines.size, :>=, 4
    lines.each { assert_match(/ -e env \$env:ROOT_PATH /, it) }
    assert_equal "PATH", @windows.dig("env", "ROOT_PATH").split("=").first
    assert_includes @windows.dig("env", "ROOT_PATH").delete_prefix("PATH=").split(":"), "/usr/sbin"
  end

  # Forgejo's runs on the PR alone: `main` is what the PR proved.
  test "each runs when the installer, the release script or what an install is made of changes, not for a page's words" do
    { ".forgejo/workflows/install.yml" => %w[pull_request], ".github/workflows/install.yml" => %w[push schedule workflow_dispatch] }.each do |path, events|
      doc = YAML.safe_load_file(Rails.root.join(path))
      triggers = doc[true] || doc["on"]
      paths = triggers.dig(events.first, "paths")

      assert_equal events, triggers.keys, path
      assert_equal [ "config/**", "!config/locales/**", "config/locales/pt-BR/setup*.yml" ], paths.grep(/config/), "the last pattern that matches decides"

      %w[script/install script/release lib/brain/** lib/tasks/install.rake config/** app/controllers/setup/** app/views/setup/**
         script/evidence/** test/evidence/install-*.json bin/brain* app/models/demo.rb
         Gemfile Gemfile.lock .ruby-version mise.toml].each { assert_includes paths, it, path }
      assert_equal events.include?("schedule"), paths.include?("script/release-ruby"), "Intel's Ruby is built on GitHub alone"
    end
  end

  private
    def step(job, name)
      job["steps"].find { it["name"] == name } or flunk "no step named #{name}"
    end
end
