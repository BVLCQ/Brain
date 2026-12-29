require "test_helper"
require "support/package_fixtures"
require "support/served_repository"

# The files of a package out of a public repository, at one commit (P7-06, R2, ADR-0030 item 46). The answers are git's own.
class Extension::CommitTest < ActiveSupport::TestCase
  include PackageFixtures, ServedRepository, DiskFixtures

  setup do
    write_records(skill: "pedidosdemo")
    @sha = commit_package(@packages.join("pedidos_demo"))
    serve
  end

  test "answers the package's files as they are in the commit, whatever the repository has beside them" do
    texts = files
    assert_equal %w[ commands.yml extension.yml locales/pt-BR.yml mcp/prompts/pedidosdemo.md records.yml ], texts.keys.sort
    texts.each { |path, text| assert_equal @packages.join("pedidos_demo", path).binread, text, path }

    entry = EgressEntry.sole
    assert_equal [ "extensions.package", "github.com", "remote", true, "none" ], [ entry.purpose, entry.host, entry.classification, entry.allowed, entry.payload_class ]
  end

  test "asks for that commit and says nothing else, of him nor of Brain's version" do
    files
    assert_requested(:post, "#{REPO}.git/git-upload-pack", times: 1) do |request|
      assert_equal %w[ Accept Accept-Encoding Content-Type Git-Protocol Host User-Agent ], (request.headers.keys - %w[ Content-Length ]).sort
      assert_equal "Brain", request.headers["User-Agent"]
      assert_equal "0012command=fetch\n0001#{[ "no-progress", "ofs-delta", "want #{@sha}", "deepen 1", "filter blob:limit=300k", "done" ].map { format("%04x%s\n", it.bytesize + 5, it) }.join}0000", request.body
    end
  end

  test "reads an older commit when that is the pinned one, and objects written as changes of others" do
    long = (1..900).map { "linha #{it} do caderno de pedidos da padaria\n" }
    write_package(files: { "records.yml" => long.join })
    @sha = commit_package(@packages.join("pedidos_demo"), beside: { "um.txt" => long.join, "dois.txt" => (long + [ "mais uma\n" ]).join, "tres.txt" => long.drop(1).join })
    write_package(manifest: { "version" => "1.1.0" })
    commit_package(@packages.join("pedidos_demo"))
    git!(repository(REPO), "repack", "-adfq", "--depth=50", "--window=50")

    texts = files
    assert_equal [ long.join, "1.0.0" ], [ texts["records.yml"], YAML.load(texts["extension.yml"])["version"] ]
    assert_operator Extension::Commit::Pack.new(Extension::Commit::Wire.pack(upload_pack(repository(REPO), Extension::Commit::Wire.asking(@sha)))).instance_variable_get(:@whole), :>, 0
  end

  test "refuses a link, a program, a submodule, a folder and a file that are no part of a package, by name" do
    work = repository(REPO)
    planted = {
      "a link" => [ :package_link, -> { File.symlink("/etc/hosts", work.join("extensao/records.yml")) } ],
      "a folder that is a link" => [ :package_link, -> { File.symlink("/etc", work.join("extensao/templates")) } ],
      "a program" => [ :package_stray, -> { work.join("extensao/screens.yml").tap { |file| file.write("x: 1\n"); file.chmod(0o755) } } ],
      "a submodule" => [ :package_stray, -> { git!(work, "update-index", "--add", "--cacheinfo", "160000,#{"a" * 40},extensao/modulo") } ],
      "code" => [ :package_stray, -> { work.join("extensao/lib").mkpath; work.join("extensao/lib/a.rb").write("x") } ],
      "a hook's folder" => [ :package_stray, -> { work.join("extensao/hooks").mkpath; work.join("extensao/hooks/post-checkout").write("x") } ],
      "a name in other letters" => [ :package_stray, -> { work.join("extensao/Records.yml").write("x") } ]
    }
    FileUtils.rm_rf(@packages.join("pedidos_demo"))
    write_package(skill: nil, manifest: { "declarative" => {} })
    planted.each do |what, (reason, plant)|
      commit_package(@packages.join("pedidos_demo"))
      plant.call
      @sha = what == "a submodule" ? git!(work, "commit", "--quiet", "-m", "x").then { git!(work, "rev-parse", "HEAD").strip } : commit_all(work)
      assert_equal reason, refused(what).reason, what
      git!(work, "rm", "-r", "-q", "--cached", "--force", "extensao")
    end
  end

  test "passes over the README, the licence and git's own files beside a package at the top of its repository, and over nothing else" do
    beside = { "README.md" => "# Pedidos\n", "LICENSE" => "MIT\n", ".gitignore" => "tmp\n", ".gitattributes" => "* text\n" }
    @sha = at_top(beside)
    [ ".", "" ].each do |subdir|
      commit = commit_at(subdir)
      assert_equal %w[ commands.yml extension.yml locales/pt-BR.yml mcp/prompts/pedidosdemo.md records.yml ], commit.texts.keys.sort
      assert_equal beside.keys.sort, commit.passed.sort
    end

    { "README.rb" => "x", "readme.md" => "x", "LICENSE-MIT" => "x", "NOTICE" => "x", "rodar.sh" => "x", ".github/workflows/x.yml" => "x", ".env" => "x", "mcp/README.md" => "x", "README.md/a" => "x" }.each do |path, text|
      @sha = at_top(path => text)
      assert_equal :package_stray, assert_raises(Brain::Extensions::Refused, path) { commit_at(".").texts }.reason, path
    end
    work = repository(REPO)
    @sha = at_top({}) { File.symlink("/etc/hosts", work.join("README.md")) }
    assert_equal :package_link, assert_raises(Brain::Extensions::Refused) { commit_at(".").texts }.reason
    @sha = at_top("README" => "x") { work.join("README").chmod(0o755) }
    assert_equal :package_stray, assert_raises(Brain::Extensions::Refused, "a program") { commit_at(".").texts }.reason
  end

  test "passes over nothing beside a package that has a folder of its own" do
    @sha = commit_package(@packages.join("pedidos_demo").tap { it.join("README.md").write("oi") })
    assert_equal :package_stray, assert_raises(Brain::Extensions::Refused) { files }.reason
  end

  test "refuses names no checkout would write: out of the folder, twice, or with an end of its own" do
    blob = plant("blob", "x")
    [ "..", ".git", "../../fora", "extension.yml\\..", "\xFF".b ].each do |name|
      assert_equal :package_stray, refused_tree([ [ "100644", name, blob ] ], name).reason, name.inspect
    end
    assert_equal :package_stray, refused_tree([ [ "100644", "extension.yml", blob ], [ "100644", "extension.yml", blob ] ], "twice").reason
  end

  test "refuses a file too large to be sent, too many files, and a folder that is not there" do
    write_package(files: { "records.yml" => SecureRandom.hex(200_000) })
    @sha = commit_package(@packages.join("pedidos_demo"))
    assert_equal [ :package_file_too_big, true ], refused.then { [ it.reason, it.message.include?("records.yml") ] }

    write_package(files: (0..64).to_h { [ "templates/modelo_#{it}.liquid", "x" ] }.merge("records.yml" => "x"))
    @sha = commit_package(@packages.join("pedidos_demo"))
    assert_equal :package_too_many, refused.reason
    assert_equal :install_folder, assert_raises(Brain::Extensions::Refused) { files(subdir: "outra/pasta") }.reason
  end

  test "takes no answer that is not the commit asked for, whole" do
    other = commit_package(@packages.join("pedidos_demo"), message: "Outro")
    cases = {
      "another commit" => ->(_) { upload_pack(repository(REPO), Extension::Commit::Wire.asking(other)) },
      "cut in the middle" => ->(answer) { answer.byteslice(0, answer.bytesize / 2) },
      "cut between two lines" => ->(answer) { answer.byteslice(0, answer.index("PACK") - 5) },
      "one byte changed" => ->(answer) { answer.dup.tap { it.setbyte(it.index("PACK") + 60, it.getbyte(it.index("PACK") + 60) ^ 1) } },
      "a page" => ->(_) { "<html>Entre na sua conta</html>" },
      "nothing" => ->(_) { "" },
      "the beginning of a pack" => ->(_) { answer_with("PACK".b + "\0" * 10) },
      "a header with no end of its own" => ->(_) { answer_with([ "PACK", 2, 0 ].pack("a4NN")) }
    }
    cases.each do |what, change|
      serve(&change)
      assert_equal :install_unreadable, refused(what).reason, what
    end
  end

  test "says it is missing when git says it does not give it, with a 200 as GitHub does" do
    [ "ERR upload-pack: not our ref #{@sha}", "ERR access denied or repository not exported" ].each do |line|
      serve { format("%04x%s", line.bytesize + 4, line) }
      assert_equal :install_missing, refused(line).reason, line
    end
  end

  test "opens nothing past the time it has for all of it" do
    late = Process.clock_gettime(Process::CLOCK_MONOTONIC) - 1
    assert_raises(Extension::Commit::Pack::Overdue) { Extension::Commit::Pack.new(pack_of([ "blob", "forno" ]), deadline: late) }
    stub_const(Extension::Commit, :WHOLE, 3) do
      serve
      just_before(Extension::Commit::Pack, :new) { sleep 3.1 }
      assert_equal :install_slow, refused.reason
    end
  end

  test "takes no pack that costs more than its bytes say, nor one that never ends" do
    bomb = [ "blob", "\0" * (Extension::Commit::Pack::MAX_OBJECT + 1) ]
    lying = pack_of([ "blob", "x" * 50 ]).tap { it.setbyte(12, it.getbyte(12) & 0xf0 | 0x8) }
    endless = pack_of([ "blob", "x" ]).tap { it[12, 1] = ("\xBF".b * 40) + "\x01".b }
    many = pack_of.tap { it[8, 4] = [ Extension::Commit::Pack::MAX_OBJECTS + 1 ].pack("N") }

    answers = ->(pack) { stub_request(:post, "#{REPO}.git/git-upload-pack").to_return(body: answer_with(pack)) }
    { [ :install_unreadable ] => [ lying, signed(lying), signed(endless), signed(pack_of([ "blob", "x" ]).tap { it[8, 4] = [ 2 ].pack("N") }) ], [ :install_too_large ] => [ signed(many) ] }.each do |(reason), packs|
      packs.each { |pack| answers.(pack); assert_equal reason, refused.reason }
    end

    stub_const(Extension::Commit::Pack, :MAX_WHOLE, 3 * bomb.last.bytesize) do
      answers.(pack_of(*[ bomb ] * 2))
      assert_equal :install_unreadable, refused.reason, "read past, with no commit in it"
      answers.(pack_of(*[ bomb ] * 4))
      assert_equal :install_too_large, refused.reason
    end
  end

  test "stops at a moved, missing, private or silent repository, and follows it nowhere" do
    url = "#{REPO}.git/git-upload-pack"
    { 301 => :install_missing, 302 => :install_missing, 401 => :install_missing, 404 => :install_missing, 500 => :install_missing }.each do |status, reason|
      stub_request(:post, url).to_return(status:, headers: { "Location" => "http://127.0.0.1:8790/" })
      assert_equal reason, refused(status).reason, status
    end
    stub_request(:post, url).to_timeout
    assert_equal :install_unreachable, refused.reason
    assert_equal [ "github.com" ], EgressEntry.distinct.pluck(:host)
  end

  test "stops at the first byte past an object's own size, and takes no pack or change that is not of what it says" do
    unread = ->(pack, why) { assert_equal why, assert_raises(Extension::Commit::Pack::Unreadable) { Extension::Commit::Pack.new(pack) }.message }
    whole = pack_of([ "blob", "forno" ])
    change = ->(from, copied: 2) { pack_of([ "blob", "forno" ]).then { |pack| signed(pack.byteslice(0...-20) + "\x74".b + [ OpenSSL::Digest.hexdigest("SHA1", "blob 5\0forno") ].pack("H*") + Zlib::Deflate.deflate([ from, copied, 0x90, copied ].pack("C*")) + "\0" * 20) }
      .then { |pack| signed(pack.tap { it[8, 4] = [ 2 ].pack("N") }) } }

    unread.(signed(pack_of([ "blob", "x" * 9 ]).tap { it.setbyte(12, it.getbyte(12) & 0xf0 | 0x8) }), "an object larger than it says")
    assert_equal "forno", Extension::Commit::Pack.new(whole).blob(OpenSSL::Digest.hexdigest("SHA1", "blob 5\0forno"))
    unread.(whole.tap { it.setbyte(-1, it.getbyte(-1) ^ 1) }, "not a pack")
    assert_equal "fo", Extension::Commit::Pack.new(change.(5)).blob(OpenSSL::Digest.hexdigest("SHA1", "blob 2\0fo"))
    unread.(change.(6), "a change of another object")
    unread.(change.(5, copied: 9), "a change that goes past the end")
  end

  test "stops an answer that is too large, by what it says and by what comes" do
    stub_request(:post, "#{REPO}.git/git-upload-pack").to_return(status: 200, headers: { "Content-Length" => (Extension::Commit::MAX_BYTES + 1).to_s }, body: "x")
    assert_equal :install_too_large, refused.reason
    stub_const(Extension::Commit, :MAX_BYTES, 100) do
      serve
      assert_equal :install_too_large, refused.reason
    end
  end

  private
    def files(subdir: "extensao") = acting_as(:owner) { Extension::Commit.new(repo: REPO, sha: @sha, subdir:).texts }
    def refused(what = nil) = assert_raises(Brain::Extensions::Refused, what.to_s) { files }

    def commit_at(subdir) = Extension::Commit.new(repo: REPO, sha: @sha, subdir:).tap { |commit| commit.define_singleton_method(:texts) { Current.set(presence: "owner") { super() } } }

    # The package at the top of the repository, with only these files, by their paths, beside it; the block plants what is no text.
    def at_top(beside)
      work = repository(REPO)
      work.children.reject { it.basename.to_s == ".git" }.each { FileUtils.rm_rf(it) }
      FileUtils.cp_r("#{@packages.join("pedidos_demo")}/.", work)
      beside.each { |path, text| work.join(path).tap { it.dirname.mkpath }.write(text) }
      yield if block_given?
      commit_all(work)
    end

    # A commit with a tree nobody could check out, answered as a pack made by hand.
    def refused_tree(entries, what)
      folder = plant("tree", entries.map { |mode, name, sha| "#{mode} #{name}\0".b + [ sha ].pack("H*") }.join)
      root = plant("tree", "40000 extensao\0".b + [ folder ].pack("H*"))
      @sha = plant("commit", "tree #{root}\n\nx\n")
      stub_request(:post, "#{REPO}.git/git-upload-pack").to_return(body: answer_with(pack_of(*@planted.values)))
      refused(what)
    end

    def plant(kind, text)
      sha = OpenSSL::Digest.hexdigest("SHA1", "#{kind} #{text.bytesize}\0".b + text.b)
      (@planted ||= {})[sha] = [ kind, text.b ]
      sha
    end
end
