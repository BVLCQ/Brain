require "test_helper"

class AccessTokenTest < ActiveSupport::TestCase
  setup { Current.presence = "owner" }

  test "issues a token stored only as its digest" do
    access_token = AccessToken.issue(harness: harnesses(:claude_code), scopes: %w[ read relay ])

    assert_predicate access_token.token, :present?
    assert_equal Digest::SHA256.hexdigest(access_token.token), access_token.reload.token_digest
    assert_not_includes AccessToken.column_names, "token"
    assert_nil AccessToken.find(access_token.id).token
  end

  test "records the issue without the token" do
    access_token = AccessToken.issue(harness: harnesses(:claude_code), scopes: %w[ read ])
    event = access_token.events.sole

    assert_equal "access_token_issued", event.action
    assert_equal({ "scopes" => %w[ read ], "harness" => "claude-code" }, event.particulars)
    assert_not_includes event.to_json, access_token.token
  end

  test "authenticates by the token" do
    access_token = AccessToken.issue(scopes: %w[ read write ])

    assert_equal access_token, AccessToken.authenticate(access_token.token)
    assert_nil AccessToken.authenticate("#{access_token.token}x")
    assert_nil AccessToken.authenticate(nil)
    assert_nil AccessToken.authenticate("")
  end

  test "stops authenticating once revoked" do
    access_token = AccessToken.issue(scopes: %w[ read ])
    token = access_token.token
    access_token.revoke

    assert_predicate access_token, :revoked?
    assert_nil AccessToken.authenticate(token)
    assert_equal "access_token_revoked", access_token.events.order(:id).last.action
  end

  test "stops authenticating once expired" do
    access_token = AccessToken.issue(scopes: %w[ read ], expires_at: 1.hour.from_now)

    travel 2.hours do
      assert_nil AccessToken.authenticate(access_token.token)
    end
  end

  test "refuses to issue or revoke a token while nobody is present" do
    access_token = AccessToken.issue(scopes: %w[ read ])
    Current.presence = "unattended"

    assert_raises(Brain::Error::ForbiddenPresence) { AccessToken.issue(scopes: %w[ read ]) }
    assert_raises(Brain::Error::ForbiddenPresence) { access_token.revoke }
    assert_equal [ access_token ], AccessToken.all
    assert_not_predicate access_token.reload, :revoked?
  end

  test "accepts only the read, write and relay scopes" do
    assert AccessToken.new(scopes: %w[ read write relay ]).valid?

    [ [], %w[ admin ], %w[ read admin ], "read" ].each do |scopes|
      assert_not AccessToken.new(scopes:).valid?, scopes.inspect
    end
  end

  test "answers whether a scope is allowed" do
    access_token = AccessToken.issue(scopes: %w[ read relay ])

    assert access_token.allows?(:relay)
    assert_not access_token.allows?("write")
  end

  test "never shows the digest" do
    access_token = AccessToken.issue(scopes: %w[ read ])

    assert_not_includes access_token.inspect, access_token.token_digest
    assert_not_includes access_token.to_json, access_token.token_digest
  end
end
