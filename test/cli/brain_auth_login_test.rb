require "test_helper"
require "open3"
require "puma"
require "net/http"

# `brain auth login` end to end (spec/03 §3, P4-01): the real CLI, as a child process with a home of its own, against the
# app on a random port; the test plays the owner's browser on the Autorizar page. The token never leaves the terminal:
# the address it prints holds only its digest, the way back only the state, and the saved config is the owner's alone.
class BrainAuthLoginTest < ActiveSupport::TestCase
  CLI = Rails.root.join("bin/brain").to_s

  setup do
    @home = Dir.mktmpdir("brain-auth-login")
  end

  teardown do
    FileUtils.rm_rf(@home)
  end

  test "authorizes the terminal by the owner's click, and keeps the token in a config only the owner reads" do
    with_local_server do |base_url|
      status, out, err = login(base_url, "--name", "Codex no notebook") do |url, code_line|
        browser = OwnerBrowser.new(base_url)
        page = browser.get(url)
        assert_equal "200", page.code
        match = page.body[/data-match-code>([^<]+)</, 1]
        assert_equal code_line.delete_prefix("Código de conferência: "), match

        authorized = browser.post("/configuracoes/agentes/autorizar", form_fields(url).merge("scopes[relay]" => "1"))
        assert_equal "303", authorized.code
        callback = URI(authorized["Location"])
        assert_equal [ "http", "127.0.0.1", "/callback" ], [ callback.scheme, callback.host, callback.path ]
        assert_equal [ [ "state", query_of(url)["state"] ] ], URI.decode_www_form(callback.query)

        # Another local process knocks first: a wrong state and another path are refused, and the terminal keeps waiting.
        assert_equal "400", Net::HTTP.get_response(URI("http://127.0.0.1:#{callback.port}/callback?state=adivinhado")).code
        assert_equal "404", Net::HTTP.get_response(URI("http://127.0.0.1:#{callback.port}/favicon.ico")).code

        back = Net::HTTP.get_response(callback)
        assert_equal "200", back.code
        assert_includes back.body, "Pode fechar esta aba"
      end

      assert status.success?, err
      config_path = File.join(@home, ".config/brain/cli.json")
      config = JSON.parse(File.read(config_path))
      token = config.fetch("token")
      assert_equal base_url, config["url"]
      assert_equal 0o600, File.stat(config_path).mode & 0o777
      assert_equal 0o700, File.stat(File.dirname(config_path)).mode & 0o777
      assert_empty Dir.children(File.dirname(config_path)) - %w[ cli.json ]

      issued = AccessToken.authenticate(token)
      assert_equal [ "Codex no notebook", %w[ read relay ], "agent" ], [ issued.name, issued.scopes, issued.presence ]
      assert_equal "owner", issued.events.sole.presence
      assert_not_includes out + err, token
      assert_equal "200", probe(base_url, token).code
    end
  end

  test "saves nothing when the owner says no" do
    with_local_server do |base_url|
      status, _out, err = login(base_url) do |url, _code_line|
        browser = OwnerBrowser.new(base_url)
        denied = browser.get(url).body[/href="(http:\/\/127\.0\.0\.1:\d+\/callback\?[^"]+)"/, 1]
        assert_equal "200", Net::HTTP.get_response(URI(CGI.unescapeHTML(denied))).code
      end

      assert_equal 4, status.exitstatus, err
      assert_includes err, "recusado"
      assert_not File.exist?(File.join(@home, ".config/brain/cli.json"))
      assert_empty AccessToken.all
    end
  end

  test "saves nothing when nobody answers before the wait runs out" do
    with_local_server do |base_url|
      _out, err, status = Open3.capture3(cli_env(base_url).merge("BRAIN_AUTH_TIMEOUT" => "1"), RbConfig.ruby, "--disable-gems", CLI, "auth", "login", "--no-browser")

      assert_equal 1, status.exitstatus, err
      assert_not File.exist?(File.join(@home, ".config/brain/cli.json"))
    end
  end

  private
    # Runs the CLI, hands the block the address it printed and its code line, and returns its status and output.
    def login(base_url, *args)
      Open3.popen3(cli_env(base_url), RbConfig.ruby, "--disable-gems", CLI, "auth", "login", "--no-browser", *args) do |stdin, stdout, stderr, wait|
        stdin.close
        lines = []
        until (url = lines.find { it.start_with?(base_url) })
          line = stderr.gets or flunk("the CLI ended before printing the address: #{lines.join}")
          lines << line.chomp
        end
        yield url, lines.find { it.start_with?("Código de conferência") }
        [ wait.value, stdout.read, lines.join("\n") + stderr.read ]
      end
    end

    def cli_env(base_url)
      { "HOME" => @home, "BRAIN_URL" => base_url, "BRAIN_TOKEN" => "", "RUBYOPT" => "", "BRAIN_AUTH_TIMEOUT" => "60" }
    end

    def query_of(url)
      URI.decode_www_form(URI(url).query).to_h
    end

    def form_fields(url)
      query_of(url).slice("digest", "state", "callback_port", "name")
    end

    def probe(base_url, token)
      uri = URI("#{base_url}/commands.json")
      Net::HTTP.start(uri.host, uri.port) { it.get(uri.path, "Authorization" => "Bearer #{token}", "Accept" => "application/json") }
    end

    def with_local_server
      server = Puma::Server.new(Rails.application)
      server.add_tcp_listener("127.0.0.1", 0)
      server.run
      yield "http://127.0.0.1:#{server.connected_ports.first}"
    ensure
      server&.stop(true)
    end

    # The owner's browser: his session from the development sign-in, kept as a cookie.
    class OwnerBrowser
      def initialize(base_url)
        @base = URI(base_url)
        @cookie = Net::HTTP.get_response(URI("#{base_url}/dev/session"))["Set-Cookie"].to_s.split(";").first
      end

      def get(url)
        uri = URI(url)
        Net::HTTP.start(uri.host, uri.port) { it.get(uri.request_uri, "Cookie" => @cookie) }
      end

      def post(path, fields)
        Net::HTTP.start(@base.host, @base.port) do |http|
          request = Net::HTTP::Post.new(path, "Cookie" => @cookie)
          request.set_form_data(fields)
          http.request(request)
        end
      end
    end
end
