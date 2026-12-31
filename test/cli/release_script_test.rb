require "test_helper"
require "support/signing_keys"
require "open3"
require "stringio"
require "tmpdir"
require "zlib"
require "rubygems/package"

load Rails.root.join("script/release").to_s

# script/release tags a version on Forgejo once `main` is green, and builds, checksums and measures the per-platform
# release tarballs (P8-01, ADR-0008). No real network: WebMock stands in for Forgejo's and GitHub's APIs, a fake git
# runner for the remotes, and an injected clock for the wait on the mirror.
class ReleaseScriptTest < ActiveSupport::TestCase
  include SigningKeys

  FORGEJO = "http://forgejo.test/api/v1"
  REPO = "apps/brain"
  TOKEN = "fj_secret_token_value" # secret-scan: allow
  SHA = "a" * 40
  VERSION = Brain::Constants::VERSION
  ENV_VARS = { "FORGEJO_API_URL" => FORGEJO, "FORGEJO_TOKEN" => TOKEN, "FORGEJO_REPOSITORY" => REPO }.freeze

  # Answers the git commands script/release runs, from canned remote state, and records them.
  class FakeGit
    attr_reader :calls

    def initialize(main: SHA, forgejo_tag: "", github_tags: [ "" ])
      @main = main
      @forgejo_tag = forgejo_tag
      @github_tags = github_tags.dup
      @calls = []
    end

    def call(*args)
      @calls << args
      case args
      in [ "fetch", * ] then ""
      in [ "rev-parse", * ] then "#{@main}\n"
      in [ "ls-remote", "--tags", "origin", _ ] then @forgejo_tag
      in [ "ls-remote", "--tags", Release::MIRROR_GIT, _ ] then @github_tags.size > 1 ? @github_tags.shift : @github_tags.first
      in [ "tag", * ] | [ "push", * ] then ""
      end
    end

    def tagged? = calls.any? { |c| c.first == "push" }
  end

  setup do
    @out = StringIO.new
    @err = StringIO.new
    stub_forgejo_status("success")
    stub_github_runs("ci-macos.yml", [ workflow_run("success") ])
    stub_github_runs("install.yml", [ workflow_run("success") ])
    stub_main_installs([ workflow_run("success") ])
  end

  teardown { Array(@trees).each { FileUtils.remove_entry(it) } }

  test "accepts only 3.MINOR.PATCH in ASCII digits, refused in one line before touching a remote" do
    %w[3.0.0 3.12.4 3.0.10].each { |v| assert_nil Release.version_error(v, constant: v), v }

    [ "3.0", "v3.0.0", "2.1.0", "4.0.0", "3.01.0", "3.0.0-rc1", "3.0.0\n", " 3.0.0", "", "３.0.0", "3.\u0660.0",
      "3.0.0\u2028", "3.0.0\u2029", "3.0.0\u0085", [ 3, 0, 0, 1 ].join(".") ].each do |bad|
      git = FakeGit.new

      assert_equal 1, call_release([ bad ], git:), bad.inspect
      assert_empty git.calls, "#{bad.inspect} reached git"
      assert_equal 1, @err.string.lines.size, @err.string
      assert_match(/is not a version: it must be 3\.MINOR\.PATCH/, @err.string)
      @err.truncate(0)
      @err.rewind
    end
  end

  test "refuses a version that differs from Brain::Constants::VERSION" do
    other = VERSION.sub(/\d+\z/) { (it.to_i + 1).to_s }
    git = FakeGit.new

    assert_equal 1, call_release([ other ], git:)
    assert_match(/#{Regexp.escape(other)} differs from Brain::Constants::VERSION \(#{Regexp.escape(VERSION)}\)/, @err.string)
    assert_empty git.calls
  end

  test "reads the version constant from lib/brain/constants.rb without loading the app" do
    assert_equal Brain::Constants::VERSION, Release.constant_version(Rails.root.to_s)
  end

  test "refuses a tag that already exists on Forgejo or on GitHub" do
    git = FakeGit.new(forgejo_tag: "#{'b' * 40}\trefs/tags/v#{VERSION}\n")
    assert_equal 1, call_release([ VERSION ], git:)
    assert_match(/v#{Regexp.escape(VERSION)} already exists on Forgejo/, @err.string)
    refute git.tagged?

    @err = StringIO.new
    git = FakeGit.new(github_tags: [ "#{'b' * 40}\trefs/tags/v#{VERSION}\n" ])
    assert_equal 1, call_release([ VERSION ], git:)
    assert_match(/v#{Regexp.escape(VERSION)} already exists on GitHub/, @err.string)
    refute git.tagged?
  end

  test "refuses while main is not green on Forgejo" do
    %w[pending failure error].each do |state|
      stub_forgejo_status(state)
      git = FakeGit.new
      @err = StringIO.new

      assert_equal 1, call_release([ VERSION ], git:), state
      assert_match(/main \(aaaaaaa\) is not green on Forgejo: its combined status is #{state}/, @err.string)
      refute git.tagged?
    end
  end

  test "refuses while GitHub's CI macOS or Install is red, or CI macOS has not finished on main's SHA" do
    { "ci-macos.yml" => "CI macOS", "install.yml" => "Install" }.each do |file, name|
      stub_github_runs(file, [ workflow_run("failure") ])
      git = FakeGit.new
      @err = StringIO.new

      assert_equal 1, call_release([ VERSION ], git:), file
      assert_match(/#{name} on GitHub is failure for aaaaaaa/, @err.string)
      refute git.tagged?
      stub_github_runs(file, [ workflow_run("success") ])
    end

    stub_github_runs("ci-macos.yml", [ workflow_run(nil, status: "in_progress") ])
    @err = StringIO.new
    assert_equal 1, call_release([ VERSION ], git: FakeGit.new)
    assert_match(/CI macOS on GitHub has not finished for aaaaaaa/, @err.string)

    stub_github_runs("ci-macos.yml", [])
    @err = StringIO.new
    assert_equal 1, call_release([ VERSION ], git: FakeGit.new)
    assert_match(/CI macOS on GitHub has not run for aaaaaaa/, @err.string)
  end

  test "judges Install by main's last completed run when it did not run on that SHA" do
    stub_github_runs("install.yml", [])
    stub_request(:get, "#{Release::GITHUB_API}/repos/#{Release::MIRROR}/actions/workflows/install.yml/runs")
      .with(query: { "branch" => "main", "status" => "completed", "per_page" => "1" })
      .to_return(json({ "workflow_runs" => [ workflow_run("failure") ] }))

    assert_equal 1, call_release([ VERSION ], git: FakeGit.new)
    assert_match(/Install on GitHub is failure for main's last run/, @err.string)
  end

  test "refuses while any Install run of main is still going, green as its own SHA's may be" do
    %w[queued in_progress].each do |status|
      stub_main_installs([ workflow_run("success"), workflow_run(nil, status:).merge("head_sha" => "b" * 40), workflow_run("success") ])
      git = FakeGit.new
      @err = StringIO.new

      assert_equal 1, call_release([ VERSION ], git:), status
      assert_match(/Install on GitHub is still running for main \(bbbbbbb\): wait for it/, @err.string)
      refute git.tagged?
    end
  end

  test "tags main's green SHA on Forgejo and waits until the mirror shows the tag" do
    git = FakeGit.new(github_tags: [ "", "", "", "#{'c' * 40}\trefs/tags/v#{VERSION}\n#{SHA}\trefs/tags/v#{VERSION}^{}\n" ])
    slept = []

    assert_equal 0, call_release([ VERSION ], git:, clock: clock(0, 0, 15, 30, 45), sleeper: ->(s) { slept << s })

    assert_includes git.calls, [ "tag", "--no-sign", "v#{VERSION}", SHA ]
    assert_includes git.calls, [ "push", "origin", "refs/tags/v#{VERSION}" ]
    assert_equal [ Release::WAIT_INTERVAL ] * 2, slept
    assert_match(/v#{Regexp.escape(VERSION)} is on GitHub/, @out.string)
  end

  # The deployer mirrors a tag that is a name for a commit, and no other: an annotated one stopped the first release on its way.
  test "makes a tag that is the commit itself, whatever his git is told to sign" do
    Dir.mktmpdir do |dir|
      run = ->(*arguments) { Open3.capture2e("git", "-C", dir, "-c", "user.name=Forno", "-c", "user.email=forno@example.com", "-c", "commit.gpgsign=false", "-c", "tag.gpgSign=true", *arguments).first.strip }
      run.("init", "--quiet")
      run.("commit", "--quiet", "--allow-empty", "--message", "Forno")
      git = FakeGit.new(github_tags: [ "", "#{SHA}\trefs/tags/v#{VERSION}\n" ])
      assert_equal 0, call_release([ VERSION ], git:)

      made = git.calls.find { it.first == "tag" }
      assert_empty run.(*made.map { it == SHA ? "HEAD" : it })
      assert_equal "commit", run.("cat-file", "-t", "refs/tags/v#{VERSION}")
    end
  end

  test "stops waiting after the timeout with the line that retries the wait" do
    git = FakeGit.new(github_tags: [ "" ])

    assert_equal 1, call_release([ VERSION ], git:, clock: clock(0, 0, 300, 600, Release::WAIT_TIMEOUT + 1), sleeper: ->(_) { })

    assert git.tagged?
    assert_match(/the mirror has not shown v#{Regexp.escape(VERSION)} after 15 min/, @err.string)
    assert_includes @err.string, "script/release wait #{VERSION}"
  end

  test "wait resumes on a tag already pushed to Forgejo" do
    git = FakeGit.new(forgejo_tag: "#{'c' * 40}\trefs/tags/v#{VERSION}\n#{SHA}\trefs/tags/v#{VERSION}^{}\n",
                      github_tags: [ "#{SHA}\trefs/tags/v#{VERSION}\n" ])

    assert_equal 0, call_release([ "wait", VERSION ], git:)
    refute git.tagged?
    assert_match(/is on GitHub/, @out.string)
  end

  test "never echoes the Forgejo token, even when Forgejo refuses it" do
    stub_request(:get, "#{FORGEJO}/repos/#{REPO}/commits/#{SHA}/status")
      .to_return(status: 401, body: "{\"message\":\"token #{TOKEN} is invalid\"}")

    assert_equal 1, call_release([ VERSION ], git: FakeGit.new)
    assert_requested(:get, "#{FORGEJO}/repos/#{REPO}/commits/#{SHA}/status", headers: { "Authorization" => "token #{TOKEN}" })
    assert_match(/answered HTTP 401/, @err.string)
    refute_includes @out.string + @err.string, TOKEN
  end

  test "names the missing environment variable, never its value" do
    assert_equal 1, call_release([ VERSION ], env: ENV_VARS.except("FORGEJO_TOKEN"), git: FakeGit.new)
    assert_match(/FORGEJO_TOKEN is not set/, @err.string)
  end

  test "packages the app, the bundle and the precompiled assets, and nothing of the repository's own" do
    included = %w[
      app/models/task.rb bin/rails bin/brain config/routes.rb config/environments/production.rb config/puma.rb
      db/schema.rb db/migrate/20261201000000_create_tasks.rb lib/brain/constants.rb public/assets/application-abc123.css
      public/404.html extensions/hindsight/lib/hindsight/engine.rb vendor/bundle/ruby/4.0.0/gems/puma-8.1.4/lib/puma.rb
      vendor/bundle/ruby/4.0.0/specifications/puma-8.1.4.gemspec .bundle/config Gemfile Gemfile.lock Rakefile config.ru
      mise.toml .ruby-version LICENSE CHANGELOG.md config/release_signing_key.pem config/release_signing_passages.txt
    ]
    excluded = %w[
      test/models/task_test.rb docs/spec/08-install-and-operations.md .git/HEAD .gitignore app/assets/builds/.gitkeep
      .github/workflows/release.yml .forgejo/workflows/ci.yml script/evidence/capture script/release script/install
      storage/development.sqlite3 tmp/cache/bootsnap/x log/production.log config/master.key config/production.key
      config/credentials.yml.enc .env .env.local config/.env.production extensions/hindsight/test/engine_test.rb
      vendor/bundle/ruby/4.0.0/cache/puma-8.1.4.gem vendor/daisyui/daisyui.mjs README.md
      vendor/bundle/ruby/4.0.0/extensions/arm64-darwin-25/4.0.0/puma-8.1.4/gem_make.out
      vendor/bundle/ruby/4.0.0/extensions/arm64-darwin-25/4.0.0/puma-8.1.4/mkmf.log
      vendor/bundle/ruby/4.0.0/gems/nio4r-2.7.5/ext/nio4r/mkmf.log
    ]

    assert_empty included.reject { Release.packaged?(it) }, "left out of the tarball"
    assert_empty excluded.select { Release.packaged?(it) }, "shipped in the tarball"
    assert_empty Rails.root.glob("samples/**/*").map { it.relative_path_from(Rails.root).to_s }.select { Release.packaged?(it) }, "a sample is for the demo of a checkout alone (Q-53)"
  end

  test "the audit refuses a staged tree that holds a file the tarball must never carry" do
    Dir.mktmpdir do |stage|
      write(stage, "app/models/task.rb")
      write(stage, "vendor/bundle/ruby/4.0.0/gems/puma-8.1.4/lib/puma.rb")
      assert_nil Release.audit(stage)

      write(stage, "config/master.key")
      error = assert_raises(Release::Error) { Release.audit(stage) }
      assert_includes error.message, "config/master.key"
    end
  end

  test "keeps Tailwind's source scan out of the staged bundle, after the repository's own ignores" do
    Dir.mktmpdir do |stage|
      File.write(File.join(stage, ".gitignore"), "/public/assets")

      Release.send(:ignore_bundle, stage)

      assert_equal "/public/assets\n/vendor/bundle\n", File.read(File.join(stage, ".gitignore"))
    end
  end

  test "names the four platforms' artifacts and refuses any other platform" do
    assert_equal %w[brain-3.0.0-macos-arm64.tar.gz brain-3.0.0-macos-x86_64.tar.gz brain-3.0.0-linux-x86_64.tar.gz brain-3.0.0-linux-arm64.tar.gz],
      Release::PLATFORMS.map { Release.artifact_name("3.0.0", it) }

    %w[macos-ppc64 windows-x86_64 linux-riscv64 MACOS-ARM64].each do |platform|
      assert_raises(Release::Error) { Release.artifact_name("3.0.0", platform) }
      Dir.mktmpdir do |out|
        assert_equal 1, call_release([ "build", "--platform", platform, "--out", out ])
        assert_match(/unknown platform #{platform}: one of macos-arm64, macos-x86_64, linux-x86_64, linux-arm64/, @err.string)
        assert_empty Dir.children(out)
      end
      @err = StringIO.new
    end
  end

  test "builds only on a machine of the platform it builds, and only the tag's version" do
    assert_equal "macos-arm64", Release.host_platform("darwin25", "arm64")
    assert_equal "macos-x86_64", Release.host_platform("darwin24", "x86_64")
    assert_equal "linux-x86_64", Release.host_platform("linux-gnu", "x86_64")
    assert_equal "linux-arm64", Release.host_platform("linux-gnu", "aarch64")
    assert_nil Release.host_platform("mingw32", "x86_64")

    Dir.mktmpdir do |out|
      error = assert_raises(Release::Error) { Release.build(platform: "linux-arm64", out:, host: "macos-arm64") }
      assert_match(/this machine is macos-arm64: build linux-arm64 on a linux-arm64 machine/, error.message)

      error = assert_raises(Release::Error) { Release.build(platform: "macos-arm64", out:, host: "macos-arm64", tag: "v9.9.9") }
      assert_match(/tag v9\.9\.9 does not match Brain::Constants::VERSION/, error.message)
      assert_empty Dir.children(out)
    end
  end

  test "writes a SHA256SUMS that shasum -a 256 -c accepts, and that fails on a tampered file" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "brain-3.0.0-macos-arm64.tar.gz"), "mac")
      File.write(File.join(dir, "brain-3.0.0-linux-arm64.tar.gz"), "linux")

      Release.write_checksums(dir)

      sums = File.read(File.join(dir, "SHA256SUMS"))
      assert_equal 2, sums.lines.size
      assert_match(/\A\h{64}  brain-3\.0\.0-linux-arm64\.tar\.gz\n/, sums)
      assert verify_checksums(dir), "the checksum tool rejected SHA256SUMS"

      File.write(File.join(dir, "brain-3.0.0-linux-arm64.tar.gz"), "tampered")
      refute verify_checksums(dir), "a tampered file passed"
    end
  end

  test "signs SHA256SUMS with an Ed25519 key, a signature the app's package check accepts, and refuses what it cannot sign with" do
    Dir.mktmpdir do |dir|
      key = OpenSSL::PKey.generate_key("ED25519")
      key_file = File.join(dir, "release.pem")
      File.write(key_file, key.private_to_pem)
      File.write(File.join(dir, "brain-3.0.0-linux-arm64.tar.gz"), "linux")
      assert_raises(Release::Error, "signing a list that is not written") { Release.sign(dir, key_file) }
      Release.write_checksums(dir)

      root = tree_with(key)

      Release.sign(dir, key_file, root:)

      Brain::Updater::Package.signature!(File.binread(File.join(dir, "SHA256SUMS")), File.read(File.join(dir, "SHA256SUMS.sig")), key.public_to_pem)
      assert_raises(Release::Error) { Release.sign(dir, nil, root:) }
      File.write(key_file, "not a key")
      assert_raises(Release::Error) { Release.sign(dir, key_file, root:) }
      File.write(key_file, OpenSSL::PKey.generate_key("ED25519").public_to_pem)
      assert_raises(Release::Error) { Release.sign(dir, key_file, root:) }
    end
  end

  # P8-21: the key of a release changes only by papers that every Brain already out can follow.
  test "signs with a new key only when the tree's papers lead there from the key of every version already out" do
    first, second, third = Array.new(3) { new_key }
    root = tree_with(first, tag: "v3.0.0")
    tree_with(second, papers: papers_through(first, second), root:, tag: "v3.1.0")

    assert_equal %w[v3.0.0 v3.1.0], sign_in(tree_with(third, papers: papers_through(first, second, third), root:), third)
    assert_equal %w[v3.0.0 v3.1.0], sign_in(tree_with(second, papers: papers_through(first, second), root:), second)

    { "no papers" => [ second, "", "a Brain at v3.0.0 would refuse this release" ],
      "papers that forget the first version" => [ third, papers_through(second, third), "a Brain at v3.0.0" ],
      "papers that are not the ones v3.1.0 has" => [ third, papers_through(first, third), "a Brain at v3.1.0" ],
      "papers that lead every key there, by another way than v3.1.0's" => [ third, papers_through(first, new_key, second, third), "do not go on from this Brain's own" ],
      "papers that end at another key" => [ third, papers_through(first, second), "do not end at" ],
      "back to a key that was left" => [ first, papers_through(first, second) + paper(second, first), "goes back to a key" ],
      "one byte more" => [ second, "#{papers_through(first, second)} ", "is not written as one" ] }.each do |what, (key, papers, words)|
      error = assert_raises(Release::Error, what) { sign_in(tree_with(key, papers:, root:), key) }
      assert_includes error.message, words, what
    end
  end

  test "asks nothing of a version that shipped no key, nor of a tag that is no version, and refuses where there is no history to ask" do
    old, key = new_key, new_key
    root = tree_with(nil, tag: "v3.0.0")
    tree_with(old, root:, tag: "v3.1.0-rc1")
    assert_empty sign_in(tree_with(key, root:), key)

    FileUtils.rm_rf(File.join(root, ".git"))
    assert_raises(Release::Error) { sign_in(root, key) }
  end

  # After a key that was lost or stolen: the versions before the new line of keys install again.
  test "asks nothing of the versions from before the line of keys in use" do
    root = tree_with(new_key, tag: "v3.0.0")
    tree_with(key = new_key, root:, tag: "v3.1.0")

    assert_raises(Release::Error) { sign_in(root, key) }
    stub_const(Passages, :KEYS_SINCE, "3.1.0") { assert_equal %w[v3.1.0], sign_in(root, key) }
  end

  # What signs the list signs the papers: whoever could write the list would otherwise have a paper to a key of their own.
  test "signs nothing that is not a list of checksums, a paper least of all" do
    key = new_key
    statement = papers_through(key, new_key).lines.first(3).join
    [ statement, "", "\n", "#{"0" * 64}  a.tar.gz\n#{statement}", "#{"0" * 64}  a.tar.gz", "#{"0" * 64}  ../a\n", "#{"0" * 64} a.tar.gz\n" ].each do |list|
      assert_match(/SHA256SUMS holds something/, assert_raises(Release::Error, list) { sign_in(tree_with(key), key, list:) }.message)
    end
  end

  test "records each platform's compressed and unpacked size as SIZES.json and a Markdown table" do
    Dir.mktmpdir do |dir|
      tarball(dir, "brain-3.0.0-linux-arm64.tar.gz", "brain-3.0.0-linux-arm64/app/a.rb" => "x" * 1_500_000, "brain-3.0.0-linux-arm64/b" => "y" * 500_000)
      tarball(dir, "brain-3.0.0-macos-arm64.tar.gz", "brain-3.0.0-macos-arm64/app/a.rb" => "z" * 250_000)

      table = Release.write_sizes(dir)

      sizes = JSON.parse(File.read(File.join(dir, "SIZES.json")))
      assert_equal "3.0.0", sizes["version"]
      assert_equal %w[macos-arm64 linux-arm64], sizes["artifacts"].map { it["platform"] }
      linux = sizes["artifacts"].last
      assert_equal "brain-3.0.0-linux-arm64.tar.gz", linux["name"]
      assert_equal File.size(File.join(dir, linux["name"])), linux["compressed_bytes"]
      assert_equal 2_000_000, linux["unpacked_bytes"]
      assert_equal Brain::Launcher::ServiceFiles.fingerprints, sizes["service_files"], "an installed Brain compares its own with these (spec/08 §5)"

      assert_includes table, "| Platform | Artifact | Compressed | Unpacked |"
      assert_includes table, "| linux-arm64 | `brain-3.0.0-linux-arm64.tar.gz` |"
      assert_includes table, "| 2.0 MB |"
    end
  end

  # The runner has Homebrew, so its smoke starts a tarball that no other Mac would.
  test "refuses a compiled file that loads a library outside macOS's own, or needs a newer macOS" do
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "gems/puma"))
      File.binwrite(File.join(dir, "gems/puma/puma_http11.bundle"), "\xCF\xFA\xED\xFE rest")
      File.symlink("puma_http11.bundle", File.join(dir, "gems/puma/link.bundle"))
      File.write(File.join(dir, "gems/puma/puma.rb"), "ruby")

      system = load_commands("/usr/lib/libSystem.B.dylib", "/System/Library/Frameworks/Security.framework/Versions/A/Security")
      assert_equal 1, Release.check_links(dir, target: "14.0", otool: ->(_) { system })

      { "/usr/local/opt/openssl@3/lib/libssl.3.dylib" => "LC_LOAD_DYLIB", "@rpath/libyaml.dylib" => "LC_LOAD_DYLIB",
        "/usr/local/lib/libgmp.10.dylib" => "LC_LOAD_WEAK_DYLIB", "/usr/local/lib/libffi.8.dylib" => "LC_REEXPORT_DYLIB" }.each do |library, command|
        error = assert_raises(Release::Error, "#{command} #{library}") { Release.check_links(dir, target: "14.0", otool: ->(_) { load_commands(library, command:) }) }
        assert_includes error.message, "gems/puma/puma_http11.bundle loads #{library}"
      end
      error = assert_raises(Release::Error) { Release.check_links(dir, target: "14.0", otool: ->(_) { load_commands("/usr/lib/libz.1.dylib", oldest: "15.0") }) }
      assert_includes error.message, "gems/puma/puma_http11.bundle needs macOS 15.0"
      assert_raises(Release::Error, "an older file's command") { Release.check_links(dir, target: "14.0", otool: ->(_) { "Load command 1\n      cmd LC_VERSION_MIN_MACOSX\n  version 14.1\n      sdk 15.0\n" }) }
    end
  end

  test "every Mac's build checks what its compiled files load, on the tree it packs, and no Linux one does" do
    Release::PLATFORMS.each do |platform|
      steps = []
      release = Release.dup
      %i[copy_tree ignore_bundle bundle precompile prune audit check_links sh].each { |step| release.define_singleton_method(step) { |*, **| steps << step } }

      Dir.mktmpdir { release.build(platform:, out: it, host: platform) }

      assert_equal [ :audit, (:check_links if platform.start_with?("macos-")), :sh ].compact, steps.drop_while { it != :audit }, platform
    end
  end

  test "refuses a folder with no compiled file, where the check would prove nothing" do
    Dir.mktmpdir do |dir|
      assert_equal 1, call_release([ "links", dir ])
      assert_match(/holds no compiled file for macOS/, @err.string)
    end
  end

  test "builds Intel's Ruby on an Intel Mac alone, for a named macOS, and says so before it downloads anything" do
    script = Rails.root.join("script/release-ruby").to_s
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "uname"), %(#!/bin/sh\n[ "$1" = -m ] && echo "$FAKE_CPU" || echo "$FAKE_OS"\n))
      File.write(File.join(dir, "git"), "#!/bin/sh\ntouch '#{dir}/git-ran'\nexit 1\n")
      FileUtils.chmod(0o755, [ File.join(dir, "uname"), File.join(dir, "git") ])
      run = lambda do |os, cpu, target|
        Open3.capture2e({ "PATH" => "#{dir}:#{ENV["PATH"]}", "FAKE_OS" => os, "FAKE_CPU" => cpu, "MACOSX_DEPLOYMENT_TARGET" => target }, script, File.join(dir, "out"))
      end

      { [ "Darwin", "arm64", "14.0" ] => "an Intel Mac alone", [ "Linux", "x86_64", "14.0" ] => "an Intel Mac alone", [ "Darwin", "x86_64", nil ] => "MACOSX_DEPLOYMENT_TARGET is not set" }.each do |machine, words|
        said, status = run.call(*machine)
        assert_not status.success?, machine.inspect
        assert_includes said, words
      end
      assert_not File.exist?(File.join(dir, "git-ran"))
      run.call("Darwin", "x86_64", "14.0")
      assert File.exist?(File.join(dir, "git-ran")), "the stand-in was never reached, so nothing above was refused by the script"
    end
  end

  test "packs Intel's Ruby with the licence of each part, once it runs from another folder and loads only macOS's own" do
    Dir.mktmpdir do |dir|
      said, status = release_ruby(dir)

      assert status.success?, said
      archive = File.join(dir, "out", "ruby-#{RUBY_VERSION}-macos-x86_64.tar.gz")
      assert_equal [ archive ], Dir.glob(File.join(dir, "out", "*"))
      packed = Open3.capture2("tar", "-tzf", archive).first.lines(chomp: true).reject { it.end_with?("/") }
      assert_equal [ "bin/ruby", *INTEL_RUBY_LICENCES.map { |file| "share/licenses/#{file}" } ].map { "ruby-#{RUBY_VERSION}/#{it}" }.sort, packed.sort
    end
  end

  test "writes no Intel Ruby without a part's licence, or that fails from another folder, or that loads what macOS has not" do
    refusals = INTEL_RUBY_LICENCES.to_h { |file| [ { "FAKE_WITHOUT" => file }, "the source of #{File.dirname(file)} has no #{File.basename(file)}" ] }
    refusals[{ "FAKE_RUN" => "1" }] = "the Ruby built does not work from another folder."
    refusals[{ "FAKE_LINKS" => "1" }] = "links refused"
    refusals.each do |env, words|
      Dir.mktmpdir do |dir|
        said, status = release_ruby(dir, **env)

        assert_not status.success?, env.inspect
        assert_includes said, words
        assert_empty Dir.children(File.join(dir, "out")), env.inspect
      end
    end
  end

  private
    # A project's folder with these files in it, committed under `tag` when it has one; `root` is one made before, that goes on.
    def tree_with(key, papers: "", root: nil, tag: nil)
      unless root
        root = Dir.mktmpdir("release-tree-")
        (@trees ||= []) << root
        git(root, "init", "--quiet")
        FileUtils.mkdir_p(File.join(root, "config"))
      end
      { Release::PUBLIC_KEY => key&.public_to_pem, Passages::FILE => papers.presence }.each do |path, text|
        text ? File.binwrite(File.join(root, path), text) : FileUtils.rm_f(File.join(root, path))
      end
      if tag
        git(root, "add", "--all")
        git(root, "commit", "--quiet", "--allow-empty", "--no-verify", "--message", tag)
        git(root, "tag", "--annotate", "--message", tag, tag)
      end
      root
    end

    def git(root, *arguments)
      assert system("git", "-C", root, "-c", "user.name=Forno", "-c", "user.email=forno@example.com", "-c", "commit.gpgsign=false", "-c", "tag.gpgsign=false", *arguments), arguments.first
    end

    def sign_in(root, key, list: "#{"0" * 64}  brain-3.0.0-linux-arm64.tar.gz\n")
      Dir.mktmpdir do |dir|
        File.write(File.join(dir, "SHA256SUMS"), list)
        File.write(File.join(dir, "key.pem"), key.private_to_pem)
        Release.sign(dir, File.join(dir, "key.pem"), root:)
      ensure
        assert_equal $!.nil?, File.exist?(File.join(dir, "SHA256SUMS.sig"))
      end
    end

    # A part's folder in the archive's share/licenses/, and the file, named as its source names it.
    INTEL_RUBY_LICENCES = %w[ruby/COPYING ruby/BSDL ruby/LEGAL openssl/LICENSE.txt libffi/LICENSE zlib/LICENSE libyaml/License jdx-ruby/LICENSE.txt].freeze

    # script/release-ruby on a machine that says it is an Intel Mac, with a `git` that brings recipes which build nothing: they
    # leave the sources and the package where jdx/ruby's do, and a `ruby` that answers as FAKE_RUN and FAKE_LINKS say.
    def release_ruby(dir, **env)
      commit = Rails.root.join("script/release-ruby").read[/^RECIPES_COMMIT=(\h+)$/, 1]
      bin = File.join(dir, "bin").tap { FileUtils.mkdir_p(it) }
      File.write(File.join(bin, "uname"), %(#!/bin/sh\n[ "$1" = -m ] && echo x86_64 || echo Darwin\n))
      File.write(File.join(bin, "git"), <<~SH)
        #!/bin/sh
        case "$*" in
          init*) mkdir -p "$3/bin" && cp '#{dir}/package' "$3/bin/package" ;;
          *rev-parse*) echo #{commit} ;;
        esac
      SH
      File.write(File.join(dir, "package"), <<~SH)
        #!/bin/sh
        build=".build/$1-macos-no_yjit"
        for file in #{INTEL_RUBY_LICENCES.join(" ")}; do
          [ "$file" = "${FAKE_WITHOUT:-}" ] && continue
          case "$file" in jdx-ruby/*) to=. ;; *) to="$build/src/${file%/*}/${file%/*}-1.0" ;; esac
          mkdir -p "$to" && echo "the licence of $file" >"$to/${file##*/}"
        done
        mkdir -p "$build/package/ruby-$1/bin"
        cat >"$build/package/ruby-$1/bin/ruby" <<RUBY
        #!/bin/sh
        case "\\$*" in *"script/release links "*) echo "links refused"; exit ${FAKE_LINKS:-0} ;; *) exit ${FAKE_RUN:-0} ;; esac
        RUBY
        chmod 755 "$build/package/ruby-$1/bin/ruby"
      SH
      FileUtils.chmod(0o755, [ File.join(bin, "uname"), File.join(bin, "git"), File.join(dir, "package") ])
      Open3.capture2e({ "PATH" => "#{bin}:#{ENV["PATH"]}", "MACOSX_DEPLOYMENT_TARGET" => "14.0", **env }, Rails.root.join("script/release-ruby").to_s, File.join(dir, "out"))
    end

    # What `otool -l` prints of a file, cut to what the check reads.
    def load_commands(*libraries, oldest: "14.0", command: "LC_LOAD_DYLIB")
      loads = libraries.map { "      cmd #{command}\n  cmdsize 56\n         name #{it} (offset 24)\n" }
      loads.unshift("      cmd LC_ID_DYLIB\n  cmdsize 56\n         name /opt/built/here.dylib (offset 24)\n", "      cmd LC_BUILD_VERSION\n platform 1\n    minos #{oldest}\n      sdk 15.5\n")
      loads.each_with_index.map { |text, at| "Load command #{at}\n#{text}" }.join
    end

    def call_release(argv, env: ENV_VARS, git: FakeGit.new, clock: clock(0), sleeper: ->(_) { })
      Release.main(argv, env, out: @out, err: @err, git:, clock:, sleeper:)
    end

    def clock(*times)
      -> { times.size > 1 ? times.shift : times.first }
    end

    def stub_forgejo_status(state)
      stub_request(:get, "#{FORGEJO}/repos/#{REPO}/commits/#{SHA}/status").to_return(json({ "state" => state, "sha" => SHA }))
    end

    def stub_github_runs(file, runs)
      stub_request(:get, "#{Release::GITHUB_API}/repos/#{Release::MIRROR}/actions/workflows/#{file}/runs")
        .with(query: { "head_sha" => SHA, "per_page" => "1" })
        .to_return(json({ "workflow_runs" => runs }))
    end

    def stub_main_installs(runs)
      stub_request(:get, "#{Release::GITHUB_API}/repos/#{Release::MIRROR}/actions/workflows/install.yml/runs")
        .with(query: { "branch" => "main", "per_page" => "20" })
        .to_return(json({ "workflow_runs" => runs }))
    end

    def workflow_run(conclusion, status: "completed") = { "status" => status, "conclusion" => conclusion, "head_sha" => SHA }

    def json(body) = { status: 200, headers: { "Content-Type" => "application/json" }, body: JSON.generate(body) }

    def write(root, path)
      FileUtils.mkdir_p(File.dirname(File.join(root, path)))
      File.write(File.join(root, path), "x")
    end

    def verify_checksums(dir)
      tool = system("command -v shasum >/dev/null 2>&1", exception: false) ? %w[shasum -a 256 -c SHA256SUMS] : %w[sha256sum -c SHA256SUMS]
      _out, _err, status = Open3.capture3(*tool, chdir: dir)
      status.success?
    end

    def tarball(dir, name, files)
      File.open(File.join(dir, name), "wb") do |file|
        Zlib::GzipWriter.wrap(file) do |gz|
          Gem::Package::TarWriter.new(gz) do |tar|
            files.each { |path, body| tar.add_file_simple(path, 0o644, body.bytesize) { it.write(body) } }
          end
        end
      end
    end
end
