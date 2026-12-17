require "test_helper"

# What `brain auth login` sends the Autorizar page (spec/03 §3, P4-01): every field is checked before the page shows a
# thing, and the browser goes back only to the terminal's loopback listener, built from the checked fields alone.
class AgentAuthorizationTest < ActiveSupport::TestCase
  DIGEST = Digest::SHA256.hexdigest("token-do-terminal")
  STATE = "s" * 43

  test "takes a well-formed request" do
    authorization = request_of(digest: DIGEST, state: STATE, callback_port: "49152", name: "Claude Code")

    assert_predicate authorization, :valid?
    assert_equal "http://127.0.0.1:49152", authorization.loopback_origin
    assert_equal "http://127.0.0.1:49152/callback?state=#{STATE}", authorization.callback_url
    assert_equal "http://127.0.0.1:49152/callback?state=#{STATE}&error=recusado", authorization.callback_url(error: AgentAuthorization::DENIED)
    assert_equal DIGEST.first(8).upcase.insert(4, "-"), authorization.match_code
  end

  test "refuses any field out of shape, and then gives no address to go back to" do
    {
      digest: [ nil, "", "abc", DIGEST.upcase, "#{DIGEST}0", "g" * 64 ],
      state: [ nil, "", "curto", "s" * 31, "s" * 129, "#{"s" * 40}/../", "#{"s" * 40}&x=1", "#{"s" * 40} " ],
      callback_port: [ nil, "", "80", "1023", "65536", "99999", "8790abc", "0x1f90", "-49152", " 49152", "4915.2" ],
      name: [ "x" * (AccessToken::NAME_MAX + 1) ]
    }.each do |field, values|
      values.each do |value|
        authorization = request_of(digest: DIGEST, state: STATE, callback_port: "49152", name: "Terminal").tap { it.public_send("#{field}=", value) }

        assert_not authorization.valid?, "#{field}: #{value.inspect}"
        assert_nil authorization.callback_url, "#{field}: #{value.inspect}"
        assert_nil authorization.loopback_origin, "#{field}: #{value.inspect}"
      end
    end
  end

  test "reads the four fields as text and nothing else" do
    params = ActionController::Parameters.new(digest: DIGEST, state: STATE, callback_port: "49152", name: { a: 1 }, redirect_uri: "http://evil.test/")
    authorization = AgentAuthorization.from(params)

    assert_predicate authorization, :valid?
    assert_nil authorization.name
    assert_nil authorization.label
    assert_equal "http://127.0.0.1:49152/callback?state=#{STATE}", authorization.callback_url
  end

  test "squishes the name a terminal sends, unicode included" do
    assert_equal "Codex do forno", request_of(digest: DIGEST, state: STATE, callback_port: "49152", name: " Codex\u0085 do\u2028forno ").label
  end

  private
    def request_of(**fields)
      AgentAuthorization.new(**fields)
    end
end
