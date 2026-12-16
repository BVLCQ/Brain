require "test_helper"
require "yaml"

# The clean-install jobs (B-06, A-12; P8-02): each builds a release from the commit under test, so it never waits on a
# published release, then runs script/install from it with no compiler. Forgejo's runs on the PR; GitHub's runs after
# the merge, on macOS. Their shape is held here, like release.yml's.
class InstallWorkflowTest < ActiveSupport::TestCase
  INSTALLER = Rails.root.join("script/install").read

  setup do
    @forgejo = YAML.safe_load_file(Rails.root.join(".forgejo/workflows/install.yml")).dig("jobs", "install-ubuntu")
    @github = YAML.safe_load_file(Rails.root.join(".github/workflows/install.yml")).dig("jobs", "install-macos")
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

  test "Forgejo removes the compilers, then installs as a plain user from the built release, twice" do
    names = @forgejo["steps"].map { it["name"] }
    purge = step(@forgejo, "Remove the compilers")
    install = step(@forgejo, "Install as a plain user, with no compiler")
    again = step(@forgejo, "Install again, which checks and repairs")

    assert_operator names.index(purge["name"]), :<, names.index(install["name"])
    assert_includes purge["run"], "apt-get purge"
    assert_includes purge["run"], "for tool in gcc cc g++ c++ make"
    [ install, again ].each do |run|
      assert_includes run["run"], "su brain -c"
      assert_includes run["run"], "BRAIN_INSTALL_NO_OPEN=1 BRAIN_RELEASE_URL=file:///opt/brain-dist"
      assert_includes run["run"], "sh script/install"
    end
    assert_includes again["run"], 'test "$key" = "$(sha256sum /home/brain/data/master.key)"'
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
  end

  test "both run when the installer, the release script or what an install is made of changes" do
    [ ".forgejo/workflows/install.yml", ".github/workflows/install.yml" ].each do |path|
      doc = YAML.safe_load_file(Rails.root.join(path))
      paths = (doc[true] || doc["on"]).dig("push", "paths")

      %w[script/install script/release lib/brain/** lib/tasks/install.rake config/**].each { assert_includes paths, it, path }
    end
  end

  private
    def step(job, name)
      job["steps"].find { it["name"] == name } or flunk "no step named #{name}"
    end
end
