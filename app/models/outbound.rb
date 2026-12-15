require "net/http"

# The only code that opens a connection to a host outside the machine (J-07, spec/01 §7, STYLE "Talking to the
# outside world"). Every call names a purpose from the closed list; the policy reads the settings and allows or
# refuses it before any byte leaves; and every call, allowed or refused, writes its `EgressEntry`, never its content.
# A loopback destination (Hindsight, LM Studio, a local decider) is classified `local`: nothing leaves the machine,
# so the policy lets it through, and the register still lists it. `memory.server` is Brain's own memory server, the
# Hindsight container on loopback, so it is local only: the policy never lets it reach another host.
module Outbound
  PURPOSES = %w[
    memory.server memory.llm memory.embeddings memory.reranker memory.decider memory.models_catalog
    door.github
    update.check update.download
    install.runtime
    extensions.catalog
  ].freeze

  # `extension.<name>`: a declarative extension's declared `https` hosts (spec/11 §6, R4). The name follows the
  # manifest's (Brain::Extensions::Manifest::NAME).
  EXTENSION_PURPOSE = /\Aextension\.[a-z][a-z0-9_]{1,39}\z/

  METHODS = {
    get: Net::HTTP::Get, head: Net::HTTP::Head, post: Net::HTTP::Post, put: Net::HTTP::Put, patch: Net::HTTP::Patch,
    delete: Net::HTTP::Delete
  }.freeze

  OPEN_TIMEOUT = 5
  READ_TIMEOUT = 30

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
    def request(purpose, url, payload_class:, method: :get, body: nil, headers: {})
      purpose, uri, verb = purpose.to_s, URI(url), METHODS[method]
      raise ArgumentError, "unknown Outbound purpose: #{purpose.inspect}" unless purpose?(purpose)
      raise ArgumentError, "unknown Outbound method: #{method.inspect}" unless verb
      raise ArgumentError, "Outbound needs an http(s) URL with a host" unless uri.is_a?(URI::HTTP) && uri.hostname.present?

      destination = Destination.new(uri)
      refusal = Policy.new.refusal_for(purpose, destination)
      record(purpose, destination, payload_class:, body:, allowed: refusal.nil?)

      if refusal
        raise Refused.new(refusal, purpose:, host: destination.host)
      else
        transmit(uri, verb, body:, headers:)
      end
    end

    private
      # Written before the request goes, so a call that times out or fails is listed too.
      def record(purpose, destination, payload_class:, body:, allowed:)
        EgressEntry.create!(purpose:, host: destination.host, classification: destination.classification, allowed:,
          bytes_out: allowed ? body.to_s.bytesize : 0, payload_class:)
      end

      def transmit(uri, verb, body:, headers:)
        request = verb.new(uri, headers)
        request.body = body if body

        Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == "https", open_timeout: OPEN_TIMEOUT,
          read_timeout: READ_TIMEOUT) { |http| http.request(request) }
      end
  end
end
