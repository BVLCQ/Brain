require "test_helper"
require "open3"

# script/release-key, the owner's one step for signing (B-18, P8-12a), run as he runs it with a stand-in for `gh` and one for
# `security`, the only programs in its PATH. Each writes down the arguments it got and keeps what it was given in a folder.
class ReleaseKeyTest < ActiveSupport::TestCase
  PUBLIC_FILE = "config/release_signing_key.pem"
  FAKES = {
    "gh" => <<~'RUBY',
      case ARGV.first(2)
      when %w[secret list]
        abort "not logged in" if broken?("gh-list")
        puts JSON.generate(File.exist?(at("secret")) ? [ { name: "RELEASE_SIGNING_KEY" } ] : [ { name: "BRAIN_PRIVATE_TERMS" } ])
      when %w[release list] then puts(File.exist?(at("released")) ? '[{"tagName":"v3.0.0"}]' : "[]")
      when %w[secret set]
        given = STDIN.read
        abort "refused #{given}" if broken?("gh-set")
        File.write(at("secret"), given)
      else abort "unknown"
      end
    RUBY
    "security" => <<~'RUBY'
      arguments = ARGV == %w[-i] ? Shellwords.split(STDIN.gets) : ARGV
      abort "wrong item" unless arguments.each_cons(4).include?(%w[-a BVLCQ/Brain -s brain-release-signing-key])
      item = at("keychain")
      exit 36 if broken?("security-locked")
      case arguments.first
      when "add-generic-password"
        exit 45 if File.exist?(item) || broken?("security-add")
        abort "any program could read it" unless arguments.each_cons(2).include?([ "-T", "" ])
        File.write(item, arguments.last)
      when "find-generic-password"
        exit 44 unless File.exist?(item)
        exit 128 if arguments.last == "-w" && broken?("security-read")
        puts arguments.last == "-w" ? File.read(item) : "keychain: login"
      when "delete-generic-password" then File.delete(item)
      end
    RUBY
  }.freeze

  setup do
    @root = Pathname(Dir.mktmpdir("release-key-"))
    @state = @root.join("state").tap(&:mkpath)
    %w[script config bin].each { @root.join(it).mkpath }
    FileUtils.cp Rails.root.join("script/release-key"), @root.join("script")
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
    assert_equal [ "ED25519", key.private_to_pem ], [ key.oid, state("keychain").unpack1("m0") ]
    assert_equal key.public_to_pem, public_half
    assert_match(/1 de 3.*Chaves.*2 de 3.*GitHub.*3 de 3.*#{PUBLIC_FILE}.*Não apague o item das Chaves/m, said)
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

  test "continues from the copy, with the same key, wherever it stopped" do
    break_down "gh-set"
    release_key(fails: true)
    assert_not @root.join(PUBLIC_FILE).exist?, "the public half ships only once GitHub can sign"
    copy = state("keychain")
    repair "gh-set"

    release_key("continuar")
    @state.join("secret").delete
    @state.join("released").write("")
    release_key("continuar")

    assert_equal copy, state("keychain")
    assert_equal copy.unpack1("m0"), state("secret")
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
    @state.join("released").write("")

    assert_includes release_key("continuar", fails: true), "chame o agente"
    assert_equal another, public_half
  end

  test "changes the key only by the clear word, and never once a release holds the old one" do
    release_key
    old = [ state("keychain"), state("secret"), public_half ]
    assert_includes release_key("outra", fails: true), "Não conheço"
    @state.join("released").write("")
    assert_includes release_key("trocar", fails: true), "Os Brains instalados"
    assert_equal old, [ state("keychain"), state("secret"), public_half ]
    @state.join("released").delete

    release_key("trocar")

    assert_not_includes old, state("secret")
    assert_equal [ state("secret"), OpenSSL::PKey.read(state("secret")).public_to_pem ], [ state("keychain").unpack1("m0"), public_half ]
  end

  # The day it exists, the file is public by definition, so the wrong half in it is the worst thing that can be merged.
  test "the public half of this tree, when it ships, is an Ed25519 public key and nothing else" do
    key = OpenSSL::PKey.generate_key("ED25519")
    assert public_half?(key.public_to_pem)
    [ key.private_to_pem, key.public_to_pem + key.private_to_pem, OpenSSL::PKey.generate_key("X25519").public_to_pem, "" ].each { assert_not public_half?(it) }

    shipped = Rails.root.join(PUBLIC_FILE)
    assert public_half?(shipped.read), "#{PUBLIC_FILE} is not a public Ed25519 key" if shipped.exist?
  end

  private
    # What he saw, both streams.
    def release_key(*words, fails: false)
      said, status = Open3.capture2e({ "PATH" => @root.join("bin").to_s, "LANG" => "C.UTF-8" }, RbConfig.ruby, @root.join("script/release-key").to_s, *words, unsetenv_others: true)
      assert_equal !fails, status.success?, said
      said.force_encoding("UTF-8")
    end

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
