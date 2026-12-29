require "test_helper"

# Outbound only (J-07, spec/01 §7, STYLE "Talking to the outside world"): no code that runs inside Brain opens a
# connection, or shells out to one, outside app/models/outbound*. HTTP client gems count too, so adding one cannot
# route around the gateway. bin/brain and script/ are not scanned: they run outside the app (the CLI talks to the
# Brain it is pointed at; the scripts are the repository's own tooling).
class OutboundOnlyTest < ActiveSupport::TestCase
  ROOTS = %w[ app lib config extensions db ]
  EXTENSIONS = %w[ .rb .rake .erb .jbuilder ]
  GATEWAY = %w[ app/models/outbound.rb app/models/outbound/ ]
  # Code that names the socket classes only to refuse every connection: the throwaway check of a native local extension
  # runs with no network (spec/11 §8 step 2).
  # ...and the allow-rule judge, which names the network programs only to refuse a rule that would grant them (D-09).
  # ...and the phone's port, which calls its own number on 127.0.0.1, a literal, to see whether another program has it before Puma
  # takes it, and says nothing to who answers (ADR-0035 item 2): it runs before Rails, and before Outbound is there.
  REFUSING = %w[ lib/brain/native_extensions/offline.rb app/models/harness/allow_rule.rb lib/brain/phone_port.rb ]

  CONNECTIONS = /
    \bNet::(?:HTTP|HTTPS|FTP|SMTP|IMAP|POP3|Telnet)\b | \brequire\s+["']net\/(?:http|https|ftp|smtp|imap|pop)["'] |
    \bURI\.open\b | \bopen-uri\b | \bOpenURI\b | \bKernel\.open\b |
    \b(?:TCPSocket|UDPSocket|SOCKSSocket|SSLSocket)\b | \bSocket\.(?:tcp|udp|new|getaddrinfo)\b | \bAddrinfo\.(?:tcp|udp)\b |
    \b(?:Faraday|HTTParty|HTTPX|Excon|Typhoeus|RestClient|Patron|Curl|Curb|Mechanize|HTTPClient)\b | \bHTTP\.(?:get|post|put|patch|delete|request)\b |
    \b(?:curl|wget|nc|ncat|ssh|scp|rsync)\b\s
  /x

  test "finds no connection outside Outbound" do
    offences = files.flat_map { |path| offences_in(path.read).map { |line, text| "#{path.relative_path_from(Rails.root)}:#{line}: #{text}" } }

    assert_empty offences, "Talk to the outside world through Outbound (J-07):\n#{offences.join("\n")}"
  end

  test "scans the app's code, and not the gateway" do
    scanned = files.map { |path| path.relative_path_from(Rails.root).to_s }

    assert_includes scanned, "app/controllers/application_controller.rb"
    assert_includes scanned, "app/models/egress_entry.rb"
    assert_includes scanned, "lib/brain/extensions.rb"
    assert_includes scanned, "config/routes.rb"
    assert scanned.none? { |path| path.start_with?("app/models/outbound") }
  end

  test "flags every way to open a connection or shell out to one" do
    [
      "require \"net/http\"", "Net::HTTP.get(URI(url))", "Net::HTTP.start(host, 443) { }", "Net::HTTP::Post.new(uri)",
      "Net::SMTP.start(host)", "URI.open(url).read", "require 'open-uri'", "OpenURI.open_uri(url)", "Kernel.open(\"|curl x\")",
      "TCPSocket.new(host, 80)", "UDPSocket.new", "OpenSSL::SSL::SSLSocket.new(io)", "Socket.tcp(host, 80)",
      "Addrinfo.tcp(host, 80).connect", "Faraday.get(url)", "HTTParty.post(url)", "HTTPX.get(url)", "Excon.get(url)",
      "RestClient.get(url)", "HTTP.get(url)", 'system("curl -s #{url}")', '`curl #{url}`', '%x(wget #{url})',
      "Open3.capture2(\"curl \", url)", "IO.popen([\"wget \", url])", "spawn(\"ssh host\")"
    ].each { |code| assert_equal 1, offences_in(code).size, code }
  end

  test "ignores comments and ordinary words" do
    [
      "# Net::HTTP is forbidden here", "  # curl http://127.0.0.1:3000/up", "uri = URI(url)", "URI.parse(url).host",
      "t(\".curly\")", "socket_path = path", "http_status = 200", "Outbound.request(\"update.check\", url, payload_class: \"none\")",
      "self.ncurses = true", "scope :local, -> { where(classification: \"local\") }"
    ].each { |code| assert_empty offences_in(code), code }
  end

  private
    def files
      ROOTS.flat_map { |root| expand(Rails.root.join(root)) }
        .reject { |path| (GATEWAY + REFUSING).any? { path.relative_path_from(Rails.root).to_s.start_with?(it) } }
    end

    def expand(path)
      if path.directory?
        path.glob("**/*").select { |file| file.file? && EXTENSIONS.include?(file.extname) }
      else
        []
      end
    end

    def offences_in(source)
      source.each_line.with_index(1).filter_map do |text, line|
        [ line, text.strip ] if !text.lstrip.start_with?("#") && text.match?(CONNECTIONS)
      end
    end
end
