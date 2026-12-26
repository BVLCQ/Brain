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
    assert_equal({ "name" => "Claude Code", "scopes" => %w[ read ], "presence" => "agent", "harness" => "claude-code" }, event.particulars)
    assert_not_includes event.to_json, access_token.token
  end

  test "tells the one made at Outro agente by what its issue recorded, and no other" do
    other = AccessToken.issue(name: "Forno", scopes: %w[ read ], origin: "outro")
    AccessToken.issue(name: "Forno", scopes: %w[ read ])
    AccessToken.issue(harness: harnesses(:claude_code), scopes: %w[ read ])

    assert_equal "outro", other.events.sole.particulars["origin"]
    assert_equal [ other ], AccessToken.for_other_agent
  end

  test "authenticates by the token" do
    access_token = AccessToken.issue(name: "Forno", scopes: %w[ read write ])

    assert_equal access_token, AccessToken.authenticate(access_token.token)
    assert_nil AccessToken.authenticate("#{access_token.token}x")
    assert_nil AccessToken.authenticate(nil)
    assert_nil AccessToken.authenticate("")
  end

  test "stops authenticating once revoked" do
    access_token = AccessToken.issue(name: "Forno", scopes: %w[ read ])
    token = access_token.token
    access_token.revoke

    assert_predicate access_token, :revoked?
    assert_nil AccessToken.authenticate(token)
    assert_equal "access_token_revoked", access_token.events.order(:id).last.action
  end

  test "stops authenticating once expired" do
    access_token = AccessToken.issue(name: "Forno", scopes: %w[ read ], expires_at: 1.hour.from_now)

    travel 2.hours do
      assert_nil AccessToken.authenticate(access_token.token)
    end
  end

  test "refuses to issue or revoke a token while nobody is present" do
    access_token = AccessToken.issue(name: "Forno", scopes: %w[ read ])
    Current.presence = "unattended"

    assert_raises(Brain::Error::ForbiddenPresence) { AccessToken.issue(name: "Forno", scopes: %w[ read ]) }
    assert_raises(Brain::Error::ForbiddenPresence) { access_token.revoke }
    assert_equal [ access_token ], AccessToken.all
    assert_not_predicate access_token.reload, :revoked?
  end

  test "accepts only the read, write and relay scopes" do
    assert AccessToken.new(name: "Forno", token_digest: AccessToken.digest("t"), scopes: %w[ read write relay ]).valid?

    [ [], %w[ admin ], %w[ read admin ], "read" ].each do |scopes|
      assert_not AccessToken.new(name: "Forno", token_digest: AccessToken.digest("t"), scopes:).valid?, scopes.inspect
    end
  end

  test "answers whether a scope is allowed" do
    access_token = AccessToken.issue(name: "Forno", scopes: %w[ read relay ])

    assert access_token.allows?(:relay)
    assert_not access_token.allows?("write")
  end

  test "never shows the digest" do
    access_token = AccessToken.issue(name: "Forno", scopes: %w[ read ])

    assert_not_includes access_token.inspect, access_token.token_digest
    assert_not_includes access_token.to_json, access_token.token_digest
  end

  # --- P4-01: who issues, by what, and who the token speaks as ----------------------------------------------------

  test "issues a terminal's token by its digest, so the token never reaches Brain" do
    token = SecureRandom.urlsafe_base64(32)
    access_token = AccessToken.issue(name: "Terminal", scopes: %w[ read ], digest: AccessToken.digest(token))

    assert_nil access_token.token
    assert_equal access_token, AccessToken.authenticate(token)
    assert_not_includes access_token.events.sole.to_json, token
  end

  test "refuses a digest that is not a SHA-256 in hex" do
    [ "abc", "Z" * 64, AccessToken.digest("t").upcase, "#{AccessToken.digest("t")}0" ].each do |digest|
      assert_raises(ActiveRecord::RecordInvalid, digest) { AccessToken.issue(name: "Terminal", scopes: %w[ read ], digest:) }
    end
  end

  test "lets only the owner in person issue a token: never an agent, a relay, an extension or the system" do
    { agent: "agent", relay: "relay", unattended: "unattended", system: "system" }.each do |who, voice|
      Current.reset
      acting_as(who) do
        assert_equal voice, Current.voice
        error = assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { AccessToken.issue(name: "Forno", scopes: %w[ read write relay ]) }
        assert_equal I18n.t("access_tokens.refusals.voice"), error.message
      end
    end
    Current.set(presence: "agent", actor_kind: "extension", actor_name: "batches") do
      assert_raises(Brain::Error::ForbiddenPresence) { AccessToken.issue(name: "Forno", scopes: %w[ read ]) }
    end

    assert_empty AccessToken.all
  end

  test "lets the owner and the system revoke, and nobody else" do
    access_token = AccessToken.issue(name: "Forno", scopes: %w[ read ])

    %i[ agent relay unattended ].each do |who|
      Current.reset
      acting_as(who) { assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { access_token.revoke } }
    end
    assert_not_predicate access_token.reload, :revoked?

    Current.reset
    acting_as(:system) { access_token.revoke }
    assert_predicate access_token.reload, :revoked?
  end

  test "gives an Auto-sync run an unattended token that reads and writes, never relays, and expires" do
    Current.reset
    access_token = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 06:00", expires_at: 2.hours.from_now) }

    assert_equal [ "unattended", %w[ read write ], "Auto-sync 06:00" ], [ access_token.presence, access_token.scopes, access_token.signer ]
    assert_equal access_token, AccessToken.authenticate(access_token.token)
    travel 3.hours do
      assert_nil AccessToken.authenticate(access_token.token)
      assert_predicate access_token, :expired?
    end
  end

  test "refuses a run token from anyone but the system, past its lifetime or with no expiry" do
    assert_raises(Brain::Error::ForbiddenPresence) { AccessToken.issue_run(name: "Auto-sync", expires_at: 1.hour.from_now) }

    Current.reset
    acting_as(:system) do
      [ nil, AccessToken::RUN_LIFETIME.from_now + 1.minute ].each do |expires_at|
        error = assert_raises(ActiveRecord::RecordInvalid) { AccessToken.issue_run(name: "Auto-sync", expires_at:) }
        assert_includes error.record.errors.details[:expires_at], { error: :run_lifetime, hours: 4 }
        assert_includes error.record.errors[:expires_at], "Um token do Auto-sync vale no máximo 4 horas."
      end
    end
    assert_empty AccessToken.all
  end

  test "revokes the run tokens of runs nobody runs, and keeps one whose run holds its lock" do
    Current.reset
    ended = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync run-#{runs(:succeeded_demo).id}", expires_at: 1.hour.from_now) }
    crashed = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync run-#{runs(:between_steps_demo).id}", expires_at: 1.hour.from_now) }
    unlinked = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 06:00", expires_at: 1.hour.from_now) }
    running = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync run-#{runs(:queued_demo).id}", expires_at: 1.hour.from_now) }

    Dir.mktmpdir do |data|
      previous, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], data
      Run::Lock.hold(runs(:queued_demo)) { AccessToken.revoke_ended_run_tokens }
    ensure
      ENV["BRAIN_DATA_DIR"] = previous
    end

    assert_predicate ended.reload, :revoked?
    assert_predicate crashed.reload, :revoked?, "an interrupted run's token is nobody's to use"
    assert_not_predicate unlinked.reload, :revoked?, "a token no name ties to a run is left to its expiry"
    assert_not_predicate running.reload, :revoked?
    assert_nil AccessToken.authenticate(ended.token), "revoked: it lets nobody in now"
  end

  test "never lets an unattended token relay the owner" do
    access_token = AccessToken.new(name: "Auto-sync", presence: "unattended", scopes: %w[ read write relay ], expires_at: 1.hour.from_now)

    assert_not access_token.valid?
    assert_includes access_token.errors.details[:scopes], { error: :relay_unattended }
    assert_not AccessToken.new(name: "Forno", presence: "owner", scopes: %w[ read ]).valid?, "a token never speaks as the owner"
  end

  test "signs with its harness's slug, else its own name" do
    assert_equal "claude-code", AccessToken.issue(harness: harnesses(:claude_code), scopes: %w[ read ]).signer
    assert_equal "Codex no notebook", AccessToken.issue(name: "  Codex   no notebook ", scopes: %w[ read ]).signer
  end

  test "needs a name, at most eighty characters" do
    [ "", "   ", "x" * (AccessToken::NAME_MAX + 1) ].each do |name|
      assert_raises(ActiveRecord::RecordInvalid, name.inspect) { AccessToken.issue(name:, scopes: %w[ read ]) }
    end
    assert AccessToken.issue(name: "ç" * AccessToken::NAME_MAX, scopes: %w[ read ])
  end

  test "notes a use at most once in its granularity" do
    access_token = AccessToken.issue(name: "Forno", scopes: %w[ read ])

    freeze_time do
      access_token.note_use
      assert_equal Time.current, access_token.reload.last_used_at

      travel AccessToken::USE_GRANULARITY - 1.second
      access_token.note_use
      assert_equal AccessToken::USE_GRANULARITY - 1.second, Time.current - access_token.reload.last_used_at

      travel 2.seconds
      access_token.note_use
      assert_equal Time.current, access_token.reload.last_used_at
    end
  end
end
