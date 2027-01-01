require "net/http"

# The only code that opens a connection to a host outside the machine (J-07, spec/01 §7, STYLE "Talking to the
# outside world"). Every call names a purpose from the closed list; the policy reads the settings and allows or
# refuses it before any byte leaves; and every call, allowed or refused, writes its `EgressEntry`, never its content.
# A loopback destination (Hindsight, LM Studio, a local decider) is classified `local`: nothing leaves the machine,
# so the policy lets it through, and the register still lists it. `memory.server` is the memory server: Brain's own, on
# loopback, or the one other he said yes to (P5-14), at its exact address; `memory.server_test` is the test of one he is
# trying, which carries no text of his. Neither follows a redirect: `request` never does.
module Outbound
  PURPOSES = %w[
    memory.server memory.server_test memory.llm memory.embeddings memory.reranker memory.decider memory.models_catalog
    update.check update.download
    install.runtime
    extensions.catalog extensions.package extensions.repository
  ].freeze

  # `extension.<name>`: an extension's own declared `https` hosts (spec/11 §6, R4; Extension::Network). The name follows the
  # manifest's (Brain::Extensions::Manifest::NAME).
  EXTENSION_PURPOSE = /\Aextension\.[a-z][a-z0-9_]{1,39}\z/

  # Whether a purpose goes to a name somebody gave, which is then judged by where it leads (Address).
  def self.given_name?(purpose) = EXTENSION_PURPOSE.match?(purpose) || purpose == "extensions.repository"

  METHODS = {
    get: Net::HTTP::Get, head: Net::HTTP::Head, post: Net::HTTP::Post, put: Net::HTTP::Put, patch: Net::HTTP::Patch,
    delete: Net::HTTP::Delete
  }.freeze

  # Seconds. A call waits at most this long to connect, and then for each read or write, by default; a caller with a
  # deadline of its own (a recall leg, spec/05 §4) passes a shorter `timeout:`. Each wait is bounded, not the whole call.
  OPEN_TIMEOUT = 5
  READ_TIMEOUT = 30

  REDIRECTS = [ 301, 302, 303, 307, 308 ].freeze
  MAX_REDIRECTS = 3

  # What goes with a redirect to another host: nothing that says who asks, a key above all (R8).
  CARRIED = %w[ accept user-agent ].freeze

  # A redirect chain that does not end.
  class TooManyRedirects < StandardError; end

  # How a call to a host that does not answer as it should fails on the way, for a caller that goes on without it: refused,
  # reset or timed out, a certificate or a handshake that failed, an answer that is no HTTP or cannot be unpacked, and a
  # redirect chain that does not end. A refusal of the policy (Refused) is not one.
  NETWORK_ERRORS = [ Timeout::Error, SystemCallError, SocketError, IOError, OpenSSL::SSL::SSLError, Net::ProtocolError, Net::HTTPBadResponse,
    Net::HTTPHeaderSyntaxError, Zlib::Error, TooManyRedirects ].freeze

  # A body that grew past the limit the caller set, or lines around it with no end (Bounded): the read stops there, so a huge answer never
  # fills the disk or memory.
  class TooLarge < StandardError; end

  # A call still going when the caller's whole deadline passed: each wait has its own timeout, but a slow trickle within it
  # could otherwise last for ever.
  class Overdue < StandardError; end

  # A call the policy refused (F-06 `door_closed`). Nothing left the machine; the register lists the refusal.
  class Refused < Brain::Error::DoorClosed
    attr_reader :reason

    def initialize(reason, purpose:, host:)
      @reason = reason
      super(I18n.t(reason, scope: "outbound.refusals", purpose:, host:), purpose:, host:)
    end
  end

  class << self
    def purpose?(purpose)
      PURPOSES.include?(purpose.to_s) || EXTENSION_PURPOSE.match?(purpose.to_s)
    end

    # Sends one request for the purpose and returns the Net::HTTPResponse, or raises Outbound::Refused. The payload
    # class says what the body carries (EgressEntry::PAYLOAD_CLASSES); the caller declares it, as it knows the data.
    # With `into:` (an IO), a successful response's body is written there as it arrives, never held in memory, and the
    # response comes back with its body unread. With `limit:` the bytes are counted as they arrive and the read stops with
    # TooLarge once they pass it. With `deadline:` (a monotonic clock reading) the whole call, from the question of where the name
    # leads to the last byte, stops with Overdue once the clock passes it. Either one needs `into:`, and holds whatever the answer:
    # one that is no success comes back with its code and headers and its body not read, not even from the connection, and the
    # lines around a body are counted too (Bounded). `timeout:` is the most seconds the call may
    # wait to connect, and then for each read or write. `bearer:` (a callable) is the key the call carries, read once every
    # question is answered, so one taken back while a name was asked does not go. Never inside a transaction: a rollback would take the call's row
    # back from the register (H-06), and a write would hold SQLite's one lock for as long as the host takes to answer.
    def request(purpose, url, payload_class:, method: :get, body: nil, headers: {}, into: nil, limit: nil, deadline: nil, timeout: READ_TIMEOUT, bearer: nil)
      purpose, uri, verb = purpose.to_s, URI(url), METHODS[method]
      raise ArgumentError, "unknown Outbound purpose: #{purpose.inspect}" unless purpose?(purpose)
      raise ArgumentError, "unknown Outbound method: #{method.inspect}" unless verb
      raise ArgumentError, "Outbound needs an http(s) URL with a host" unless uri.is_a?(URI::HTTP) && uri.hostname.present?
      raise ArgumentError, "an Outbound URL carries no user or password" if uri.userinfo
      headers = Headers.plain(headers)
      raise ArgumentError, "an Outbound timeout is a positive number of seconds" unless timeout.is_a?(Numeric) && timeout.positive? && timeout.finite?
      raise ArgumentError, "an Outbound limit or deadline needs an IO to write the answer into" if (limit || deadline) && into.nil?
      raise ArgumentError, "an Outbound call never runs inside a transaction: its egress row must outlive it" if ActiveRecord::Base.current_transaction.open?

      destination = Destination.new(uri)
      refusal = judge(purpose, destination)
      refusal, address, lost = locate(destination, timeout, deadline) if refusal.nil? && given_name?(purpose)
      # The name may have taken seconds to answer, and he may have closed the network or turned the extension off meanwhile.
      refusal = judge(purpose, destination) if address
      headers = Headers.plain(headers.merge("Authorization" => "Bearer #{ActiveRecord::Base.uncached(&bearer)}")) if bearer && refusal.nil? && lost.nil?
      refusal = record(purpose, destination, payload_class:, body:, refusal:, lost:)
      raise lost if lost

      if refusal
        raise Refused.new(refusal, purpose:, host: destination.host)
      else
        transmit(uri, verb, address, body:, headers:, into:, limit:, deadline:, timeout:)
      end
    end

    # A GET that follows redirects by hand, each hop its own call: judged by the policy and written to the register, so
    # a release host that sends the download to a CDN is one more listed, allowed host, and a redirect to `http` or to a
    # host the purpose does not name is refused like any other call.
    def get(purpose, url, payload_class:, headers: {}, into: nil, limit: nil, deadline: nil, timeout: READ_TIMEOUT)
      (MAX_REDIRECTS + 1).times do
        into&.truncate(0)
        into&.rewind
        response = request(purpose, url, payload_class:, headers:, into:, limit:, deadline:, timeout:)
        return response unless REDIRECTS.include?(response.code.to_i) && response["location"].present?

        from, url = URI(url), URI.join(url, response["location"]).to_s
        headers = headers.select { |name, _| CARRIED.include?(name.to_s.downcase) } unless same_origin?(from, URI(url))
      end
      raise TooManyRedirects, "more than #{MAX_REDIRECTS} redirects"
    end

    private
      # Read from the database each time: another thread's change is not in this one's query cache.
      def judge(purpose, destination) = ActiveRecord::Base.uncached { Policy.new.refusal_for(purpose, destination) }

      # Where a name somebody gave leads (Address): the refusal when that is no place on the internet, the address to
      # connect to, or why the name leads nowhere, which the caller hears once the call is in the register, as
      # one that did not leave.
      def locate(destination, timeout, deadline)
        address = within(deadline) { Address.public_of(destination.host, timeout: [ OPEN_TIMEOUT, timeout ].min) }
        [ (:private_address unless address), address ]
      rescue Overdue, *NETWORK_ERRORS => error
        [ nil, nil, error ]
      end

      # The block, given up with Overdue once the deadline passes, wherever it waits: a name, a connection, a handshake, a line or a body.
      def within(deadline, &)
        return yield unless deadline

        left = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
        raise Overdue, "the deadline passed before the call" unless left.positive?

        Timeout.timeout(left, Overdue, "the call was still going past its deadline", &)
      end

      def same_origin?(*uris) = uris.map { [ it.scheme, it.host&.downcase, it.port ] }.uniq.one?

      def stream(response, into, limit)
        raise TooLarge, "the answer is larger than #{limit} bytes" if limit && response["content-length"].to_i > limit

        received = 0
        response.read_body do |chunk|
          received += chunk.bytesize
          raise TooLarge, "the answer is larger than #{limit} bytes" if limit && received > limit

          into.write(chunk)
        end
      end

      # Written before the request goes, so a call that times out or fails is listed too. The register is written even
      # inside a read that writes nothing else (Commandable runs a token's read under `while_preventing_writes`): a recall
      # an agent reads still reaches the memory server, and every call is listed (J-07). Only this row is let through.
      #
      # Judged once more in the same write, and answers the refusal, or nil: a choice of his that closes the purpose is a write too, and there
      # is one at a time. So a call is in the register before his choice, and on its way, or it does not go.
      def record(purpose, destination, payload_class:, body:, refusal:, lost:)
        ActiveRecord::Base.while_preventing_writes(false) do
          EgressEntry.transaction do
            refusal ||= judge(purpose, destination) unless lost
            allowed = refusal.nil? && lost.nil?
            EgressEntry.create!(purpose:, host: destination.host, classification: destination.classification, allowed:,
              bytes_out: allowed ? body.to_s.bytesize : 0, payload_class:)
            refusal
          end
        end
      end

      # With an `address`, the connection is to it and to nothing in between, the name staying what the certificate is asked for. Nor does a
      # plain `http` one pass by a proxy of the environment, which would read all of it, the key too. Over `https` a proxy is asked to
      # open the way to the host (CONNECT), and sees its name and port alone.
      def transmit(uri, verb, address, body:, headers:, into:, limit:, deadline:, timeout:)
        request = verb.new(uri, headers)
        request.body = body if body

        within(deadline) do
          catch do |unread|
            Net::HTTP.start(uri.hostname, uri.port, (:ENV unless address || uri.scheme == "http"), ipaddr: address, use_ssl: uri.scheme == "https", open_timeout: [ OPEN_TIMEOUT, timeout ].min,
              read_timeout: timeout, write_timeout: timeout) do |http|
              http.extend(Bounded) if limit || deadline
              next http.request(request) unless into

              http.request(request) do |response|
                if response.is_a?(Net::HTTPSuccess)
                  stream(response, into, limit)
                elsif limit || deadline
                  # Leaving by here closes the connection with the body still in it; going on would read it all.
                  throw unread, response
                end
              end
            end
          end
        end
      end
  end
end
