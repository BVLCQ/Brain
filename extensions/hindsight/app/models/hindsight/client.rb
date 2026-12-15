module Hindsight
  # The client of Hindsight 1.3's HTTP API (P5-02, spec/05 §1–§2): the endpoints P0-05 verified
  # (docs/reports/hindsight.md §3), and the restore of a bank transfer. Every call goes through the extension bridge to
  # Outbound as `memory.server`, a purpose that never leaves this machine, so each call is listed in the egress register
  # with what its body carries, and a server anywhere else is refused before a byte goes.
  #
  # Bodies keep the key order of the P0-05 cassettes, which replay them byte for byte. An id is one path segment,
  # escaped; an id that could step out of it (`/`, `..`) or that carries a control character is refused before anything
  # is sent. Answers are Hindsight's JSON, parsed.
  class Client
    DEFAULT_BASE_URL = "http://127.0.0.1:8890"
    EXTENSION = "hindsight"
    PURPOSE = "memory.server"
    API = "/v1/default"

    # A path separator, a parent step, or a control character: C0, DEL, C1 (U+0085 among them), U+2028 and U+2029.
    UNSAFE_ID = %r{/|\.\.|[\u0000-\u001f\u007f-\u009f\u2028\u2029]}

    # How a call fails on the way: the connection refused or reset, a timeout, a closed socket.
    NETWORK_ERRORS = [ Timeout::Error, SystemCallError, SocketError, IOError ].freeze

    class Error < StandardError; end

    # The server did not answer.
    class Unavailable < Error
      def initialize(reason)
        super(I18n.t("hindsight.client.unavailable", reason:))
      end
    end

    # The server answered with an error, or with something that is not JSON. `detail` is Hindsight's own, when it gave one.
    class Failed < Error
      attr_reader :status, :detail

      def initialize(status:, detail: nil, malformed: false)
        @status, @detail = status, detail
        super(I18n.t(malformed ? "hindsight.client.malformed" : "hindsight.client.failed", status:, detail:))
      end
    end

    # P5-01 passes the port the runtime picked; the default is the Compose default.
    def initialize(base_url: DEFAULT_BASE_URL)
      @base_url = base_url.to_s.delete_suffix("/")
    end

    def health
      get "/health"
    end

    def version
      get "/version"
    end

    # Creates the bank, or updates it: Hindsight's PUT is an upsert.
    def upsert_bank(bank, name:, retain_extraction_mode:, enable_observations:)
      request :put, bank_path(bank), { name:, retain_extraction_mode:, enable_observations: }, payload_class: "metadata"
    end

    # The bank's own overrides of the server's settings.
    def configure_bank(bank, **updates)
      request :patch, "#{bank_path(bank)}/config", { updates: }, payload_class: "metadata"
    end

    # Each item is `{ content:, document_id:, tags: }`, plus any other field Hindsight's retain takes. With `async`, the
    # answer carries the operation's id instead of the finished work.
    def retain(bank, items, async: false)
      request :post, "#{bank_path(bank)}/memories", { items: items.map { retain_item(it) }, async: }, payload_class: "owner_text"
    end

    def stats(bank)
      get "#{bank_path(bank)}/stats"
    end

    def recall(bank, query, budget: "mid", max_tokens: 2048, trace: false)
      request :post, "#{bank_path(bank)}/memories/recall", { query:, budget:, max_tokens:, trace: }, payload_class: "owner_text"
    end

    # The stored document, or nil when the bank does not hold it.
    def document(bank, id)
      get document_path(bank, id)
    rescue Failed => error
      if error.status == 404
        nil
      else
        raise
      end
    end

    # Deletes the document and the memories drawn from it.
    def forget(bank, id)
      request :delete, document_path(bank, id)
    end

    def create_knowledge_bank(bank)
      request :post, "#{API}/knowledge-banks", { bank_id: checked(bank) }, payload_class: "metadata"
    end

    # Each item is `{ document_id:, filename:, text:, tags: }`: reference text, stored verbatim with no extraction.
    def ingest_knowledge(bank, items, async: false)
      request :post, "#{knowledge_path(bank)}/ingest", { items: items.map { knowledge_item(it) }, async: }, payload_class: "owner_text"
    end

    def search_knowledge(bank, query, budget: "mid", enable_reranking: false)
      request :post, "#{knowledge_path(bank)}/search", { query:, budget:, enable_reranking: }, payload_class: "owner_text"
    end

    def forget_knowledge(bank, id)
      request :delete, "#{knowledge_path(bank)}/documents/#{segment(id)}"
    end

    # The bank's settings as a template. It holds no documents: transfer_export does.
    def export_template(bank)
      get "#{bank_path(bank)}/export"
    end

    # Queues an export of the whole bank, documents included, and answers with the operation's id.
    def transfer_export(bank)
      request :post, "#{bank_path(bank)}/transfer/export", {}, payload_class: "none"
    end

    # Restores an exported archive as `target_bank_id`, a bank that must not exist yet: the way back when a server
    # update fails (spec/05 §7). The archive is the owner's memory, uploaded the way Hindsight takes it, as a multipart
    # file; the restore runs as an operation recorded against `bank`.
    def transfer_import(bank, archive, target_bank_id:)
      query = URI.encode_www_form(mode: "restore", target_bank_id: checked(target_bank_id))
      boundary = "brain-#{SecureRandom.hex(16)}"

      call :post, "#{bank_path(bank)}/transfer/import?#{query}", multipart(archive, boundary), payload_class: "owner_text",
        headers: { "Content-Type" => "multipart/form-data; boundary=#{boundary}" }
    end

    private
      def bank_path(bank)
        "#{API}/banks/#{segment(bank)}"
      end

      def document_path(bank, id)
        "#{bank_path(bank)}/documents/#{segment(id)}"
      end

      def knowledge_path(bank)
        "#{API}/knowledge-banks/#{segment(bank)}"
      end

      def segment(id)
        URI.encode_uri_component(checked(id))
      end

      def checked(id)
        if id.is_a?(String) && id.valid_encoding? && id.present? && !UNSAFE_ID.match?(id)
          id
        else
          raise ArgumentError, "unsafe Hindsight id: #{id.inspect}"
        end
      end

      def retain_item(item)
        item = item.to_h.symbolize_keys
        { content: item.fetch(:content), document_id: checked(item.fetch(:document_id)), tags: item.fetch(:tags, []) }
          .merge(item.except(:content, :document_id, :tags))
      end

      def knowledge_item(item)
        item = item.to_h.symbolize_keys
        { document_id: checked(item.fetch(:document_id)), filename: item.fetch(:filename), text: item.fetch(:text), tags: item.fetch(:tags, []) }
          .merge(item.except(:document_id, :filename, :text, :tags))
      end

      def get(path)
        call :get, path, nil, payload_class: "none"
      end

      def request(verb, path, payload = nil, payload_class: "none")
        if payload.nil?
          call verb, path, nil, payload_class:
        else
          call verb, path, JSON.generate(payload), payload_class:, headers: { "Content-Type" => "application/json" }
        end
      end

      def call(verb, path, body, payload_class:, headers: {})
        response = Brain::Extensions.request(EXTENSION, PURPOSE, "#{@base_url}#{path}", payload_class:, method: verb, body:,
          headers: { "Accept" => "application/json" }.merge(headers))

        answer_of(response.code.to_i, response.body)
      rescue *NETWORK_ERRORS => error
        raise Unavailable.new(error.class.name)
      end

      def answer_of(status, body)
        json = JSON.parse(body.to_s)

        if status.between?(200, 299)
          json
        else
          raise Failed.new(status:, detail: (json["detail"] if json.is_a?(Hash)))
        end
      rescue JSON::ParserError
        raise Failed.new(status:, malformed: true)
      end

      def multipart(archive, boundary)
        [
          "--#{boundary}\r\n",
          "Content-Disposition: form-data; name=\"file\"; filename=\"bank.zip\"\r\n",
          "Content-Type: application/zip\r\n\r\n",
          archive,
          "\r\n--#{boundary}--\r\n"
        ].map(&:b).join
      end
  end
end
