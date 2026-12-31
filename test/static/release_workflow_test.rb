require "test_helper"
require "open3"
require "yaml"

# The release workflow (P8-01, ADR-0008) is the repository's first job that may write: it publishes the tarballs the
# installer and the update check download. GitHub jobs never run on a PR here (A-12), so its shape is held statically.
class ReleaseWorkflowTest < ActiveSupport::TestCase
  PATH = Rails.root.join(".github/workflows/release.yml")
  RUNNERS = {
    "macos-arm64" => "macos-15",
    "macos-x86_64" => "macos-15-intel",
    "linux-x86_64" => "ubuntu-22.04",
    "linux-arm64" => "ubuntu-22.04-arm"
  }.freeze

  setup do
    @text = PATH.read
    @doc = YAML.safe_load(@text)
    @build = @doc.dig("jobs", "build")
    @assets = @doc.dig("jobs", "assets")
    @sign = @doc.dig("jobs", "sign")
    @publish = @doc.dig("jobs", "publish")
  end

  test "runs on a version tag and by hand, never on a branch or a PR" do
    on = @doc[true] || @doc["on"]

    assert_equal %w[push workflow_dispatch], on.keys
    assert_equal({ "tags" => [ "v*" ] }, on["push"])
    assert_equal %w[build assets sign publish], @doc["jobs"].keys
  end

  test "builds each platform on its own decided runner, the Mac for macOS 14 and the Linux ones on glibc 2.35" do
    entries = @build.dig("strategy", "matrix", "include")

    assert_equal RUNNERS, entries.to_h { [ it["platform"], it["runner"] ] }
    assert_equal "${{ matrix.runner }}", @build["runs-on"]
    assert_equal false, @build.dig("strategy", "fail-fast")
    assert_equal [ "14.0", "14.0", nil, nil ], entries.map { it["macosx-deployment-target"] }
    assert_equal "${{ matrix.macosx-deployment-target }}", step(@build, "Build the release tarball").dig("env", "MACOSX_DEPLOYMENT_TARGET")
  end

  test "takes Ruby from a pinned mise with a precompiled build forced, never from setup-ruby (the ABI rule)" do
    refute_includes @text, "ruby/setup-ruby"

    versions = [ @build, @assets ].map do |job|
      mise = job["steps"].find { it["uses"].to_s.start_with?("jdx/mise-action@") }
      assert mise, "a job sets up no mise"
      assert_equal "false", mise.dig("env", "MISE_RUBY_COMPILE")
      assert_equal false, mise.dig("with", "cache")
      assert_equal [ ("matrix.platform != 'macos-x86_64'" if job == @build) ], [ mise["if"] ], "an Intel Mac alone goes without mise"
      mise.dig("with", "version").to_s
    end
    assert_match(/\A\d{4}\.\d+\.\d+\z/, versions.first, "mise is not pinned to a release")
    assert_equal 1, versions.uniq.size, "the jobs pin different mise versions"
  end

  test "builds Intel's Ruby on its own runner, makes and smokes the tarball with that archive, and publishes it" do
    names = @build["steps"].map { it["name"] }
    ruby = step(@build, "Build the Ruby an Intel Mac installs, and use it from here on")

    assert_equal "matrix.platform == 'macos-x86_64'", ruby["if"]
    assert_equal "${{ matrix.macosx-deployment-target }}", ruby.dig("env", "MACOSX_DEPLOYMENT_TARGET")
    assert_match(%r{script/release-ruby dist\n.*tar -xzf dist/ruby-\*-macos-x86_64\.tar\.gz -C "\$RUNNER_TEMP/brain-ruby".*GITHUB_PATH}m, ruby["run"])
    assert_operator names.index(ruby["name"]), :<, names.index("Build the release tarball")
    uploads = @build["steps"].find { it["uses"].to_s.start_with?("actions/upload-artifact@") }.dig("with", "path").split
    assert_equal %w[dist/brain-*.tar.gz dist/ruby-*.tar.gz], uploads
    [ step(@assets, "Record the sizes"), step(@publish, "Verify the checksums") ].each do |counted|
      assert_includes counted["run"], %("$count" != "#{RUNNERS.size}")
      assert_includes counted["run"], "-name 'ruby-*-macos-x86_64.tar.gz'"
      assert_includes counted["run"], %("$rubies" != "1")
    end
    assert_includes step(@publish, "Upload the assets")["run"], "dist/ruby-*.tar.gz"
  end

  test "takes the recipes of Intel's Ruby by commit, and no Rust nor test gem from the network" do
    script = Rails.root.join("script/release-ruby").read

    assert_match(/^RECIPES_COMMIT=\h{40}$/, script)
    assert_match(/rev-parse HEAD\)" = "\$RECIPES_COMMIT" \]/, script)
    assert_match(/RUSTC=no bin\/package "\$PIN" --target macos --no-yjit --skip-tests/, script)
    assert_no_match(/curl|rustup|gem install/, script.lines.reject { it.start_with?("#") }.join)
  end

  test "every gem with a build for Apple Silicon has one for Intel too" do
    builds = Rails.root.join("Gemfile.lock").read.scan(/^    (\S+) \((\S+)-(arm64|x86_64)-darwin\)$/).group_by(&:last).transform_values { |found| found.map { it.first(2) } }

    assert_not_empty builds["arm64"]
    assert_equal builds["arm64"], builds["x86_64"]
  end

  test "caches nothing: a tag workflow must not restore what another run wrote" do
    refute_includes @text, "actions/cache"
    enabled = @text.scan(/^\s*(cache[\w-]*):\s*(.+)$/).reject { |_key, value| value.strip == "false" }

    assert_empty enabled, "cache keys enabled: #{enabled.inspect}"
  end

  test "builds with script/release and uploads the tarball through a pinned action" do
    assert_includes step(@build, "Build the release tarball")["run"], "script/release build --platform \"$PLATFORM\" --out dist"
    upload = @build["steps"].find { it["uses"].to_s.start_with?("actions/upload-artifact@") }

    assert_match(/@\h{40}\z/, upload["uses"].split.first)
    assert_equal "error", upload.dig("with", "if-no-files-found")
  end

  test "smokes the unpacked tarball with no compiler: db:prepare, Puma, /up 200" do
    smoke = step(@build, "Smoke the tarball with no compiler")

    assert_equal "/nonexistent", smoke.dig("env", "CC")
    assert_equal "/nonexistent", smoke.dig("env", "CXX")
    assert_includes smoke["run"], 'BRAIN_DATA_DIR="$RUNNER_TEMP/'
    assert_includes smoke["run"], "bin/rails db:prepare"
    assert_includes smoke["run"], "bin/rails server"
    assert_includes smoke["run"], "/up"
    assert_includes smoke["run"], "= \"200\""
    refute_includes smoke["run"], "vendor/bundle/bin", "the bundle's binstubs hold the builder's paths"
  end

  test "only publish may write, and it publishes only for a v tag once every build passed" do
    assert_equal({ "contents" => "read" }, @doc["permissions"])
    assert_nil @build["permissions"]
    assert_equal({ "contents" => "write" }, @publish["permissions"])
    assert_equal "sign", @publish["needs"]
    assert_equal "assets", @sign["needs"]
    assert_equal "build", @assets["needs"]
    assert_nil @assets["permissions"]
    assert_includes @assets["if"], "always() && !failure()"
    assert_includes @sign["if"], "always() && !failure()"
    assert_includes @publish["if"], "always() && !failure()"
    assert_includes @publish["if"], "needs.sign.result == 'success'", "a signing that was skipped is no failure"
    assert_includes @publish["if"], "startsWith(github.ref, 'refs/tags/v')"
    assert_equal 1, @text.scan("contents: write").size
  end

  test "the writing job runs no checkout, no mise and no action outside GitHub's download, so its token goes nowhere else" do
    actions = @publish["steps"].filter_map { it["uses"]&.split("@")&.first }

    assert_equal %w[actions/download-artifact] * 3, actions
    refute_includes @publish["steps"].filter_map { it["run"] }.join("\n"), "script/"
  end

  test "the token reaches only the release steps' env" do
    token_steps = @publish["steps"].select { it.dig("env", "GH_TOKEN") }

    assert_equal [ "Create the draft release", "Upload the assets", "Publish the release" ], token_steps.map { it["name"] }
    token_steps.each { assert_equal "${{ github.token }}", it.dig("env", "GH_TOKEN") }
    assert_nil @publish["env"]
    assert_equal 3, @text.scan("GH_TOKEN:").size
  end

  test "makes the draft public only after SHA256SUMS and SIZES.json are uploaded" do
    steps = @publish["steps"]
    create = steps.index { it["run"].to_s.include?("gh release create") }
    upload = steps.index { it["run"].to_s.include?("gh release upload") }
    publish = steps.index { it["run"].to_s.include?("gh release edit") }

    assert_includes steps[create]["run"], "--draft"
    assert_includes steps[create]["run"], "--generate-notes"
    assert_includes steps[upload]["run"].split, "dist/SHA256SUMS"
    assert_includes steps[upload]["run"].split, "signature/SHA256SUMS.sig"
    assert_includes steps[upload]["run"], "dist/SIZES.json"
    assert_includes steps[upload]["run"], "dist/CHANGELOG.md"
    assert_includes steps[publish]["run"], "--draft=false"
    assert_operator create, :<, upload
    assert_operator upload, :<, publish
    verify = steps.index { it["run"].to_s.include?("shasum -a 256 -c SHA256SUMS") }
    signature = steps.index { it["name"] == "Verify the signature, as an installed Brain will" }
    assert_operator verify, :<, signature
    assert_operator signature, :<, create
    assert_includes steps[create]["run"], "--notes-file notes/sizes.md"
  end

  test "computes the sizes before the checksums, read-only, and hands both to publish as one artifact" do
    steps = @assets["steps"]
    sums = steps.index { it["run"].to_s.include?("script/release checksums dist") }
    sizes = steps.index { it["run"].to_s.include?("script/release sizes dist > notes/sizes.md") }
    upload = steps.index { it["uses"].to_s.start_with?("actions/upload-artifact@") }

    assert_operator sizes, :<, sums
    assert_operator sums, :<, upload
    assert_equal "release-sums", steps[upload].dig("with", "name")
    assert_equal %w[dist/SHA256SUMS dist/SIZES.json dist/CHANGELOG.md notes/sizes.md], steps[upload].dig("with", "path").split
    fetch = @publish["steps"].find { it.dig("with", "name") == "release-sums" }
    assert fetch, "publish never downloads the checksums and sizes"
  end

  test "the signing key reaches one step of one job, which cannot write and runs GitHub's own actions alone" do
    named = Rails.root.glob("{.github,.forgejo}/**/*.yml").flat_map { |path| path.read.scan(/secrets\.RELEASE_SIGNING_KEY|secrets\[|toJSON\(secrets|secrets: inherit/).map { [ path.basename.to_s, it ] } }

    assert_equal [ [ "release.yml", "secrets.RELEASE_SIGNING_KEY" ] ], named
    assert_equal({ "SIGNING_KEY" => "${{ secrets.RELEASE_SIGNING_KEY }}" }, step(@sign, "Sign the checksums")["env"])
    assert_nil @sign["permissions"]
    assert_match(/\Aruby:4\.0\.\d+@sha256:\h{64}\z/, @sign.dig("container", "image"))
    assert_equal %w[actions/checkout actions/download-artifact actions/upload-artifact], @sign["steps"].filter_map { it["uses"]&.split("@")&.first }
    hand = step(@sign, "Hand the signature to publish")
    assert_equal "startsWith(github.ref, 'refs/tags/v')", hand["if"], "a dispatch would leave a signature anyone can download"
    assert_equal "signature/", hand.dig("with", "path")
  end

  # An artifact is written over what is there: one that carries a script/release would be run by the next step, with the key.
  test "a job with a checkout downloads only into a folder of its own, that the repository has not" do
    paths = Rails.root.glob("{.github,.forgejo}/workflows/*.yml").flat_map { YAML.safe_load(it.read)["jobs"].values }.flat_map do |job|
      uses = ->(action) { Array(job["steps"]).select { it["uses"].to_s.include?("/#{action}@") } }
      uses["checkout"].any? ? uses["download-artifact"].map { it.dig("with", "path").to_s } : []
    end

    assert_equal %w[brain-dist dist sums], paths.sort
    assert_empty paths.select { Open3.capture2("git", "ls-files", "--", it, chdir: Rails.root.to_s).first.present? }
  end

  test "keeps the key in a file only its user reads, and out of what the signing program inherits" do
    in_a_tree do |tree, key|
      tree.join("script/release").write(<<~'RUBY')
        #!/usr/bin/env ruby
        puts format("mode %o, inherits %s", File.stat(ENV.fetch("BRAIN_RELEASE_SIGNING_KEY")).mode & 0o777, ENV.key?("SIGNING_KEY"))
        File.write("sums/dist/SHA256SUMS.sig", "")
      RUBY
      said, passed = run_step(@sign, "Sign the checksums", tree, "GITHUB_REF" => "refs/tags/v3.0.0", "SIGNING_KEY" => key.private_to_pem)

      assert passed, said
      assert_equal "mode 600, inherits false\n", said
    end
  end

  test "signs a tag with the pair of the tree's public half, leaves no key behind, and publish's own check accepts it" do
    in_a_tree do |tree, key|
      assert_signing tree, "refs/tags/v3.0.0", key.private_to_pem, passes: true
      said, passed = run_step(@publish, "Verify the signature, as an installed Brain will", tree)
      assert passed, said

      tree.join("dist/SHA256SUMS").write("another list")
      said, passed = run_step(@publish, "Verify the signature, as an installed Brain will", tree)
      assert_not passed
      assert_includes said, "nothing is published"
    end
  end

  test "stops a tag before publishing with no key, a key that is none, another kind, another's pair, or no public half" do
    in_a_tree do |tree, key|
      { "" => "RELEASE_SIGNING_KEY", "rubbish" => "cannot be read", key.public_to_pem => "cannot be read",
        OpenSSL::PKey.generate_key("X25519").private_to_pem => "not an Ed25519 key",
        OpenSSL::PKey.generate_key("ED25519").private_to_pem => "not the pair of" }.each do |secret, words|
        assert_signing tree, "refs/tags/v3.0.0", secret, passes: false, says: words
      end
      tree.join("config/release_signing_key.pem").delete
      assert_signing tree, "refs/tags/v3.0.0", key.private_to_pem, passes: false, says: "is not in this tree"
      assert_signing tree, "refs/tags/v3.0.0", "", passes: false, says: "RELEASE_SIGNING_KEY"
    end
  end

  test "a dispatch proves the signing once there is a key, and passes without one only while neither half exists" do
    in_a_tree do |tree, key|
      assert_signing tree, "refs/heads/main", key.private_to_pem, passes: true
      assert_signing tree, "refs/heads/main", "", passes: false, says: "RELEASE_SIGNING_KEY"
      tree.join("config/release_signing_key.pem").delete
      assert_signing tree, "refs/heads/main", key.private_to_pem, passes: false, says: "is not in this tree"
      assert_match(/not on yet/, run_step(@sign, "Sign the checksums", tree, "GITHUB_REF" => "refs/heads/main", "SIGNING_KEY" => "").first)
      assert_not tree.join("sums/dist/SHA256SUMS.sig").exist?
    end
  end

  private
    # A tree as the signing job has it, with a key made for this test.
    def in_a_tree
      Dir.mktmpdir do |dir|
        tree, key = Pathname(dir), OpenSSL::PKey.generate_key("ED25519")
        %w[script config dist sums/dist temp].each { tree.join(it).mkpath }
        FileUtils.cp Rails.root.join("script/release"), tree.join("script")
        tree.join("config/release_signing_key.pem").write(key.public_to_pem)
        %w[dist sums/dist].each { tree.join(it, "SHA256SUMS").write("#{"0" * 64}  brain-3.0.0-linux-arm64.tar.gz\n") }
        yield tree, key
      end
    end

    def assert_signing(tree, ref, secret, passes:, says: "")
      signature = tree.join("signature")
      FileUtils.rm_rf([ signature, tree.join("sums/dist/SHA256SUMS.sig") ])
      said, passed = run_step(@sign, "Sign the checksums", tree, "GITHUB_REF" => ref, "SIGNING_KEY" => secret)

      assert_equal passes, passed, said
      assert_includes said, says
      assert_equal (passes ? %w[SHA256SUMS.sig release_signing_key.pem] : []), signature.glob("*").map { it.basename.to_s }.sort
      assert_empty tree.join("temp").children, "the key stayed on the runner"
      secret.lines(chomp: true).reject { it.start_with?("-----") }.each { assert_not_includes said, it }
    end

    # The step's own script, as the runner has it.
    def run_step(job, name, tree, env = {})
      path = [ File.dirname(RbConfig.ruby), ENV["PATH"] ].join(":")
      said, status = Open3.capture2e({ "RUBYOPT" => nil, "RUNNER_TEMP" => tree.join("temp").to_s, "PATH" => path, **env }, "bash", "-c", step(job, name)["run"], chdir: tree.to_s)
      [ said, status.success? ]
    end

    def step(job, name)
      job["steps"].find { it["name"] == name } || flunk("no step named #{name}")
    end
end
