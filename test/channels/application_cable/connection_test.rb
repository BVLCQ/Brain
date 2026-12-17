require "test_helper"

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
