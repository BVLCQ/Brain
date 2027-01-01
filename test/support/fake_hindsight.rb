# A stateful, in-memory Hindsight 1.3 for the flows the recorded cassettes cannot hold (docs/engineering/testing.md
# §6): retain, then recall, then forget; asynchronous retains; a bank exported and restored under a new id. It answers
# the endpoints P0-05 verified (docs/reports/hindsight.md §3), in their shapes, plus reflect and the mental models in
# the shapes Brain 2's client read (P5-07), and keeps everything in memory. Mount
# it with WebMock, so the client's calls still go through Outbound and its egress register:
#
#   stub_request(:any, FakeHindsight::ROOT).to_rack(FakeHindsight.new)
#
# The transfer archive is a tiny valid ZIP, stored (no compression, no gem: `FakeHindsight.zip`), standing in for
# Hindsight's: the client never opens it, it only carries it back, and the update checks it whole by its end records, so
# it has to be a real one. The export is an operation: answered `pending`, read `completed` afterwards with the
# `result_metadata` that names the archive (the shapes of the pinned image's code, docs/reports/hindsight.md §3), and the
# download streams it with the headers the server sends. An import is recorded against the bank in the path, which must
# exist, into a target that must not (the server's 400).
#
# What the server's LLM would read is kept in `llm_reads`, a document's id for each time, so a test can say that no key was spent: a
# retain into a bank that extracts, and the consolidation. When the real server consolidates is a guess (P5-13): the fake takes the
# worst case, that a bank whose settings consolidate has everything in it read at once, whatever it was stored under. Two more are
# guesses: the server's answer to a setting it refuses (`refusing_settings`, a 422) and one that says yes and changes nothing
# (`ignoring_settings`).
#
# `features` is what it says beside its version, at `/version` and at `/v1/version`, which alone answers behind a proxy that lets only `/v1`
# through (`v1_alone`). Without `settings_api` the settings of a bank there is are not changed: HINDSIGHT_API_ENABLE_BANK_CONFIG_API off is a
# 404 on PATCH, while PUT and the template go on (api/http.py, 1.3.0).
#
# With a `key`, every call but `/version` needs it as a bearer, or gets a 401: how a real one asks for a key is a guess (P5-14). `version` is
# what it says it is, and `heard` keeps each call as it came: the verb, the path, the bearer and the body.
#
# An asynchronous retain is done at once, unless the fake is `holding`: then it waits, counted in the bank's
# `pending_operations`, until `settle` applies it or `drop` loses it, as a failed operation does.
class FakeHindsight
  ROOT = %r{\Ahttp://127\.0\.0\.1:\d+/}
  API = %w[ v1 default ].freeze

  # How many reads of an operation answer `pending` before its end (the worker's time).
  PENDING_READS = 1

  # The most a listing's page holds, as the server trims it.
  DOCUMENT_PAGE = 1_000
  KNOWLEDGE_PAGE = 500

  # With `nearest:`, the fake searches as the real server's embeddings do: every document is a nearest neighbour of any
  # question, so a question sharing no word with the bank still gets them all, the most shared first. Such a document
  # scores no less than NEAREST_FLOOR, the highest a wrong document scored in bank_lifecycle.yml (SRC-0008 for
  # "scheduling deliveries", whose right one scored 0.648). A question nothing answers landed at 0.450 at most
  # (recall_eval.yml, P5-10i), so the fake stays on the worse side. The knowledge search gives no score at all, as the real one.
  NEAREST_FLOOR = 0.557

  # When the fake writes a mental model's page.
  REFRESHED_AT = "2026-12-14T09:30:00+00:00"

  attr_reader :banks, :knowledge_banks, :archives, :llm_requests, :operations, :llm_reads
  attr_reader :heard
  attr_accessor :settings_api, :v1_alone, :features
  attr_accessor :key, :version, :refusing_settings, :ignoring_settings, :holding, :retention_days, :now, :no_content_length, :size_drift

  def initialize(nearest: false)
    @banks = {}
    @knowledge_banks = {}
    @archives = {}
    @exports = {}
    @operations = {}
    @held = []
    @llm_reads = []
    @holding = false
    @nearest = nearest
    @llm_requests = {}
    @retention_days = nil
    @no_content_length = false
    @size_drift = 0
    @next_end = {}
    @version = "1.3.0"
    @settings_api = true
    @features = { bank_config_api: true, knowledge_banks: true }
    @heard = []
  end

  # A tiny valid ZIP, stored: each entry's local header and bytes, the central directory, the end record.
  def self.zip(entries)
    local, central = +"".b, +"".b

    entries.each do |name, content|
      crc = Zlib.crc32(content)
      offset = local.bytesize
      local << [ 0x04034b50, 20, 0, 0, 0, 0, crc, content.bytesize, content.bytesize, name.bytesize, 0 ].pack("Vv5V3v2") << name.b << content.b
      central << [ 0x02014b50, 20, 20, 0, 0, 0, 0, crc, content.bytesize, content.bytesize, name.bytesize, 0, 0, 0, 0, 0, offset ].pack("Vv6V3v5V2") << name.b
    end
    directory_at = local.bytesize
    local << central << [ 0x06054b50, 0, 0, entries.size, entries.size, central.bytesize, directory_at, 0 ].pack("Vv4V2v")
  end

  # The next export's operation ends failed, with the server's message, or never ends while it is read.
  def fail_next_export!(message = "embedding provider refused the request")
    @next_end[:export] = [ :failed, message ]
  end

  def hold_next_export!
    @next_end[:export] = [ :unfinished, nil ]
  end

  # The next import's operation ends failed, with the server's message.
  def fail_next_import!(message = "embeddings: connection refused")
    @next_end[:import] = [ :failed, message ]
  end

  # `size_drift`: how far the size an export's operation announces is from the archive it serves (a lying server).

  # The server's own record of the model calls it made for a bank (P5-09): each row as Hindsight 1.3 lists it
  # (`operation`, `scope`, `model`, `status`, `started_at`, `input_tokens`, `output_tokens`). A bank with no record
  # yet is a bank the server does not hold.
  def record_llm_requests(bank, rows)
    (@llm_requests[bank] ||= []).concat(rows)
  end

  def settle
    @held.each { |id, items| keep(id, items) }.clear
  end

  def drop
    @held.clear
  end

  def call(env)
    request = Rack::Request.new(env)
    bearer = env["HTTP_AUTHORIZATION"]&.delete_prefix("Bearer ")
    @heard << [ request.request_method, request.path_info, bearer, request.body&.read.to_s ]
    request.body&.rewind
    return answer(401, detail: "Unauthorized") if key && bearer != key && !request.path_info.match?(%r{\A(?:/v1)?/version\z})

    segments = request.path_info.split("/").reject(&:empty?).map { Rack::Utils.unescape_path(it).force_encoding(Encoding::UTF_8) }

    route(request.request_method, segments, request)
  rescue JSON::ParserError
    answer 422, detail: "invalid JSON"
  end

  private
    def version_answer = answer(200, api_version: version, features:)

    def route(verb, segments, request)
      if segments.first(API.size) == API
        route_api(verb, segments.drop(API.size), request)
      else
        case [ verb, *segments ]
        in [ "GET", "v1", "version" ] then version_answer
        in [ _, String => first, * ] if v1_alone && first != "v1" then not_found
        in [ "GET", "health" ] then answer 200, status: "healthy", database: "connected"
        in [ "GET", "version" ] then version_answer
        else not_found
        end
      end
    end

    def route_api(verb, segments, request)
      case [ verb, *segments ]
      in [ "PUT", "banks", bank ] then upsert_bank(bank, body_of(request))
      in [ "PATCH", "banks", bank, "config" ] then configure_bank(bank, body_of(request))
      in [ "POST", "banks", bank, "memories" ] then retain(bank, body_of(request))
      in [ "POST", "banks", bank, "memories", "recall" ] then recall(bank, body_of(request))
      in [ "GET", "banks", bank, "stats" ] then stats(bank)
      in [ "GET", "banks", bank, "llm-requests" ] then llm_requests_of(bank, request)
      in [ "GET", "banks", bank, "documents", document ] then document(bank, document)
      in [ "DELETE", "banks", bank, "documents", document ] then forget(bank, document)
      in [ "POST", "banks", bank, "reflect" ] then reflect(bank, body_of(request))
      in [ "GET", "banks", bank, "mental-models" ] then mental_models_of(bank)
      in [ "POST", "banks", bank, "mental-models" ] then create_mental_model(bank, body_of(request))
      in [ "GET", "banks", bank, "mental-models", id ] then mental_model(bank, id)
      in [ "POST", "banks", bank, "mental-models", id, "refresh" ] then refresh_mental_model(bank, id)
      in [ "DELETE", "banks", bank, "mental-models", id ] then delete_mental_model(bank, id)
      in [ "GET", "banks", bank, "export" ] then export_template(bank)
      in [ "POST", "banks", bank, "transfer", "export" ] then transfer_export(bank)
      in [ "POST", "banks", bank, "transfer", "import" ] then transfer_import(bank, request)
      in [ "GET", "banks", bank, "operations", id ] then operation(bank, id)
      in [ "GET", "banks", bank, "documents" ] then documents_of(bank, request)
      in [ "DELETE", "banks", bank ] then delete_bank(bank)
      in [ "GET", "files", "download", *key ] then download(key)
      in [ "POST", "knowledge-banks" ] then create_knowledge_bank(body_of(request))
      in [ "POST", "knowledge-banks", bank, "ingest" ] then ingest(bank, body_of(request))
      in [ "POST", "knowledge-banks", bank, "search" ] then search(bank, body_of(request))
      in [ "GET", "knowledge-banks", bank, "documents" ] then knowledge_documents_of(bank, request)
      in [ "DELETE", "knowledge-banks", bank, "documents", document ] then forget_knowledge(bank, document)
      else not_found
      end
    end

    def upsert_bank(id, body)
      bank = bank(id)
      bank[:name] = body["name"]
      bank[:config].merge!(body.except("name"))
      answer 200, bank_id: id, name: bank[:name], mission: "", background: ""
    end

    # The bank's config as the server now has it, and what the bank sets of its own (`overrides`), as recorded.
    def configure_bank(id, body)
      return not_found unless settings_api
      return answer(422, detail: "Unknown configuration field") if refusing_settings

      config = bank(id)[:config]
      config.merge!(body.fetch("updates")) unless ignoring_settings
      consolidate(id)
      answer 200, bank_id: id, config:, overrides: config
    end

    def consolidate(id)
      bank = @banks.fetch(id)
      return unless bank[:config].values_at("enable_observations", "enable_auto_consolidation") == [ true, true ]

      bank[:documents].reject { |_, document| document[:consolidated] }.each do |document_id, document|
        document[:consolidated] = true
        @llm_reads << document_id
      end
    end

    # A bank is created on first use, as Hindsight does. An asynchronous retain answers with its operation id, done at
    # once unless the fake is holding.
    def retain(id, body)
      if body["async"] && holding
        bank(id)
        @held << [ id, body.fetch("items") ]
      else
        keep(id, body.fetch("items"))
      end

      operation_id = SecureRandom.uuid if body["async"]
      answer 200, success: true, bank_id: id, items_count: body["items"].size, async: body["async"] == true, operation_id:
    end

    # Each result with its scores, in the shape the real server gives them (bank_lifecycle.yml): the semantic one is the
    # share of the query's words the text holds, so a text with every word scores 1.0 and the abstention threshold has a
    # real number to judge.
    def recall(id, body)
      if (bank = @banks[id])
        query = body.fetch("query")
        answer 200, results: ranked(bank[:documents], query).map { |document_id, document|
          { id: SecureRandom.uuid, text: document[:text], type: "world", document_id:, tags: document[:tags], metadata: {},
            chunk_id: "#{id}_#{document_id}_0", scores: { final: 1.0, reranker: nil, semantic: semantic(document[:text], query), keyword: nil } }
        }
      else
        missing "Bank"
      end
    end

    def stats(id)
      if (bank = @banks[id])
        answer 200, bank_id: id, total_documents: bank[:documents].size, pending_operations: @held.count { it.first == id }, failed_operations: 0,
          nodes_by_fact_type: { "world" => bank[:documents].size }
      else
        missing "Bank"
      end
    end

    # The record of a bank's model calls, in Hindsight 1.3's recorded shape (test/vcr_cassettes/hindsight/llm_requests.yml):
    # the calls that started in the window the client asks (from `start_date`, until `end_date`), most recent first, a
    # page of `limit` (50 by default, 500 at most: the server trims it) from `offset`, with how many days the server
    # keeps of them (`retention_days`, nil for forever). A bank the server does not hold is a 404 in the recorded words.
    def llm_requests_of(id, request)
      if (rows = @llm_requests[id])
        pair_retention_with_clock!
        # The client's query window, read once a request: from `start_date` (inclusive) until `end_date` (exclusive).
        from, until_ = time_param(request, "start_date"), time_param(request, "end_date")
        # Time.new, not Time.iso8601: on macOS a forked test worker reads the zone's file again at every local time,
        # 40 times slower, and this runs once for each row of each page.
        window = rows.select do |row|
          started = Time.new(row[:started_at])
          held?(started) && (from.nil? || started >= from) && (until_.nil? || started < until_)
        end.sort_by { it[:started_at] }.reverse
        limit, offset = [ request.GET.fetch("limit", 50).to_i, 500 ].min, request.GET.fetch("offset", 0).to_i

        answer 200, bank_id: id, total: window.size, limit:, offset:, items: window[offset, limit] || [], retention_days:
      else
        answer 404, detail: "Bank '#{id}' not found"
      end
    end

    # A server that keeps `retention_days` has deleted the calls older than its window, and the emptiness it then
    # answers is the honest answer (pitfall 31 — the fake must model the loss, not answer any window blindly). The
    # real server sweeps hourly and drops every call older than its retention back from its own clock
    # (docs/reports/hindsight.md §3); the fake takes the worst case, the line as of `now`, which the test sets.
    def held?(started)
      @retention_days.nil? || started >= @now - @retention_days.days
    end

    # The retention and the clock go together: a retention named without the clock would read as "holds everything",
    # the any-window fake by omission, and a clock without a retention trims nothing. A test that sets one without
    # the other fails here, in words, before any row is answered.
    def pair_retention_with_clock!
      if (@retention_days.nil?) != (@now.nil?)
        raise ArgumentError, "FakeHindsight: retention_days and now= go together — the server's window runs on its own clock"
      end
    end

    def time_param(request, name)
      Time.iso8601(request.GET[name]) if request.GET[name]
    end

    def document(id, document_id)
      if (document = @banks.dig(id, :documents, document_id))
        answer 200, id: document_id, bank_id: id, original_text: document[:text], tags: document[:tags]
      else
        missing "Document"
      end
    end

    def forget(id, document_id)
      if @banks.dig(id, :documents)&.delete(document_id)
        answer 200, success: true, document_id:, memory_units_deleted: 1
      else
        missing "Document"
      end
    end

    # The server's LLM, standing in: it answers from the document sharing the most words with the question, or with an
    # empty text when none does, as Brain 2's client read the answer (`text`).
    def reflect(id, body)
      if (bank = @banks[id])
        best = ranked(bank[:documents], body.fetch("query")).first
        answer 200, text: best ? "Pelo que a memória guarda: #{best.last[:text]}" : ""
      else
        missing "Bank"
      end
    end

    # The mental models in the shapes Brain 2's client audited on 1.2.0: a list under `items`, a created model 200 and a
    # second with its id 409; a page appears once a refresh writes it, from the model's own question.
    def mental_models_of(id)
      if (bank = @banks[id])
        answer 200, items: bank[:mental_models].values
      else
        missing "Bank"
      end
    end

    def create_mental_model(id, body)
      if (bank = @banks[id]).nil?
        missing "Bank"
      elsif bank[:mental_models].key?(body.fetch("id"))
        answer 409, detail: "Mental model '#{body["id"]}' already exists"
      else
        bank[:mental_models][body["id"]] = body.slice("id", "name", "source_query", "tags", "trigger")
          .merge("bank_id" => id, "content" => nil, "last_refreshed_at" => nil, "last_refresh_failed_at" => nil)
        answer 200, mental_model_id: body["id"], operation_id: SecureRandom.uuid
      end
    end

    def mental_model(id, model_id)
      if (model = @banks.dig(id, :mental_models, model_id))
        answer 200, **model.symbolize_keys
      else
        missing "Mental model"
      end
    end

    def refresh_mental_model(id, model_id)
      if (model = @banks.dig(id, :mental_models, model_id))
        model.merge!("content" => "Leitura atual: #{model["source_query"]}", "last_refreshed_at" => REFRESHED_AT)
        answer 200, success: true, operation_id: SecureRandom.uuid
      else
        missing "Mental model"
      end
    end

    def delete_mental_model(id, model_id)
      if @banks.dig(id, :mental_models)&.delete(model_id)
        answer 200, success: true
      else
        missing "Mental model"
      end
    end

    def export_template(id)
      if (bank = @banks[id])
        answer 200, version: "1", bank: bank[:config], mental_models: nil, directives: nil
      else
        missing "Bank"
      end
    end

    # Queues the export of the whole bank: the operation is recorded against it, `pending` on the first read and ended
    # after, as the worker would; the archive it names is the bank's documents and config in a tiny ZIP.
    def transfer_export(id)
      if (bank = @banks[id]).nil?
        @knowledge_banks.key?(id) ? answer(400, detail: "'#{id}' is a knowledge bank; use /v1/default/knowledge-banks/#{id}") : missing("Bank")
      else
        operation_id = SecureRandom.uuid
        @archives[operation_id] = self.class.zip({ "manifest.json" => JSON.generate(bank_id: id), "documents.json" => JSON.generate(bank[:documents]) })
        @exports[operation_id] = { bank_id: id, name: bank[:name], config: bank[:config].dup, documents: bank[:documents].transform_values(&:dup) }
        record_operation(id, operation_id, "export_bank", @next_end.delete(:export) || [ :completed, nil ])
        answer 202, operation_id:, status: "pending"
      end
    end

    # The archive at the operation's download_url: application/zip, as an attachment, its length when the server knows
    # it (`no_content_length`), and 404 once it is gone.
    def download(key)
      if key.size == 5 && key.values_at(0, 2, 4) == [ "banks", "exports", "transfer.zip" ] && (archive = @archives[key[3]])
        headers = { "content-type" => "application/zip", "content-disposition" => "attachment; filename=\"#{key[1]}-documents.zip\"" }
        headers["content-length"] = archive.bytesize.to_s unless no_content_length
        [ 200, headers, [ archive ] ]
      else
        answer 404, detail: "File not found"
      end
    end

    # The operation's status, as the server's status resource answers it; one more `pending` read than PENDING_READS
    # shows its end, with the server's message when it failed and the archive's name when it is an export that completed.
    def operation(bank, id)
      if (recorded = @operations.dig(bank, id))
        recorded[:reads] += 1
        state = recorded[:reads] > PENDING_READS ? recorded[:end].first : :pending
        answer 200, **{ operation_id: id, status: state, operation_type: recorded[:type], created_at: REFRESHED_AT, updated_at: REFRESHED_AT,
          completed_at: (REFRESHED_AT if state == :completed), error_message: recorded[:end].last,
          result_metadata: ({ storage_key: "banks/#{bank}/exports/#{id}/transfer.zip", download_url: "/v1/default/files/download/banks/#{bank}/exports/#{id}/transfer.zip",
            byte_size: @archives[id].to_s.bytesize + size_drift, filename: "#{bank}-bank.zip" } if state == :completed && recorded[:type] == "export_bank") }.compact
      else
        answer 200, operation_id: id, status: "not_found"   # the server's own answer to an operation nobody queued
      end
    end

    # Restore writes a whole bank under target_bank_id, which must not exist yet (the server's 400), and is recorded
    # against the bank in the URL, which must: the operation's parent (api/http.py, "Import a bank"). The archive is
    # the one the fake exported, known by its bytes.
    def transfer_import(id, request)
      bytes = request.POST.dig("file", :tempfile).read
      exported_id = @exports.find { |operation_id, _| @archives[operation_id] == bytes }&.first
      target = request.GET["target_bank_id"].presence || @exports.fetch(exported_id, {})[:bank_id]

      if @banks[id].nil?
        missing "Bank"
      elsif exported_id.nil?
        answer 400, detail: "Invalid archive"
      elsif request.GET.fetch("mode", "restore") != "restore"
        answer 400, detail: "only restore is faked"
      elsif @banks.key?(target)
        answer 400, detail: "Target bank '#{target}' already exists; a bank restore writes into a fresh bank (it is not a merge). Delete it first, or choose a different target bank id."
      else
        exported = @exports.fetch(exported_id)
        documents = exported[:documents].transform_values { { text: it.fetch(:text), tags: it.fetch(:tags) } }
        @banks[target] = { name: exported[:name], config: exported[:config], documents:, mental_models: {} }
        operation_id = SecureRandom.uuid
        record_operation(id, operation_id, "import_bank", @next_end.delete(:import) || [ :completed, nil ])
        answer 202, operation_id:, status: "pending"
      end
    end

    # The memory bank's documents, a page at a time (the server trims a page of more than a thousand).
    def documents_of(id, request)
      if (bank = @banks[id])
        page(bank[:documents].map { |document_id, document| { id: document_id, bank_id: id, memory_unit_count: 1, original_text: document[:text] } }, request, DOCUMENT_PAGE, items: "items")
      else
        missing "Bank"
      end
    end

    def delete_bank(id)
      if @banks.delete(id)
        answer 200, success: true, message: "Bank '#{id}' and all associated data deleted successfully", deleted_count: 1
      else
        missing "Bank"
      end
    end

    # The knowledge bank's rows as the server lists them (KnowledgeDocumentResponse), a page at a time (five hundred at most).
    def knowledge_documents_of(id, request)
      if (bank = @knowledge_banks[id])
        page(bank.map { |document_id, document| { document_id:, filename: document[:filename], content_type: "text/plain", media_type: "text",
          size_bytes: document[:text].bytesize, status: "ready", error: nil, passage_count: 1, tags: document[:tags], created_at: REFRESHED_AT,
          updated_at: REFRESHED_AT, document_url: "/v1/default/knowledge-banks/#{id}/documents/#{document_id}", source_document_id: nil } },
          request, KNOWLEDGE_PAGE, items: "documents")
      else
        missing "Knowledge bank"
      end
    end

    # A page of a listing: the `limit` the server trimmed and the `offset` echoed, with the whole's `total`.
    def page(rows, request, most, items:)
      limit, offset = [ request.GET.fetch("limit", most).to_i, most ].min, request.GET.fetch("offset", 0).to_i
      answer 200, **{ items => rows[offset, limit] || [], total: rows.size, limit:, offset: }
    end

    # An operation recorded against a bank: read `pending` once, then its end (:completed, :failed with the server's
    # message, or :unfinished, a worker that never comes).
    def record_operation(bank, operation_id, type, (state, message))
      (@operations[bank] ||= {})[operation_id] = { type:, reads: 0, end: [ state == :unfinished ? :processing : state, message ] }
      operation_id
    end

    def create_knowledge_bank(body)
      @knowledge_banks[body.fetch("bank_id")] ||= {}
      answer 200, bank_id: body["bank_id"], document_count: @knowledge_banks[body["bank_id"]].size
    end

    def ingest(id, body)
      if (bank = @knowledge_banks[id])
        body.fetch("items").each { bank[it.fetch("document_id")] = { text: it.fetch("text"), filename: it["filename"], tags: it.fetch("tags", []) } }
        answer 200, document_ids: body["items"].map { it["document_id"] }, operation_ids: [], unchanged_document_ids: []
      else
        missing "Knowledge bank"
      end
    end

    def search(id, body)
      if (bank = @knowledge_banks[id])
        answer 200, results: ranked(bank, body.fetch("query")).map { |document_id, document|
          { media_type: "text", text: document[:text], document_id:, filename: document[:filename], tags: document[:tags] }
        }, trace: nil
      else
        missing "Knowledge bank"
      end
    end

    def forget_knowledge(id, document_id)
      if @knowledge_banks[id]&.delete(document_id)
        answer 200, deleted: true
      else
        missing "Document"
      end
    end

    def bank(id)
      @banks[id] ||= { name: id, config: {}, documents: {}, mental_models: {} }
    end

    def keep(id, items)
      items.each do |item|
        bank(id)[:documents][item.fetch("document_id")] = { text: item.fetch("content"), tags: item.fetch("tags", []) }
        @llm_reads << item["document_id"] unless bank(id)[:config].fetch("retain_extraction_mode", "chunks") == "chunks"
      end
      consolidate(id)
    end

    # Documents sharing a word with the query (every document, when `nearest`), the most shared first; accents and case
    # are ignored.
    def ranked(documents, query)
      words = words_of(query)

      documents.map { |id, document| [ id, document, (words_of(document[:text]) & words).size ] }
        .select { @nearest || it.last.positive? }.sort_by { -it.last }.map { it.first(2) }
    end

    def semantic(text, query)
      words = words_of(query)
      share = words.empty? ? 0.0 : (words_of(text) & words).size.fdiv(words.size)
      @nearest ? [ share, NEAREST_FLOOR ].max : share
    end

    def words_of(text)
      ActiveSupport::Inflector.transliterate(text.to_s).downcase.scan(/[a-z0-9]+/).uniq
    end

    def body_of(request)
      JSON.parse(request.body.read.force_encoding(Encoding::UTF_8))
    end

    def missing(what)
      answer 404, detail: "#{what} not found"
    end

    def not_found
      answer 404, detail: "Not Found"
    end

    def answer(status, **body)
      [ status, { "content-type" => "application/json" }, [ JSON.generate(body) ] ]
    end
end
