require "test_helper"

# The host in the address is not the only one of a request (P7-03b): no caller names another in its headers, for any purpose.
class Outbound::HeadersTest < ActiveSupport::TestCase
  SAID = "outra.example"
  URL = "http://127.0.0.1:8890/a"

  CLOSED = %w[ Host HOST host hOsT HTTP-Host Original-Host Host-Override Forwarded Forwarded-Host forwarded_host Forwarded-For X-Forwarded x_forwarded X-Forwarded-Host X_Forwarded_Host x-forwarded-for X-Forwarded-Proto X-Forwarded-Server X-Host X-HTTP-Host-Override X-Original-Host X-Original-URL X-Rewrite-URL X-Real-IP
    Via Alt-Used Proxy-Authorization Proxy_Authorization Proxy-Connection Connection Keep-Alive Upgrade TE Trailer Transfer-Encoding transfer_encoding Content-Length Expect HTTP2-Settings ].freeze

  test "refuses a host, a proxy and what the connection writes, in any case and spelling, says the name alone, and sends and lists nothing" do
    sent = stub_request(:any, /.*/)
    unread = [ ":authority", "Host ", " Host", "Host:", "Ho st", "Host\t", "Host\r\nX", "Host\0", "Høst", "" ]
    spelled = CLOSED.flat_map { |name| [ { name => SAID }, { name.to_sym => SAID }, [ [ name, SAID ] ], { "Accept" => "a", name => SAID } ] } + unread.map { { it => SAID } }
    several = [ { "Host" => [ SAID ] }, { "Accept" => [ "a", "b" ] }, { "Accept" => nil }, { "Accept" => 1 }, { "Accept" => "a", "accept" => SAID }, { "X-Pedido" => "1", :x_pedido => SAID }, [ [ "Accept", "a" ], [ "Accept", SAID ] ] ]

    assert_no_difference -> { EgressEntry.count } do
      (spelled + several).each do |headers|
        error = assert_raises(ArgumentError, headers.inspect) { Outbound.request("memory.embeddings", URL, payload_class: "none", headers:) }
        assert_not_includes error.message, SAID
      end
    end
    assert_not_requested sent
    assert_match(/the header x-forwarded-host/, assert_raises(ArgumentError) { Outbound::Headers.plain(X_Forwarded_Host: SAID) }.message)
  end

  test "lets through what a service asks for" do
    headers = { "Accept" => "application/json", :Authorization => "Bearer chave-demo", "User-Agent" => "Brain", "Content-Type" => "application/json", "X-Api-Version" => "2", "Idempotency-Key" => "a", "X-Ghost" => "b", "If-None-Match" => "\"c\"" }
    stub_request(:get, URL)
    Outbound.request("memory.embeddings", URL, payload_class: "none", headers:)
    assert_requested :get, URL, headers: headers.transform_keys(&:to_s)
    assert_empty Outbound::Headers.plain({})
  end

  test "sends the very text it judged" do
    value = +"a"
    plain = Outbound::Headers.plain("Accept" => value)
    value << "\r\nHost: #{SAID}"
    assert_equal({ "Accept" => "a" }, plain)
  end
end
