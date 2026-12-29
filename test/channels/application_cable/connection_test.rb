require "test_helper"
require "support/phone_door"

# The live updates' socket (E-13, spec/01 §8) opens on the owner's session and on nothing else: an agent's token, a
# token in the address, a session the launcher's code never opened or no session at all is refused before any stream
# is subscribed.
class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  test "connects on the owner's session" do
    connect session: { owner: true }

    assert connection
  end

  test "refuses a client with no session" do
    assert_reject_connection { connect }
  end

  test "refuses a session the owner never opened" do
    assert_reject_connection { connect session: { other: "value" } }
    assert_reject_connection { connect session: { owner: "true" } }
  end

  test "refuses an agent's valid token, in the header or in the address" do
    token = acting_as(:owner) { AccessToken.issue(name: "Claude Code", scopes: %w[ read write relay ]) }.token
    assert AccessToken.authenticate(token), "the token is valid for the command layer"

    assert_reject_connection { connect headers: { "Authorization" => "Bearer #{token}" } }
    assert_reject_connection { connect "/cable?token=#{token}" }
    assert_reject_connection { connect params: { access_token: token } }
  end
end

# At the phone's door (ADR-0035 items 3 and 11): a device's that is in, never the computer's session, and closed with the access.
class ApplicationCable::PhoneConnectionTest < ActionCable::Connection::TestCase
  include PhoneDoor
  tests ApplicationCable::Connection

  setup { open_way; @device = authorized.last }

  test "opens to a phone that is in, whatever session of the computer's comes with it" do
    connect env: arriving(@device)
    assert_equal @device.id, connection.phone

    @device.session_ends_at = 1.second.ago
    [ nil, @device ].each { |who| assert_reject_connection { connect session: { owner: true }, env: arriving(who) } }
  end

  test "taking the phone away, and closing the way, close its socket at once" do
    disconnected = [ { "type" => "disconnect", "reconnect" => false } ]
    assert_equal disconnected, capture_broadcasts("action_cable/#{@device.id}") { in_person { @device.take_away } }

    other = authorized.last
    assert_equal disconnected, capture_broadcasts("action_cable/#{other.id}") { in_person { Phone::Way.turn_off } }
  end

  test "the heartbeat closes one whose time or whose way ended with nobody there to close it" do
    connect env: arriving(@device)
    closed = []
    connection.define_singleton_method(:close) { |**said| closed << said }
    connection.define_singleton_method(:transmit) { |*| }

    connection.beat
    assert_empty closed
    @device.update_columns(session_ends_at: 1.second.ago)
    connection.beat
    @device.update_columns(session_ends_at: 1.day.from_now)
    FileUtils.rm_f(Phone::Way.path)
    connection.beat
    assert_equal [ { reason: "remote", reconnect: false } ] * 2, closed
  end

  private
    def arriving(device) = { PhonePortGuard::VISIT => Phone::Door::Visit.new(nil, device) }
end
