require "test_helper"

# Configurações › Agentes' tokens and the Autorizar page `brain auth login` opens (spec/03 §3, P4-01): the owner issues
# and revokes in person; a new token shows once, never cached; Autorizar issues a terminal's token by its digest and sends
# the browser back to the terminal's loopback listener with the state alone. No token, relaying the owner or not, reaches
# any of them.
class AgentTokensTest < ActionDispatch::IntegrationTest
  TERMINAL_TOKEN = "token-que-o-terminal-fez-sozinho-e-guardou"
  DIGEST = Digest::SHA256.hexdigest(TERMINAL_TOKEN)
  STATE = "estado-de-uma-vez-so-0123456789abcdefghij"
  PORT = "49152"
  REQUEST = { digest: DIGEST, state: STATE, callback_port: PORT, name: "Codex no notebook" }.freeze

  setup { get dev_session_path }

  # --- Agentes ------------------------------------------------------------------------------------------------------

  test "issues a token the owner names, read only when he unticks relaying, and shows it once, never cached" do
    post settings_agents_access_tokens_path, params: { access_token: { name: "Claude Code no notebook", relay: "0", write: "0" } }, as: :turbo_stream

    assert_response :success
    issued = AccessToken.sole
    assert_equal [ "Claude Code no notebook", %w[ read ], "agent" ], [ issued.name, issued.scopes, issued.presence ]
    assert_equal "no-store", response.headers["Cache-Control"]
    token = css_select("[data-issued-token] input[type=password]").sole["value"]
    assert_equal issued, AccessToken.authenticate(token)
    assert_equal 1, response.body.scan(token).size
    assert_select "#access_tokens_list tr[data-access-token='Claude Code no notebook']"

    event = issued.events.sole
    assert_equal [ "access_token_issued", "owner", "owner" ], [ event.action, event.presence, event.actor_kind ]
    assert_not_includes event.to_json, token

    get settings_agents_path
    assert_not_includes response.body, token
    assert_select "[data-issued-token]", count: 0
    assert_select "#access_token_form input#access_token_relay[checked]"
    assert_select "#access_token_form input#access_token_write:not([checked])"
  end

  test "gives relaying and writing only when the owner ticks them, and nothing beyond the three scopes" do
    post settings_agents_access_tokens_path, params: { access_token: { name: "Codex", relay: "1", write: "1" }, scopes: %w[ admin ] }, as: :turbo_stream

    assert_equal %w[ read relay write ], AccessToken.sole.scopes
  end

  test "answers a page with the token when Turbo is not there" do
    post settings_agents_access_tokens_path, params: { access_token: { name: "Cursor" } }

    assert_response :created
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select "[data-issued-token=Cursor] input[type=password][value]"
  end

  test "keeps the draft with its error when the name is missing or too long" do
    [ "", "x" * (AccessToken::NAME_MAX + 1) ].each do |name|
      post settings_agents_access_tokens_path, params: { access_token: { name:, relay: "1" } }, as: :turbo_stream

      assert_response :unprocessable_content
      assert_select "#access_token_form #access_token_name_error"
      assert_select "#access_token_form input#access_token_relay[checked]"
    end
    assert_empty AccessToken.all
  end

  test "revokes a token, which the next request with it finds refused" do
    access_token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read ]) }
    reset!

    get commands_path(format: :json), headers: bearer(access_token.token)
    assert_response :success

    get dev_session_path
    delete settings_agents_access_token_path(access_token)
    assert_redirected_to settings_agents_path
    assert_equal I18n.t("configurations.access_tokens.destroy.revoked", name: "“Codex”"), flash[:notice]
    assert_predicate access_token.reload, :revoked?
    assert_equal %w[ access_token_issued access_token_revoked ], access_token.events.order(:id).pluck(:action)

    get commands_path(format: :json), headers: bearer(access_token.token)
    assert_response :unauthorized
    assert_equal "unauthorized", response.parsed_body.dig("error", "code")
  end

  test "lists the live tokens with their scopes, and no revoked or expired one" do
    acting_as(:owner) do
      AccessToken.issue(name: "Codex", scopes: %w[ read relay ])
      AccessToken.issue(name: "Antigo", scopes: %w[ read ]).revoke
      AccessToken.issue(name: "Vencido", scopes: %w[ read ], expires_at: 1.hour.from_now)
    end
    acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 06:00", expires_at: 2.hours.from_now) }

    travel 90.minutes do
      get settings_agents_path
    end

    assert_select "#access_tokens_list tr[data-access-token]", count: 2
    assert_select "tr[data-access-token=Codex] [data-scope]", count: 2
    assert_select "tr[data-access-token=Codex] form[action=?]", settings_agents_access_token_path(AccessToken.find_by!(name: "Codex"))
    assert_select "tr[data-access-token='Auto-sync 06:00'] form", count: 0
    assert_select "tr[data-access-token=Antigo], tr[data-access-token=Vencido]", count: 0
  end

  # --- Autorizar --------------------------------------------------------------------------------------------------

  test "shows the terminal's request with its code, and lets the form go back to that loopback origin only" do
    get new_settings_agents_authorization_path(REQUEST)

    assert_response :success
    assert_select "[data-match-code]", text: DIGEST.first(8).upcase.insert(4, "-")
    assert_select "h2", text: /Codex no notebook/
    assert_select "form[action=?][data-turbo=false] input[type=hidden][name=digest][value=?]", settings_agents_authorization_path, DIGEST
    assert_select "input[type=checkbox][name='scopes[relay]'][checked]"
    assert_select "input[type=checkbox][name='scopes[write]']:not([checked])"
    assert_select "a[href=?]", "http://127.0.0.1:#{PORT}/callback?state=#{STATE}&error=recusado"
    assert_match %r{form-action 'self' http://127\.0\.0\.1:#{PORT}(;|\z)}, response.headers["Content-Security-Policy"]
    assert_not_includes response.body, TERMINAL_TOKEN
  end

  test "keeps every other page's form-action to its own origin" do
    get settings_agents_path

    assert_match(/form-action 'self';/, response.headers["Content-Security-Policy"])
  end

  test "authorizes the terminal by its digest, as the owner, and sends the browser back with the state alone" do
    post settings_agents_authorization_path, params: REQUEST.merge(scopes: { relay: "1", write: "0" })

    assert_response :see_other
    assert_equal "http://127.0.0.1:#{PORT}/callback?state=#{STATE}", response.location
    issued = AccessToken.sole
    assert_equal [ "Codex no notebook", %w[ read relay ], DIGEST ], [ issued.name, issued.scopes, issued.token_digest ]
    assert_equal issued, AccessToken.authenticate(TERMINAL_TOKEN)
    assert_equal [ "owner", "owner" ], issued.events.sole.then { [ it.presence, it.actor_kind ] }
  end

  test "names a nameless terminal's token in plain words" do
    post settings_agents_authorization_path, params: REQUEST.except(:name)

    assert_equal [ I18n.t("configurations.agent_authorizations.create.default_name"), %w[ read ] ], AccessToken.sole.then { [ it.name, it.scopes ] }
  end

  test "issues nothing a second time for the same request" do
    post settings_agents_authorization_path, params: REQUEST
    post settings_agents_authorization_path, params: REQUEST

    assert_response :unprocessable_content
    assert_select "[data-authorization-invalid]", text: I18n.t("configurations.agent_authorizations.invalid.already")
    assert_equal 1, AccessToken.count
  end

  test "issues nothing a second time when two clicks pass the validation together and the unique index stops one" do
    issue = AccessToken.method(:issue)
    # The first click commits between the second's validation and its insert: the second meets the unique index.
    AccessToken.define_singleton_method(:issue) do |**options|
      issue.call(**options)
      raise ActiveRecord::RecordNotUnique, "UNIQUE constraint failed: access_tokens.token_digest"
    end

    post settings_agents_authorization_path, params: REQUEST

    assert_response :unprocessable_content
    assert_select "[data-authorization-invalid]", text: I18n.t("configurations.agent_authorizations.invalid.already")
    assert_nil response.location
    assert_equal DIGEST, AccessToken.sole.token_digest
  ensure
    AccessToken.define_singleton_method(:issue, issue)
  end

  test "issues nothing from a form posted without its authenticity token, on Autorizar or on Agentes" do
    allowed = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    post settings_agents_authorization_path, params: REQUEST.merge(scopes: { relay: "1", write: "1" })
    assert_response :unprocessable_content
    assert_select "[data-authorization-invalid]", count: 0
    assert_nil response.location

    post settings_agents_access_tokens_path, params: { access_token: { name: "Forjado", relay: "1", write: "1" } }, as: :turbo_stream
    assert_response :unprocessable_content
    assert_select "#access_token_form", count: 0
    assert_empty AccessToken.all

    get new_settings_agents_authorization_path(REQUEST)
    authenticity_token = css_select("form[action='#{settings_agents_authorization_path}'] input[name=authenticity_token]").sole["value"]
    post settings_agents_authorization_path, params: REQUEST.merge(authenticity_token:)
    assert_response :see_other
    assert_equal DIGEST, AccessToken.sole.token_digest
  ensure
    ActionController::Base.allow_forgery_protection = allowed
  end

  test "refuses a request out of shape: no form, nothing issued, never a redirect elsewhere" do
    [ { callback_port: "80" }, { callback_port: "8790abc" }, { callback_port: "49152\nX: y" }, { digest: "abc" }, { state: "curto" }, { state: "#{STATE}&x=1" },
      { callback_port: { a: 1 } } ].each do |bad|
      get new_settings_agents_authorization_path(REQUEST.merge(bad))
      assert_response :success, bad.inspect
      assert_select "[data-authorization-invalid]", 1, bad.inspect
      assert_select "form[action=?]", settings_agents_authorization_path, count: 0
      assert_match(/form-action 'self';/, response.headers["Content-Security-Policy"])

      post settings_agents_authorization_path, params: REQUEST.merge(bad)
      assert_response :bad_request, bad.inspect
      assert_nil response.location
    end
    assert_empty AccessToken.all
  end

  test "asks for the owner's session, and refuses every agent token, relaying or not" do
    reset!
    get new_settings_agents_authorization_path(REQUEST)
    assert_response :unauthorized
    post settings_agents_authorization_path, params: REQUEST
    assert_response :unauthorized

    relay = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write relay ]) }
    run = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync", expires_at: 1.hour.from_now) }
    [ relay, run ].each do |access_token|
      [ [ settings_agents_authorization_path, REQUEST.merge(quote: "ok") ], [ settings_agents_access_tokens_path, { access_token: { name: "x", write: "1" }, quote: "ok" } ],
        [ settings_agents_access_token_path(relay), { quote: "ok" } ] ].each do |path, body|
        verb = path.include?("/tokens/") ? :delete : :post
        process verb, "#{path}.json", params: body.to_json, headers: bearer(access_token.token).merge("Content-Type" => "application/json")

        assert_response :forbidden, "#{verb} #{path} with #{access_token.name}"
        assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
      end
    end
    assert_equal 2, AccessToken.count
    assert_not_predicate relay.reload, :revoked?
  end

  private
    def bearer(token)
      { "Authorization" => "Bearer #{token}" }
    end
end
