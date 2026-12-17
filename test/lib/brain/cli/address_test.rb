require "test_helper"

# Where the CLI may send its token (spec/01 §7, the Outbound rule; P4-02): plain http only to this computer, https
# anywhere else, and never an address that carries a password, which is never printed back either.
class Brain::Cli::AddressTest < ActiveSupport::TestCase
  Address = Brain::Cli::Address
  # Another address of the loopback block than 127.0.0.1, and one of a private network, built rather than written: the
  # data gate allows no other literal IPv4 address in the repository.
  LOOPBACK = IPAddr.new((127 << 24) + 42, Socket::AF_INET).to_s
  PRIVATE = IPAddr.new((192 << 24) + (168 << 16) + 10, Socket::AF_INET).to_s

  test "takes http on loopback, and https anywhere" do
    assert_equal "http://127.0.0.1:8790", Address.check("http://127.0.0.1:8790/")
    assert_equal "http://#{LOOPBACK}:3000", Address.check("http://#{LOOPBACK}:3000")
    assert_equal "http://localhost:3000", Address.check("http://LOCALHOST:3000").downcase
    assert_equal "http://[::1]:3000", Address.check("http://[::1]:3000")
    assert_equal "https://brain.exemplo.test", Address.check("https://brain.exemplo.test")
  end

  test "refuses http to any other host, the local network's included" do
    [ "http://#{PRIVATE}:8790", "http://[fd00::10]:8790", "http://brain.exemplo.test", "http://0.0.0.0:3000", "http://127.0.0.1.nip.io" ].each do |url|
      failure = assert_raises(Brain::Cli::Failure) { Address.check(url) }
      assert_equal "usage", failure.code
      assert_match(/https/, failure.message)
    end
  end

  test "refuses another scheme, no host, a query or a fragment" do
    [ "ftp://127.0.0.1", "127.0.0.1:8790", "http://", "http://127.0.0.1/?a=1", "http://127.0.0.1/#x", "isto não é endereço" ].each do |url|
      assert_raises(Brain::Cli::Failure, url) { Address.check(url) }
    end
  end

  test "names only the scheme, host and port of an address it refuses, never its path or query" do
    failure = assert_raises(Brain::Cli::Failure) { Address.check("http://127.0.0.1:3000/x?token=segredo-na-consulta") }
    assert_includes failure.message, "(http://127.0.0.1:3000)"
    assert_no_match(/segredo|token=/, failure.message)

    failure = assert_raises(Brain::Cli::Failure) { Address.check("http://brain.exemplo.test/segredo-no-caminho") }
    assert_includes failure.message, "(http://brain.exemplo.test:80)"
    assert_no_match(/segredo/, failure.message)
  end

  test "refuses an address with a user or a password, without printing it" do
    failure = assert_raises(Brain::Cli::Failure) { Address.check("https://voce:senha-secreta@brain.exemplo.test") }

    assert_no_match(/senha-secreta/, failure.message)
  end
end
