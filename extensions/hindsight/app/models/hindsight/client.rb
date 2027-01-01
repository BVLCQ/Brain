module Hindsight
  # The client of Hindsight 1.3's HTTP API (P5-02, spec/05 §1–§2): the endpoints P0-05 verified
  # (docs/reports/hindsight.md §3), and the restore of a bank transfer. Reflect and the mental models (P5-07) speak the
  # wire Brain 2's client spoke, audited on Hindsight 1.2.0 (create 200, a duplicate 409, refresh and delete 200); no
  # 1.3 recording holds them yet, so the fake Hindsight answers them in those shapes. Every call goes through the
  # extension bridge to Outbound as `memory.server`, so each call is listed in the egress register with what its body
  # carries, and any server but Brain's own, or the one the owner said yes to (P5-14), is refused before a byte goes. The
  # key such a server asks for is the Core's to put in: no call here has one. No redirect is followed. Nobody vouches for what such a server
  # answers: an answer is read up to a limit, and of an error only its number is kept, never its words, which may repeat the key.
  #
  # Bodies keep the key order of the P0-05 cassettes, which replay them byte for byte. An id is one path segment,
  # escaped; an id that could step out of it (`/`, `..`) or that carries a control character is refused before anything
  # is sent. Answers are Hindsight's JSON, parsed.
  class Client
    DEFAULT_BASE_URL = "http://127.0.0.1:8890"
    EXTENSION = "hindsight"
    PURPOSE = "memory.server"
    API = "/v1/default"

    # Seconds each wait of a reflect may take: the server's LLM writes the answer while the call waits.
    REFLECT_TIMEOUT = 120

    # A path separator, a parent step, or a control character: C0, DEL, C1 (U+0085 among them), U+2028 and U+2029.
    UNSAFE_ID = %r{/|\.\.|[\u0000-\u001f\u007f-\u009f\u2028\u2029]}

    # How a call fails on the way, as the Core lists it.
    NETWORK_ERRORS = Brain::Extensions.network_errors

    class Error < StandardError; end

    # The server did not answer.
    class Unavailable < Error
      def initialize(reason)
        super(I18n.t("hindsight.client.unavailable", reason:))
      end
    end

    # There is no safe connection to it: its certificate is not good for that address, is over, or it does not speak https.
    class Insecure < Error; end

    # The server answered with an error, or with something that is not JSON. `detail` is Hindsight's own, when it gave one.
    class Failed < Error
      attr_reader :status, :detail

      def initialize(status:, detail: nil, malformed: false)
        @status, @detail = status, detail
        super(I18n.t(malformed ? "hindsight.client.malformed" : detail ? "hindsight.client.failed" : "hindsight.client.refused", status:, detail:))
      end
    end

    # P5-01 passes the port the runtime picked; the default is the Compose default.
    def initialize(base_url: DEFAULT_BASE_URL)
      @base_url = base_url.to_s.delete_suffix("/")
      @anothers = Brain::Extensions.memory_bank_at(@base_url).present?
    end

    attr_reader :base_url

    def health
      get "/health"
    end

    # The most of an answer read from a server nobody vouched for yet.
    PEEK_LIMIT = 256.kilobytes

    # The most of an answer read from a server that is not Brain's, in use: a document comes back whole, and an original has up to 32 MB.
    ANSWER_LIMIT = 64.megabytes

    # What is said of the version a server answered: its numbers alone, for one that is not Brain's may answer any text there.
    VERSION = /\A\d{1,3}(?:\.\d{1,3}){0,2}/

    def self.version_in(answer) = answer["api_version"].then { it.is_a?(String) ? it[VERSION].to_s : "" }

    # The code a server answers a path with, and its JSON when it is one, for `examine_server` (P5-14): no text of the owner's goes, and what
    # it answers is bounded. `keyed` asks for the key of an address he is trying.
    def peek(path, trial:, keyed: false)
      into = StringIO.new
      response = Brain::Extensions.request(EXTENSION, trial ? "memory.server_test" : PURPOSE, "#{@base_url}#{path}", payload_class: "none",
        headers: { "Accept" => "application/json" }, secret: ("server" if trial && keyed), into:, limit: PEEK_LIMIT)

      [ response.code.to_i, parsed(into.string) ]
    rescue OpenSSL::SSL::SSLError
      raise Insecure
    rescue *NETWORK_ERRORS => error
      raise Unavailable.new(error.class.name), cause: nil
    end

    def peek_at_stats(bank, **) = peek("#{bank_path(bank)}/stats", **)

    def peek_at_documents(bank, **) = peek("#{bank_path(bank)}/documents?limit=1&offset=0", **)

    def peek_at_knowledge(bank, **) = peek("#{knowledge_path(bank)}/documents?limit=1&offset=0", **)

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

    # The server's own record of the model calls it made for a bank (P5-09): each LLM, embedding, rerank or decision
    # call with the tokens it counted, that started from `start_date` (inclusive) until `end_date` (exclusive), most
    # recent first, a page of `limit` (500 at most: the server trims more) from `offset`. The answer also says how
    # many days of that record the server keeps (`retention_days`, nil for forever), which the meter words as its
    # coverage. Its shape is recorded in test/vcr_cassettes/hindsight/llm_requests.yml and pinned in
    # docs/reports/hindsight.md §3: a bank the server does not hold answers 404, and nothing in an answer says
    # how much of the asked window the server already deleted.
    def llm_requests(bank, start_date:, end_date:, limit: 500, offset: 0)
      query = URI.encode_www_form(start_date: start_date.iso8601, end_date: end_date.iso8601, limit:, offset:)
      get "#{bank_path(bank)}/llm-requests?#{query}"
    end

    def recall(bank, query, budget: "mid", max_tokens: 2048, trace: false)
      request :post, "#{bank_path(bank)}/memories/recall", { query:, budget:, max_tokens:, trace: }, payload_class: "owner_text"
    end

    # The server's LLM answers the question from the bank (full mode). It reasons over what it recalls, so it may take
    # far longer than a recall: each wait of the call gets REFLECT_TIMEOUT, Brain 2's two minutes.
    def reflect(bank, query, budget: "mid")
      request :post, "#{bank_path(bank)}/reflect", { query:, budget: }, payload_class: "owner_text", timeout: REFLECT_TIMEOUT
    end

    def mental_models(bank)
      get "#{bank_path(bank)}/mental-models"
    end

    # The model, or nil when the bank does not hold it.
    def mental_model(bank, id)
      get mental_model_path(bank, id)
    rescue Failed => error
      if error.status == 404
        nil
      else
        raise
      end
    end

    # A model whose page the server writes from what `source_query` asks of the memories that carry every one of `tags`,
    # again when asked to (`trigger`). Its name and question name the owner's records, so they are his text.
    def create_mental_model(bank, id:, name:, source_query:, tags:, trigger:)
      request :post, "#{bank_path(bank)}/mental-models", { id: checked(id), name:, source_query:, tags:, trigger: }, payload_class: "owner_text"
    end

    # Writing the page again is the server's LLM work, queued: the answer comes before the page.
    def refresh_mental_model(bank, id)
      request :post, "#{mental_model_path(bank, id)}/refresh", {}, payload_class: "none"
    end

    def delete_mental_model(bank, id)
      request :delete, mental_model_path(bank, id)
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

    # Where the server streams a stored file from: the `download_url` of an export operation is a relative path of the
    # same server, under this prefix (a quoted storage key).
    DOWNLOAD_PATH = "#{API}/files/download/"

    # What an archive's address never holds: it is a path and nothing more, so no query and no fragment; and a `..` in
    # any form (percent-encoded too) would read another path of the same host.
    DOWNLOAD_UNSAFE = /[?#]|(?:\.|%2e){2}/i

    # An operation the server queued (a transfer export, or an import recorded against `bank`): `status` is one of
    # pending, processing, completed, failed, cancelled or not_found, with `error_message` when it failed, and for a
    # completed export the `result_metadata` naming the archive (`storage_key`, `download_url`, `byte_size`, `filename`).
    def operation(bank, id)
      get "#{bank_path(bank)}/operations/#{segment(id)}"
    end

    # Streams the archive at a transfer operation's `download_url` into `into` (an IO), never held whole, and answers
    # the response with its body unread: the server sends application/zip as an attachment, with Content-Length only
    # when it knows the size, and 404 once it pruned the archive (Failed). `limit:` is the most bytes written before
    # the read stops (Outbound::TooLarge). Anything but the server's own download path is refused before anything is
    # sent or listed.
    def download(url, into:, limit: nil)
      path = url.to_s.delete_prefix(@base_url)
      raise ArgumentError, "not the memory server's download path: #{url.inspect}" unless path.start_with?(DOWNLOAD_PATH)
      raise ArgumentError, "not a plain download path: #{url.inspect}" if DOWNLOAD_UNSAFE.match?(path)

      stream path, into:, limit:, headers: { "Accept" => "application/zip" }
    end

    # Deletes a whole bank, with everything in it. One the server does not hold answers 404.
    def delete_bank(bank)
      request :delete, bank_path(bank)
    end

    # The memory bank's documents, a page at a time: `items` (each with `id`), `total`, and `limit` as the server
    # trimmed it (a thousand at most).
    def documents(bank, limit: 1_000, offset: 0)
      get "#{bank_path(bank)}/documents?#{URI.encode_www_form(limit:, offset:)}"
    end

    # The knowledge bank's documents, a page at a time: `documents` (each with `document_id`), `total`, and `limit` as
    # the server trimmed it (five hundred at most).
    def knowledge_documents(bank, limit: 500, offset: 0)
      get "#{knowledge_path(bank)}/documents?#{URI.encode_www_form(limit:, offset:)}"
    end

    private
      def bank_path(bank)
        "#{API}/banks/#{segment(bank)}"
      end

      def document_path(bank, id)
        "#{bank_path(bank)}/documents/#{segment(id)}"
      end

      def mental_model_path(bank, id)
        "#{bank_path(bank)}/mental-models/#{segment(id)}"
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

      # A GET whose body is streamed into `into` as it arrives, through the bridge's `into:`: the answer comes back with
      # its body unread, or raises Failed when the server did not answer 2xx (nothing was written on a refusal: Outbound
      # streams a successful answer only).
      def stream(path, into:, limit:, headers: {})
        response = Brain::Extensions.request(EXTENSION, PURPOSE, "#{@base_url}#{path}", payload_class: "none", method: :get, body: nil,
          headers: { "Accept" => "application/json" }.merge(headers), into:, limit:)

        raise Failed.new(status: response.code.to_i) unless response.is_a?(Net::HTTPSuccess)

        response
      rescue *NETWORK_ERRORS => error
        raise Unavailable.new(error.class.name)
      end

      def request(verb, path, payload = nil, payload_class: "none", timeout: nil)
        if payload.nil?
          call verb, path, nil, payload_class:, timeout:
        else
          call verb, path, JSON.generate(payload), payload_class:, timeout:, headers: { "Content-Type" => "application/json" }
        end
      end

      def call(verb, path, body, payload_class:, headers: {}, timeout: nil)
        return call_anothers(verb, path, body, payload_class:, headers:, timeout:) if @anothers

        response = Brain::Extensions.request(EXTENSION, PURPOSE, "#{@base_url}#{path}", payload_class:, method: verb, body:, timeout:,
          headers: { "Accept" => "application/json" }.merge(headers))

        answer_of(response.code.to_i, response.body)
      rescue *NETWORK_ERRORS => error
        raise Unavailable.new(error.class.name)
      end

      # The same, of a server that is not Brain's.
      def call_anothers(verb, path, body, payload_class:, headers:, timeout:)
        into = StringIO.new
        response = Brain::Extensions.request(EXTENSION, PURPOSE, "#{@base_url}#{path}", payload_class:, method: verb, body:, timeout:,
          headers: { "Accept" => "application/json" }.merge(headers), into:, limit: ANSWER_LIMIT)
        raise Failed.new(status: response.code.to_i) unless response.is_a?(Net::HTTPSuccess)

        # Each answer of Hindsight's is an object: anything else is not one, whatever its status says.
        parsed(into.string).then { it.is_a?(Hash) ? it : raise(Failed.new(status: response.code.to_i, malformed: true)) }
      rescue Brain::Extensions.too_large, *NETWORK_ERRORS => error
        raise Unavailable.new(error.class.name), cause: nil
      end

      def parsed(text)
        JSON.parse(text)
      rescue JSON::ParserError, EncodingError
        nil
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
