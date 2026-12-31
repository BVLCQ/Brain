require "test_helper"
require "open3"
require "support/signing_keys"

# script/release-key, the owner's one step for signing (B-18, P8-12a), run as he runs it with a stand-in for `gh` and one for
# `security`, the only programs in its PATH. Each writes down the arguments it got and keeps what it was given in a folder.
class ReleaseKeyTest < ActiveSupport::TestCase
  include SigningKeys

  PUBLIC_FILE = "config/release_signing_key.pem"
  FAKES = {
    "gh" => <<~'RUBY',
      where = ARGV.first == "api" ? ARGV.last.start_with?("repos/BVLCQ/Brain/") && %w[--hostname github.com] : %w[--repo github.com/BVLCQ/Brain]
      abort "another repository" unless where && ARGV.each_cons(2).include?(where)
      case ARGV.first(2)
      when %w[secret list]
        abort "not logged in" if broken?("gh-list")
        puts JSON.generate(File.exist?(at("secret")) ? [ { name: "RELEASE_SIGNING_KEY" } ] : [ { name: "BRAIN_PRIVATE_TERMS" } ])
      when %w[release list]
        listed = File.exist?(at("releases")) ? File.read(at("releases")) : JSON.generate([ { tagName: "evidence/pr-6", isDraft: true } ])
        limit = ARGV.include?("--limit") ? ARGV[ARGV.index("--limit") + 1].to_i : 30
        puts(listed.start_with?("[") ? JSON.generate(JSON.parse(listed).first(limit)) : listed)
      when %w[api --hostname] then puts(File.exist?(at("tags")) ? File.read(at("tags")) : "[]")
      when %w[secret set]
        given = STDIN.read
        abort "refused #{given}" if broken?("gh-set")
        File.write(at("secret"), given)
      else abort "unknown"
      end
    RUBY
    "security" => <<~'RUBY'
      arguments = ARGV == %w[-i] ? Shellwords.split(STDIN.gets) : ARGV
      name = arguments.each_cons(4).find { |four| four.first(3) == %w[-a BVLCQ/Brain -s] }&.last
      number = name.to_s[/\Abrain-release-signing-key(|-(?:[2-9]|[12]\d|3[0-3]))\z/, 1] or abort "wrong item"
      item = at("keychain#{number}")
      exit 36 if broken?("security-locked")
      case arguments.first
      when "add-generic-password"
        (File.write(at("asking"), ""); sleep) if broken?("security-add-waits#{number}")
        exit 45 if File.exist?(item) || broken?("security-add#{number}")
        abort "any program could read it" unless arguments.each_cons(2).include?([ "-T", "" ])
        File.write(item, arguments.last)
      when "find-generic-password"
        exit 44 unless File.exist?(item)
        exit 128 if arguments.last == "-w" && broken?("security-read#{number}")
        (File.write(at("asking"), ""); sleep) if arguments.last == "-w" && broken?("security-waits#{number}")
        item = at("other") if arguments.last == "-w" && broken?("security-other")
        puts arguments.last == "-w" ? File.read(item) : "keychain: login"
      when "delete-generic-password" then File.delete(item)
      end
    RUBY
  }.freeze

  setup do
    @root = Pathname(Dir.mktmpdir("release-key-"))
    @state = @root.join("state").tap(&:mkpath)
    %w[script config bin lib/brain/updater].each { @root.join(it).mkpath }
    %w[script/release-key lib/brain/updater/passages.rb].each { FileUtils.cp Rails.root.join(it), @root.join(it) }
    FAKES.each do |name, body|
      @root.join("bin", name).write(<<~RUBY + body)
        #!#{RbConfig.ruby} --disable-gems
        require "json"; require "shellwords"
        def at(name) = File.join(#{@state.to_s.dump}, name)
        def broken?(name) = File.exist?(at("broken-" + name))
        File.write(at("arguments"), ([ #{name.dump} ] + ARGV).inspect + "\\n", mode: "a")
      RUBY
      @root.join("bin", name).chmod(0o755)
    end
  end

  teardown { FileUtils.remove_entry(@root) }

  test "makes the pair, keeps a copy, gives GitHub the secret, and writes the public half alone" do
    said = release_key

    key = OpenSSL::PKey.read(state("secret"))
    assert_equal [ "ED25519", key.private_to_pem ], [ key.oid, kept_key.private_to_pem ]
    assert_equal key.public_to_pem, public_half
    assert_match(/1 de 3.*Chaves.*2 de 3.*GitHub.*3 de 3.*#{PUBLIC_FILE}.*Não apague o item brain-release-signing-key das Chaves.*se o de lá também se perder/m, said)
    assert_includes said, "qualquer programa deste Mac poderia ler a chave"
    assert_operator said.index("vai pedir a senha"), :<, said.index("1 de 3")
  end

  test "shows the private half to nobody: not on the screen, on a command line or in a file, whatever GitHub answers" do
    break_down "gh-set"
    said = release_key(fails: true)
    said << release_key("continuar", fails: true)
    repair "gh-set"
    said << release_key("continuar")

    lines = state("secret").lines(chomp: true).reject { it.start_with?("-----") } + [ state("keychain") ]
    written = @root.glob("**/*").select(&:file?).without(@state.join("secret"), @state.join("keychain")).map(&:read).join
    lines.each { |line| [ said, written ].each { |text| assert_not_includes text, line } }
    assert_includes written, "find-generic-password", "the arguments were not written down"
  end

  test "refuses while a key exists anywhere, says where, and touches nothing" do
    { "secret" => "no GitHub", "keychain" => "nas Chaves deste Mac" }.each do |place, words|
      @state.join(place).write("kept")
      assert_includes release_key(fails: true), "Já existe uma chave: #{words}"
      assert_equal "kept", state(place)
      @state.join(place).delete
    end
    @root.join(PUBLIC_FILE).write("kept")

    assert_includes release_key(fails: true), "Já existe uma chave: no projeto"
    assert_equal "kept", public_half
    assert_not_includes state("arguments"), "add-generic-password"
    assert_not_includes state("arguments"), '"set"'
  end

  test "makes nothing when GitHub or the Keychain does not answer the first question" do
    %w[gh-list security-locked].each do |part|
      break_down part
      assert_includes release_key(fails: true), "Não mexi em nada"
      repair part
    end
    @state.join("releases").write("<html>")
    assert_includes release_key(fails: true), "conta dona dele"
    @root.join("bin/gh").delete

    assert_includes release_key(fails: true), "Não achei o programa gh"
    assert_no_key_anywhere
  end

  test "sends GitHub nothing until the copy was kept and read back" do
    break_down "security-add"
    assert_includes release_key(fails: true), "não foi para lugar nenhum"
    assert_no_key_anywhere
    repair "security-add"
    break_down "security-read"

    assert_includes release_key(fails: true), "release-key continuar"
    assert_not @state.join("secret").exist?
    assert_not @root.join(PUBLIC_FILE).exist?
  end

  test "sends GitHub nothing when what the Keychain gives back is another key" do
    @state.join("other").write([ OpenSSL::PKey.generate_key("ED25519").private_to_pem ].pack("m0"))
    break_down "security-other"

    assert_includes release_key(fails: true), "não é a chave que criei"
    assert_not @state.join("secret").exist?
    assert_not @root.join(PUBLIC_FILE).exist?
  end

  test "says in one quiet line what Ctrl-C left, and names continuar only when there is a copy" do
    { "security-add-waits" => "Não há cópia da chave", "security-waits" => "Há uma cópia da chave.*release-key continuar" }.each do |part, words|
      break_down part
      said = interrupted_release_key
      assert_equal [ "✗ Você parou no meio." ], said.scan(/^✗ Você parou no meio\./)
      assert_match(/#{words}/, said.lines.last)
      assert_no_match(/Interrupt|IOError|\.rb:\d/, said)
      repair part
      assert_not @state.join("secret").exist?
    end

    release_key("continuar")
    assert_equal kept_key.private_to_pem, state("secret")
  end

  test "says which Ruby it needs before anything else, whatever was asked" do
    old = @root.join("old_ruby.rb")
    old.write('require "openssl"; class << OpenSSL::PKey; undef_method :generate_key; end')
    @state.join("keychain").write([ OpenSSL::PKey.generate_key("ED25519").private_to_pem ].pack("m0"))

    [ [], %w[continuar], %w[trocar] ].each do |words|
      assert_match(/\A✗ Este é o Ruby \d.*mise exec -- script\/release-key\Z/, release_key(*words, fails: true, ruby: [ "-r", old.to_s ]))
    end
    assert_not @state.join("arguments").exist?
  end

  test "continues from the copy, with the same key, wherever it stopped" do
    break_down "gh-set"
    release_key(fails: true)
    assert_not @root.join(PUBLIC_FILE).exist?, "the public half ships only once GitHub can sign"
    copy = state("keychain")
    repair "gh-set"

    release_key("continuar")
    @state.join("secret").delete
    release "v3.0.0"
    release_key("continuar")

    assert_equal copy, state("keychain")
    assert_equal kept_key.private_to_pem, state("secret")
    assert_equal OpenSSL::PKey.read(state("secret")).public_to_pem, public_half
  end

  test "continues from nothing that is not the key, nor over the public half of a release" do
    assert_includes release_key("continuar", fails: true), "Não há cópia"
    [ "not base64!", [ "no key" ].pack("m0"), [ OpenSSL::PKey.generate_key("X25519").private_to_pem ].pack("m0") ].each do |junk|
      @state.join("keychain").write(junk)
      assert_includes release_key("continuar", fails: true), "Não mandei nada"
    end
    @state.join("keychain").delete
    release_key
    @root.join(PUBLIC_FILE).write(another = OpenSSL::PKey.generate_key("ED25519").public_to_pem)
    release "v3.0.0"

    assert_includes release_key("continuar", fails: true), "Os Brains instalados"
    assert_equal another, public_half
  end

  test "before a release, changes the key only by the clear word, and leaves nothing of the old one" do
    release_key
    old = [ state("keychain"), state("secret"), public_half ]
    assert_includes release_key("outra", fails: true), "Não conheço"
    assert_equal old, [ state("keychain"), state("secret"), public_half ]

    release_key("trocar")

    assert_not_includes old, state("secret")
    assert_equal [ false, false ], [ @state.join("keychain-2").exist?, papers_file.exist? ], "nobody holds the old key, so nobody needs a paper"
    assert_equal [ state("secret"), OpenSSL::PKey.read(state("secret")).public_to_pem ], [ kept_key.private_to_pem, public_half ]
  end

  # An old folder, a Mac with no copy and a lost secret look like a project with no key at all.
  test "makes no key beside a release, nor while a draft or a tag that never went out could still go" do
    release "v3.0.0"
    assert_includes release_key(fails: true), "Já há versão pública do Brain (v3.0.0)"
    release "v3.0.0", draft: true
    draft = release_key(fails: true)
    @state.join("releases").delete
    @state.join("tags").write(JSON.generate([ { ref: "refs/tags/v3.0.0" } ]))
    tag = release_key(fails: true)

    [ draft, tag, release_key("trocar", fails: true) ].each { assert_match(/não foi publicada: v3\.0\.0\..*Peça ao agente: «.*apague o rascunho e a marca.*Depois rode de novo/, it) }
    assert_no_key_anywhere

    @state.join("tags").delete
    release_key
    assert @state.join("secret").exist?, "with the leftovers gone he is not stuck"
  end

  # P8-21: once there is a release, the old key signs the way to the new one.
  test "after a release, makes the new key and the paper from the old one, in one go, and once more after that" do
    first = released_key
    said = release_key("trocar")
    second = kept_key("-2")

    assert_equal [ first.private_to_pem, second.private_to_pem ], [ kept_key.private_to_pem, state("secret") ], "the old copy stays until he takes it out"
    assert_equal [ second.public_to_pem, papers_through(first, second) ], [ public_half, papers_file.binread ]
    assert_match(/Se outra pessoa pode ter a chave de agora, pare aqui.*duas vezes.*A chave antiga assinou a passagem.*1 de 3.*brain-release-signing-key-2.*3 de 3.*foi trocada.*nenhuma versão sai.*O item brain-release-signing-key, da chave antiga, pode ser apagado/m, said)

    @state.join("keychain").delete
    release "v3.0.0", "v3.1.0"
    said << release_key("trocar")
    third = kept_key("-3")
    assert_equal [ third.private_to_pem, third.public_to_pem, papers_through(first, second, third) ], [ state("secret"), public_half, papers_file.binread ]

    written = @root.glob("**/*").select(&:file?).reject { it.dirname == @state && it.basename.to_s.start_with?("secret", "keychain") }.map(&:binread).join
    [ first, second, third ].each do |key|
      [ key.private_to_pem.lines[1].chomp, [ key.private_to_pem ].pack("m0").first(150) ].each { |text| [ said, written ].each { |all| assert_not_includes all, text } }
    end
  end

  test "a change that stopped goes on from where it was, with the same new key" do
    first = released_key
    assert_includes release_key("continuar"), "está criada", "with no change begun, it gives GitHub the key in force"
    { "security-read-2" => [ "não me deixou ler", "Já há uma troca começada" ], "gh-set" => [ "não aceitou o segredo", "não é a do projeto" ] }.each do |part, (words, again)|
      break_down part
      said = release_key("trocar", fails: true)
      assert_includes said, words
      assert_includes said, "release-key continuar"
      assert_equal [ first.private_to_pem, first.public_to_pem ], [ state("secret"), public_half ], "the old key goes on signing until GitHub has the new one"
      second = state("keychain-2")
      repair part
      assert_match(/#{again}.*release-key continuar/, release_key("trocar", fails: true), "a second new key would leave the first one nowhere")

      release_key("continuar")

      assert_equal second, state("keychain-2")
      assert_equal [ kept_key("-2").private_to_pem, papers_through(first, kept_key("-2")) ], [ state("secret"), papers_file.binread ]
      # A folder put back as it was, with the change nowhere but in the Keychain, gets the same paper again.
      [ papers_file, @state.join("secret") ].each(&:delete)
      @root.join(PUBLIC_FILE).write(first.public_to_pem)
      release_key("continuar")
      assert_equal [ kept_key("-2").public_to_pem, papers_through(first, kept_key("-2")) ], [ public_half, papers_file.binread ]

      [ papers_file, @state.join("keychain-2") ].each(&:delete)
      @root.join(PUBLIC_FILE).write(first.public_to_pem)
      @state.join("secret").write(first.private_to_pem)
    end
  end

  test "Ctrl-C in a change says whether there is something to go on with" do
    first = released_key
    { "security-waits" => /não tinha começado, e a chave de agora continua valendo/, "security-add-waits-2" => /não tinha começado/,
      "security-waits-2" => /Há uma cópia da chave.*continuar/ }.each do |part, words|
      break_down part
      assert_match words, interrupted_release_key("trocar").lines.last
      repair part
      assert_equal [ first.private_to_pem, first.public_to_pem, false ], [ state("secret"), public_half, papers_file.exist? ]
    end

    release_key("continuar")
    assert_equal papers_through(first, kept_key("-2")), papers_file.binread
  end

  test "makes no new key when the old one cannot sign the way to it, and says there is no safe passage without it" do
    first = released_key
    break_down "security-read"
    assert_match(/Não mexi em nada. Pode rodar de novo/, release_key("trocar", fails: true))
    repair "security-read"
    @root.join(PUBLIC_FILE).write(new_key.public_to_pem)
    assert_includes release_key("trocar", fails: true), "não é a do projeto"
    @root.join(PUBLIC_FILE).write(first.public_to_pem)
    papers_file.write("rubbish")
    assert_includes release_key("trocar", fails: true), "não confere"
    papers_file.delete
    @state.join("tags").write(JSON.generate([ { ref: "refs/tags/v3.0.0" }, { ref: "refs/tags/v3.1.0" } ]))
    assert_includes release_key("trocar", fails: true), "não foi publicada: v3.1.0."
    @state.join("tags").delete
    @state.join("keychain").delete
    assert_match(/Pode ser só a pasta do projeto que está atrasada.*Se a pasta já está em dia e a chave se perdeu, não há passagem segura: quem já tem o Brain instala de novo/m,
      release_key("trocar", fails: true))

    assert_equal [ first.private_to_pem, first.public_to_pem ], [ state("secret"), public_half ]
    assert_equal [ false, false ], [ @state.join("keychain-2").exist?, papers_file.exist? ]
  end

  test "an old folder of the project never puts an old key back" do
    first = released_key
    2.times { release_key("trocar") }
    now = state("secret")
    papers_file.delete
    @root.join(PUBLIC_FILE).write(first.public_to_pem)

    %w[continuar trocar].each { assert_match(/têm trocas que esta pasta do projeto não tem.*está atrasada/m, release_key(it, fails: true)) }
    assert_equal now, state("secret")

    # The old items deleted, as his steps say, once each new key was out: with one of them there still, and with none.
    @state.join("keychain").delete
    2.times do
      %w[continuar trocar].each do |word|
        said = release_key(word, fails: true)
        assert_match(/\A[^\n]*Não mexi em nada\.\n  Pode ser só a pasta|não há o que continuar\.\n  Pode ser só a pasta/, said)
        assert_operator said.index("está atrasada"), :<, said.index("se perdeu") || said.size, "a folder that is behind is not a lost key"
      end
      FileUtils.rm_f(@state.join("keychain-2"))
    end
    assert_equal now, state("secret")
  end

  # The review's path (P8-21): one change, then the second key stolen, and a new line begun with its item still in the Keychain.
  test "a new line of keys never takes up the key of the old one, whatever was left in the Keychain" do
    released_key
    release_key("trocar")
    stolen = kept_key("-2")
    kept = @state.glob("keychain*").to_h { [ it, it.read ] }
    begin_new_line

    # Nothing deleted yet: the old items are all there, and the project has no key.
    said = %w[continuar trocar].map { release_key(it, fails: true) } << release_key(fails: true)
    assert_match(/O item brain-release-signing-key-2,.*não o usei.*apague-o no app Acesso às Chaves/m, said.first)
    assert_match(/O item brain-release-signing-key-2,/, said.second)
    @state.join("keychain").delete
    assert_match(/O item brain-release-signing-key-2,.*apague-o/m, release_key(fails: true), "the numbered one alone")
    @state.join("keychain-2").delete
    @state.join("keychain").write([ stolen.private_to_pem ].pack("m0"))
    assert_match(/O item brain-release-signing-key,.*apague-o/m, release_key("continuar", fails: true), "the stolen key in the item with no number")
    @state.join("keychain").delete
    assert_not @state.join("secret").exist?

    # All deleted, as the steps say: the key of the new line is made as the first one was.
    release_key
    fresh = kept_key
    assert_equal [ fresh.private_to_pem, fresh.public_to_pem, false ], [ state("secret"), public_half, papers_file.exist? ]

    # And with the stolen one put back beside it, before the first release of the line and after.
    @state.join("keychain-2").write(kept.fetch(@state.join("keychain-2")))
    [ [ "v3.0.0" ], [ "v3.0.0", "v3.4.0" ] ].each do |out|
      release(*out)
      %w[continuar trocar].each { assert_match(/O item brain-release-signing-key-2,.*não o usei/m, release_key(it, fails: true)) }
      assert_equal [ fresh.private_to_pem, fresh.public_to_pem, false ], [ state("secret"), public_half, papers_file.exist? ]
    end

    @state.join("keychain-2").delete
    release_key("trocar")
    assert_equal papers_through(fresh, kept_key("-2")), papers_file.binread
  end

  # The line may not have been moved: the paper in the item says which key it comes after.
  test "takes up a numbered key only by a paper from the project's own key" do
    first = released_key
    stranger, other = new_key, new_key
    { "no paper" => "", "a paper from another key" => paper(other, stranger), "a paper to another key" => paper(first, other),
      "a paper the project's key did not sign" => paper(first, stranger, by: other) }.each do |what, text|
      @state.join("keychain-2").write([ "#{stranger.private_to_pem}since 3.0.0\n#{text}" ].pack("m0"))
      %w[continuar trocar].each { assert_includes release_key(it, fails: true), "O item brain-release-signing-key-2,", what }
    end
    assert_equal [ first.private_to_pem, first.public_to_pem, false ], [ state("secret"), public_half, papers_file.exist? ]
  end

  # `gh` shows 30 unless told, and the drafts with evidence are many.
  test "finds the release behind many drafts" do
    released_key
    drafts = Array.new(40) { { tagName: "evidence/pr-#{it}", isDraft: true } }
    @state.join("releases").write(JSON.generate(drafts + [ { tagName: "v3.0.0", isDraft: false } ]))

    release_key("trocar")
    assert papers_file.exist?, "the installed Brains would have no way to the new key"
  end

  # The day it exists, the file is public by definition, so the wrong half in it is the worst thing that can be merged.
  test "the public half of this tree, when it ships, is an Ed25519 public key and nothing else" do
    key = OpenSSL::PKey.generate_key("ED25519")
    assert public_half?(key.public_to_pem)
    [ key.private_to_pem, key.public_to_pem + key.private_to_pem, OpenSSL::PKey.generate_key("X25519").public_to_pem, "" ].each { assert_not public_half?(it) }

    shipped = Rails.root.join(PUBLIC_FILE)
    assert public_half?(shipped.read), "#{PUBLIC_FILE} is not a public Ed25519 key" if shipped.exist?
  end

  test "the papers of this tree, when there are any, lead to its public half" do
    papers = Passages.new(Passages.read(Rails.root.join(Passages::FILE)))

    assert_equal Passages.id(Rails.root.join(PUBLIC_FILE).read), papers.keys.last unless papers.none?
  end

  private
    # What he saw, both streams.
    def release_key(*words, fails: false, ruby: [])
      said, status = Open3.capture2e(environment, RbConfig.ruby, *ruby, @root.join("script/release-key").to_s, *words, unsetenv_others: true)
      assert_equal !fails, status.success?, said
      said.force_encoding("UTF-8")
    end

    # Ctrl-C reaches every program of the terminal's group, once the Mac's stand-in says that it is waiting for him.
    def interrupted_release_key(*words)
      Open3.popen2e(environment, RbConfig.ruby, @root.join("script/release-key").to_s, *words, unsetenv_others: true, pgroup: true) do |input, output, waiter|
        input.close
        Timeout.timeout(30) { sleep 0.05 until @state.join("asking").exist? }
        Process.kill("INT", -waiter.pid)
        said = output.read.force_encoding("UTF-8")
        assert_not waiter.value.success?
        said
      end
    ensure
      @state.join("asking").delete if @state.join("asking").exist?
    end

    def environment = { "PATH" => @root.join("bin").to_s, "LANG" => "C.UTF-8" }
    def release(*tags, draft: false) = @state.join("releases").write(JSON.generate(tags.map { { tagName: it, isDraft: draft } }))

    # The key a release went out with, as the command made it.
    def released_key
      release_key
      release "v3.0.0"
      kept_key
    end

    # What the agent does first after a key was lost or stolen (the checklist): no key, no papers, no secret, and the line moved.
    def begin_new_line
      [ @root.join(PUBLIC_FILE), papers_file, @state.join("secret") ].each(&:delete)
      library = @root.join("lib/brain/updater/passages.rb")
      library.write(library.read.sub('KEYS_SINCE = "3.0.0"', 'KEYS_SINCE = "3.4.0"'))
    end

    def kept_key(number = "") = OpenSSL::PKey.read(state("keychain#{number}").unpack1("m0"))
    def papers_file = @root.join(Passages::FILE)

    def state(name) = @state.join(name).read
    def public_half = @root.join(PUBLIC_FILE).read
    def break_down(part) = @state.join("broken-#{part}").write("")
    def repair(part) = @state.join("broken-#{part}").delete

    def assert_no_key_anywhere
      assert_empty [ @state.join("keychain"), @state.join("secret"), @root.join(PUBLIC_FILE) ].select(&:exist?)
    end

    def public_half?(pem)
      key = OpenSSL::PKey.read(pem)
      key.oid == "ED25519" && key.public_to_pem == pem
    rescue OpenSSL::PKey::PKeyError
      false
    end
end
