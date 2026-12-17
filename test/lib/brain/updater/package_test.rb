require "test_helper"

# A release's package is checked before anything of it is unpacked (spec/08 §5): its checksum, its signature when a key
# is configured, its entries, and the Brain it holds.
class Brain::Updater::PackageTest < ActiveSupport::TestCase
  setup do
    @dir = Pathname(Dir.mktmpdir("brain-package-"))
    @versions = @dir.join("versions")
    @release = FakeRelease.new("3.0.1")
  end

  teardown { FileUtils.rm_rf(@dir) }

  test "reads SHA256SUMS as shasum writes it" do
    sums = Brain::Updater::Package.sums("#{"a" * 64}  brain-3.0.1-linux-x86_64.tar.gz\nnot a line\n#{"B" * 64}  SIZES.json\n")

    assert_equal({ "brain-3.0.1-linux-x86_64.tar.gz" => "a" * 64, "SIZES.json" => "b" * 64 }, sums)
  end

  test "refuses a tarball whose checksum is not the list's, and one the list does not name" do
    tarball = write(@release.tarball)

    Brain::Updater::Package.checksum!(tarball, @release.tarball_name, Brain::Updater::Package.sums(@release.sums))
    wrong = assert_raises(Brain::Updater::Package::Refused) { Brain::Updater::Package.checksum!(tarball, @release.tarball_name, { @release.tarball_name => "0" * 64 }) }
    unnamed = assert_raises(Brain::Updater::Package::Refused) { Brain::Updater::Package.checksum!(tarball, @release.tarball_name, {}) }

    assert_equal [ :checksum, :checksum ], [ wrong.reason, unnamed.reason ]
  end

  test "verifies the signature of SHA256SUMS with the configured key, raw or in base64, and refuses any other" do
    key = OpenSSL::PKey.generate_key("ED25519")
    other = OpenSSL::PKey.generate_key("ED25519")
    sums = @release.sums
    signature = key.sign(nil, sums)

    Brain::Updater::Package.signature!(sums, signature, key.public_to_pem)
    Brain::Updater::Package.signature!(sums, Base64.strict_encode64(signature) + "\n", key.public_to_pem)
    [ other.sign(nil, sums), key.sign(nil, "another list"), "", "not a signature", "A" * 64 ].each do |bad|
      error = assert_raises(Brain::Updater::Package::Refused) { Brain::Updater::Package.signature!(sums, bad, key.public_to_pem) }
      assert_equal :signature, error.reason
    end
    assert_raises(Brain::Updater::Package::Refused) { Brain::Updater::Package.signature!(sums, signature, "not a key") }
  end

  test "unpacks beside the others as one folder, with the checksum written in it" do
    release = Brain::Updater::Package.unpack(write(@release.tarball), versions: @versions, name: @release.name, version: "3.0.1", sha256: @release.sha256)

    assert_equal @versions.join(@release.name), release
    assert release.join("bin/rails").executable?
    assert_equal "#{@release.sha256}\n", release.join(".brain-sha256").read
    assert_equal [ @release.name ], @versions.children.map { it.basename.to_s }, "no staging folder is left"
  end

  test "sets a folder of the same name aside, never writing over it" do
    @versions.join(@release.name).mkpath
    @versions.join(@release.name, "mine").write("keep")

    Brain::Updater::Package.unpack(write(@release.tarball), versions: @versions, name: @release.name, version: "3.0.1", sha256: @release.sha256)

    aside = @versions.children.find { it.basename.to_s.start_with?(".replaced.") }
    assert_equal "keep", aside.join("mine").read
  end

  test "refuses a package that is not what it says, and leaves nothing behind" do
    refused = {
      "an entry outside the release's folder" => [ @release.tarball(extra: [ [ "elsewhere/file", "x" ] ]), :package ],
      "an entry that climbs out" => [ @release.tarball(extra: [ [ "#{@release.name}/../escape", "x" ] ]), :package ],
      "an absolute entry" => [ @release.tarball(extra: [ [ "/tmp/escape", "x" ] ]), :package ],
      "a link that leaves the release" => [ @release.tarball(extra: [ [ "#{@release.name}/out", { link: "../../outside" } ] ]), :package ],
      "an absolute link" => [ @release.tarball(extra: [ [ "#{@release.name}/out", { link: "/etc/passwd" } ] ]), :package ],
      "no bin/rails" => [ @release.tarball(drop: [ "bin/rails" ]), :package ],
      "another Ruby" => [ FakeRelease.new("3.0.1", ruby: "3.3.0").tarball, :ruby ],
      "a file that is no tarball" => [ "just text", :package ]
    }

    refused.each do |what, (bytes, reason)|
      error = assert_raises(Brain::Updater::Package::Refused, what) do
        Brain::Updater::Package.unpack(write(bytes), versions: @versions, name: @release.name, version: "3.0.1", sha256: "0" * 64)
      end
      assert_equal reason, error.reason, what
      assert_empty @versions.children, what
    end
    assert_not @dir.join("escape").exist?
  end

  test "refuses a chain of links that walks a folder entry out of the release, and leaves nothing outside" do
    name = @release.name
    escape = @release.tarball(extra: [
      [ "#{name}/a/b/c", { link: "../.." } ],
      [ "#{name}/a/b/c/x", { link: "../../.." } ],
      [ "#{name}/a/b/c/x/ESCAPED_DIR/", :directory ]
    ])
    root = @dir.join("outer").tap(&:mkpath)
    versions = root.join("versions")

    assert_raises(Brain::Updater::Package::Refused) do
      Brain::Updater::Package.unpack(write(escape), versions:, name:, version: "3.0.1", sha256: @release.sha256)
    end

    assert_empty versions.children
    assert_empty @dir.glob("**/ESCAPED_DIR")
  end

  test "refuses a file written through a link that leads out" do
    name = @release.name
    escape = @release.tarball(extra: [ [ "#{name}/a/b/c", { link: "../.." } ], [ "#{name}/a/b/c/x", { link: "../../.." } ], [ "#{name}/a/b/c/x/ESCAPED_FILE", "x" ] ])

    assert_raises(Brain::Updater::Package::Refused) do
      Brain::Updater::Package.unpack(write(escape), versions: @versions, name:, version: "3.0.1", sha256: @release.sha256)
    end
    assert_empty @dir.glob("**/ESCAPED_FILE")
  end

  test "refuses a package whose Brain is not the version the release names" do
    error = assert_raises(Brain::Updater::Package::Refused) do
      Brain::Updater::Package.unpack(write(@release.tarball), versions: @versions, name: @release.name, version: "3.0.9", sha256: @release.sha256)
    end

    assert_equal :package, error.reason
    assert_empty @versions.children
  end

  test "allows a link that stays inside the release" do
    release = Brain::Updater::Package.unpack(write(@release.tarball(extra: [ [ "#{@release.name}/lib/link", { link: "../bin/rails" } ] ])),
      versions: @versions, name: @release.name, version: "3.0.1", sha256: @release.sha256)

    assert_equal "../bin/rails", File.readlink(release.join("lib/link"))
  end

  test "builds the same fake tarball, byte for byte, on either side of a second (#279)" do
    first = @release.tarball
    second = Time.now.to_i
    sleep 0.05 while Time.now.to_i == second

    assert_equal first, @release.tarball
    assert_equal FakeRelease::GZIP_MTIME.to_i, first.byteslice(4, 4).unpack1("V"), "gzip's header carries the fixed time"
  end

  private
    def write(bytes)
      @dir.join("package.tar.gz").tap { it.binwrite(bytes) }
    end
end
