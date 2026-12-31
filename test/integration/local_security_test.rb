require "test_helper"
require "open3"

# Local security (spec/01 §8): loopback names only, no foreign Origin, a strict CSP on every response, CSRF on forms.
class LocalSecurityTest < ActionDispatch::IntegrationTest
  WRITE_TOKEN = "local-security-write-token"

  # A file a process with neither session nor token tries to store through Active Storage's routes (#231).
  UPLOAD = "Broa de milho: fubá, ovos e erva-doce.\n"

  # Addresses are built from integers so the data gate sees no dotted address but loopback's own.
  LOOPBACK_BLOCK = IPAddr.new("127.0.0.1").mask(8)
  OTHER_LOOPBACK = (LOOPBACK_BLOCK | 0x010203).to_s           # another address in loopback's /8
  LAN_ADDRESS = IPAddr.new(0xC0A8000A, Socket::AF_INET).to_s     # a private LAN address (192.168/16)
  CONTAINER_ADDRESS = IPAddr.new(0xAC110005, Socket::AF_INET).to_s # a container address on Docker's default bridge

  test "answers loopback names" do
    [ "127.0.0.1", "127.0.0.1:3000", OTHER_LOOPBACK, "localhost", "localhost:3001", "[::1]", "[::1]:3002" ].each do |name|
      get command_probes_path, headers: { "Host" => name }

      assert_response :unauthorized, name
    end
  end

  test "refuses every other host name" do
    [ "evil.example.com", "localhost.evil.example.com", "brain.example.test:3000", LAN_ADDRESS, "0.0.0.0", "[::2]" ].each do |name|
      get command_probes_path, headers: { "Host" => name }

      assert_response :forbidden, name
    end
  end

  test "lets the deploy check reach /up and /release by the container's address" do
    host! "#{CONTAINER_ADDRESS}:5000"

    get "/release"
    assert_response :success
    get "/up"
    assert_response :success
    get command_probes_path
    assert_response :forbidden
  end

  test "allows the preview's own host names only when the preview switch is on" do
    assert_equal [ "localhost", "#{LOOPBACK_BLOCK}/8", "::1" ], Rails.application.config.hosts.map { host_name(it) }

    hosts = hosts_booted_with("BRAIN_PREVIEW" => "1", "BRAIN_PREVIEW_HOSTS" => "brain-preview.example.test")
    assert_equal [ "localhost", "#{LOOPBACK_BLOCK}/8", "::1", "brain-preview.example.test" ], hosts
  end

  test "refuses a foreign Origin" do
    get dev_session_path

    [ "https://evil.example.com", "http://127.0.0.1:4000", "http://localhost", "null", "http://[::1]", "nonsense" ].each do |origin|
      get command_probes_path, headers: { "Origin" => origin }
      assert_response :forbidden, origin

      post command_probes_path, params: { command_probe: { title: "Assar broa" } }, headers: { "Origin" => origin }
      assert_response :forbidden, origin
    end
  end

  test "allows the app's own Origin" do
    get dev_session_path

    [ "http://127.0.0.1", "HTTP://127.0.0.1:80", "https://127.0.0.1" ].each do |origin|
      get command_probes_path, headers: { "Origin" => origin }
      assert_response :success, origin
    end

    host! "localhost:3001"
    get "/up", headers: { "Origin" => "http://localhost:3001" }
    assert_response :success
    get "/up", headers: { "Host" => "[::1]:3002", "Origin" => "http://[::1]:3002" }
    assert_response :success
  end

  test "lets agents call without an Origin" do
    Brain::BearerAuth.with_tokens(WRITE_TOKEN => { scopes: %w[ read write ] }) do
      get command_probes_path(format: :json), headers: { "Authorization" => "Bearer #{WRITE_TOKEN}" }
    end

    assert_response :success
    assert JSON.parse(response.body)["ok"]
  end

  test "sends a strict CSP that allows no inline script" do
    get dev_session_path
    get command_probes_path

    policy = csp_directives
    assert_includes policy["script-src"], "'self'"
    refute_includes policy["script-src"], "'unsafe-inline'"
    refute_includes policy["script-src"], "'unsafe-eval'"
    assert policy["script-src"].any? { it.start_with?("'nonce-") }
    assert_equal [ "'none'" ], policy["frame-ancestors"]
    assert_equal [ "'none'" ], policy["object-src"]
    assert_equal [ "'none'" ], policy["base-uri"]

    nonce = policy["script-src"].find { it.start_with?("'nonce-") }.delete_prefix("'nonce-").delete_suffix("'")
    scripts = css_select("script")
    assert scripts.any?
    scripts.each { assert_equal nonce, it["nonce"], it.to_html }
  end

  # Nothing reports to anywhere, and outside the tests no page carries it (its middleware is the test environment's alone).
  test "lists the writes of plain strings as HTML in the tests, on pages only, and stops none" do
    get dev_session_path
    get root_path
    assert_equal "require-trusted-types-for 'script'", response.headers["content-security-policy-report-only"]
    assert_not_includes response.headers["content-security-policy"], "trusted-types"
    get command_probes_path(format: :json)
    assert_nil response.headers["content-security-policy-report-only"]

    source = File.read(Rails.root.join("config/initializers/content_security_policy.rb"))
    assert_equal [ true ], source.lines.grep(/insert_before.*TrustedTypesReportOnly/).map { it.strip.end_with?("if Rails.env.test?") }
  end

  # What a caller may send: as much as a command declares, to whom Brain knows; an envelope, to anybody else.
  test "refuses a JSON body before it is read, a stranger's over 64 KiB and any over what a command may declare" do
    most, strangers = Brain::Commands::Declaration::BODY_MAX, JsonGuard::STRANGERS_MAX
    token = { "Authorization" => "Bearer #{WRITE_TOKEN}" }

    [ {}, { "Authorization" => "Bearer inventado" }, { "Authorization" => "Basic YTpi" } ].each do |who|
      [ "application/json", "Application/JSON; charset=utf-8", "text/x-json" ].each do |type|
        assert_equal 413, heavy(strangers + 1, type, **who), type
      end
      assert_equal "Este pedido passa de 64 KB, o máximo sem um token que o Brain conheça. Nada dele foi lido: confira o token desta conexão.", response.parsed_body.dig("error", "message")
      assert_not_equal 413, heavy(strangers, "application/json", **who)
    end
    assert_equal 413, heavy(strangers + 1, "text/plain", "Accept" => "application/json")
    assert_equal 413, heavy(strangers + 1, "multipart/form-data; boundary=broa")
    assert_equal 403, heavy(most + 1, "application/json", "Origin" => "https://evil.example.com"), "a foreign page learns nothing more"

    Brain::BearerAuth.with_tokens(WRITE_TOKEN => { scopes: %w[ read write ] }) do
      assert_not_equal 413, heavy(most, "application/json", **token)
      [ "text/x-json", "Application/JSON; charset=utf-8", "application/json" ].each { |type| assert_equal 413, heavy(most + 1, type, **token), type }
      assert_equal({ "ok" => false, "error" => { "code" => "usage", "message" => I18n.t("brain.errors.body_too_large", max: "64 MB") } }, response.parsed_body)
    end

    get dev_session_path
    assert_not_equal 413, heavy(strangers + 1, "application/json"), "the owner's page"
    assert_equal 413, heavy(most + 1, "application/json")
    assert_not_equal 413, heavy(most + 1, "multipart/form-data; boundary=broa"), "a form's files have limits of their own"
    assert_equal 413, heavy(strangers + 1, "application/json", "Authorization" => "Bearer inventado"), "a token that is not one, in the owner's own browser"
  end

  # They would start a program of this computer on whatever arrives, and nothing in Brain reads what they find.
  test "opens no file of the owner's with an image, PDF or video library as it is kept" do
    assert_equal [ :disabled, [], [] ], [ ActiveStorage.variant_processor, ActiveStorage.analyzers, ActiveStorage.previewers ]
  end

  test "sends frame-ancestors 'none' on every response" do
    get "/up"
    assert_frame_ancestors_none
    get "/release"
    assert_frame_ancestors_none
    get command_probes_path
    assert_frame_ancestors_none
    get "/icon.png"
    assert_frame_ancestors_none
    get "/up", headers: { "Origin" => "https://evil.example.com" }
    assert_frame_ancestors_none

    host! "evil.example.com"
    get command_probes_path
    assert_frame_ancestors_none
  end

  test "protects every form against forgery" do
    with_forgery_protection do
      get dev_session_path
      get command_probes_path
      token = css_select("form input[name=authenticity_token]").first&.[]("value")
      assert token.present?

      post command_probes_path, params: { command_probe: { title: "Assar broa" } }
      assert_response :unprocessable_entity

      post command_probes_path, params: { command_probe: { title: "Assar broa" }, authenticity_token: "forjado" }
      assert_response :unprocessable_entity

      post command_probes_path, params: { command_probe: { title: "Assar broa" }, authenticity_token: token }
      assert_redirected_to command_probes_path
    end
  end

  # Active Storage draws no routes (#231): Baixar streams the file through Documents::DownloadsController, and nothing
  # builds a blob URL. With its routes drawn, a process with neither session nor token took the CSRF token from the 401
  # page, created a blob through direct uploads, and wrote the blob's bytes through the disk service.
  test "creates no blob through Active Storage's direct uploads, even with the 401 page's CSRF token" do
    with_forgery_protection do
      get root_path
      assert_response :unauthorized
      token = css_select("meta[name=csrf-token]").first&.[]("content")
      assert token.present?

      assert_no_difference -> { ActiveStorage::Blob.count } do
        post "/rails/active_storage/direct_uploads", as: :json, headers: { "X-CSRF-Token" => token },
          params: { blob: { filename: "receita.txt", byte_size: UPLOAD.bytesize, checksum: checksum_of(UPLOAD), content_type: "text/plain" } }
      end
      assert_response :not_found
    end
  end

  # The disk route takes no authenticity token, only the signed one a direct upload hands out, minted here as
  # DiskService#url_for_direct_upload mints it.
  test "writes no bytes through Active Storage's disk service" do
    key = "receita-#{SecureRandom.hex(8)}"
    token = ActiveStorage.verifier.generate({ key:, content_type: "text/plain", content_length: UPLOAD.bytesize,
      checksum: checksum_of(UPLOAD), service_name: ActiveStorage::Blob.service.name }, expires_in: 5.minutes, purpose: :blob_token)

    with_forgery_protection do
      put "/rails/active_storage/disk/#{token}", params: UPLOAD, headers: { "Content-Type" => "text/plain" }
    end

    assert_response :not_found
    assert_not ActiveStorage::Blob.service.exist?(key)
  end

  private
    # A body said to be that heavy: the guard judges the length the server gives, and reads nothing.
    def heavy(bytes, type, **headers)
      post command_probes_path(format: :json), params: "{}", headers: { "Content-Type" => type, "CONTENT_LENGTH" => bytes.to_s, **headers }
      response.status
    end

    def checksum_of(bytes)
      OpenSSL::Digest::MD5.base64digest(bytes)
    end

    def csp_directives
      response.headers["content-security-policy"].split(";").to_h do |directive|
        name, *sources = directive.split
        [ name, sources ]
      end
    end

    def assert_frame_ancestors_none
      assert_equal [ "'none'" ], csp_directives["frame-ancestors"], "#{request.host} #{request.path} #{response.status}"
    end

    def with_forgery_protection
      before = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      yield
    ensure
      ActionController::Base.allow_forgery_protection = before
    end

    def host_name(host)
      host.is_a?(IPAddr) ? "#{host}/#{host.prefix}".delete_suffix("/32").delete_suffix("/128") : host.to_s
    end

    def hosts_booted_with(env)
      script = 'puts "HOSTS=" + Rails.application.config.hosts.map { it.is_a?(IPAddr) ? "#{it}/#{it.prefix}" : it.to_s }.to_json'
      stdout, stderr, status = Open3.capture3({ "RAILS_ENV" => "test" }.merge(env), "bin/rails", "runner", script, chdir: Rails.root.to_s)
      assert status.success?, stderr

      JSON.parse(stdout[/^HOSTS=(.*)$/, 1]).map { it.delete_suffix("/32").delete_suffix("/128") }
    end
end
