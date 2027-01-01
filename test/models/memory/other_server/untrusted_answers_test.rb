require "test_helper"
require "support/other_memory_server"

# Nobody vouches for what a server that is not Brain's answers (P5-14): it may say the key back, whole, cut or written another way. No row, log,
# event or page of Brain's has any of it: of a failure, only the number and Brain's own words are kept.
class Memory::OtherServer::UntrustedAnswersTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper, OtherMemoryServer

  # With characters that each way of writing changes.
  KEY = "chave/demo+0014=\"forno\"&#{"q7" * 12}".freeze # secret-scan: allow
  WRITTEN = { "whole" => KEY, "for an address" => CGI.escape(KEY), "in Base64" => Base64.strict_encode64(KEY), "in JSON" => KEY.to_json[1..-2], "in JSON twice" => KEY.to_json.to_json, "backwards" => KEY.reverse }.freeze

  setup do
    @there.key = KEY
    @log = StringIO.new
    @logger, Rails.logger = Rails.logger, ActiveSupport::Logger.new(@log, level: :debug)
    @reported = []
    Rails.error.subscribe(self)
  end

  teardown do
    Rails.error.unsubscribe(self)
    Rails.logger = @logger
  end

  # Every error that Brain reports, its causes too.
  def report(error, **) = @reported.concat(error.then { |it| Enumerator.produce(it, &:cause).take_while(&:itself).map { "#{it.class} #{it.message}" } })

  test "keeps nothing of an error but its number, however the key is in it" do
    WRITTEN.each do |way, text|
      { "a JSON error" => [ 422, { detail: "bad header Authorization: Bearer #{text}" }.to_json ], "cut in the middle" => [ 500, { detail: "#{"x" * 470}#{text}" }.to_json ],
        "no JSON" => [ 502, "<h1>#{text}</h1>" ], "a yes that is no JSON" => [ 200, text ], "a yes of another shape" => [ 200, [ text ].to_json ] }.each do |kind, (status, body)|
        told = fill_against { |env| [ status, { "content-type" => "application/json" }, [ body ] ] if env["REQUEST_METHOD"] == "POST" }

        assert told.any?, "#{way}, #{kind}"
        assert told.all? { it.match?(/\AO outro servidor (?:não respondeu como devia|recusou o pedido \(HTTP #{status}\))\.\z/) }, "#{way}, #{kind}: #{told.first}"
        assert_nowhere "#{way}, #{kind}"
      end
    end
  end

  test "keeps nothing of what it calls its operations, its documents and its version" do
    WRITTEN.each_value do |text|
      fill_against do |env|
        case [ env["REQUEST_METHOD"], env["PATH_INFO"] ]
        in [ "POST", %r{/memories\z} ] then [ 200, {}, [ { success: true, operation_id: text }.to_json ] ]
        in [ "GET", %r{/documents\z} ] then [ 200, {}, [ { items: [ { id: text }, { id: "DEC-7777" } ], total: 2, limit: 1_000, offset: 0 }.to_json ] ]
        in [ "GET", "/version" ] then [ 200, {}, [ { api_version: "1.3.0 #{text}" }.to_json ] ]
        else nil
        end
      end
      assert_equal [ "DEC-7777" ], Memory::Sync.new.strangers, "what Brain can have given it, and nothing else"
      digest = Memory::Sync.new.then { it.preview(strangers: it.strangers).digest }
      in_person { Memory::SetupJobs.rebuild(digest) }.execute_now
      get settings_memory_server_path
      assert_nowhere text
    end
    assert_not Memory::Document.told.where.not(operation_id: nil).exists?
  end

  test "stops reading an answer that has no end, and waits as for one that does not answer" do
    limit = Hindsight::Client::ANSWER_LIMIT
    assert_operator limit, :>=, 2 * Original::MAX_BYTES if defined?(Original::MAX_BYTES)

    told = fill_against { |env| [ 200, { "content-length" => (limit + 1).to_s }, [ "{}" ] ] if env["REQUEST_METHOD"] == "POST" }
    assert_equal [ "O outro servidor não respondeu como devia." ], told
  end

  private
    # A server moved to and filled, whose answers the block may give instead; what Brain keeps of the failures.
    def fill_against(&answers)
      there = @there
      if MemorySetup.current.elsewhere?
        in_person { Memory::OtherServer.leave }
        Run.where(kind: "memory_rebuild").update_all(status: Run::STATUSES[:canceled])
      end
      stub_request(:any, %r{\A#{Regexp.escape(THERE)}(?::443)?/}).to_rack(there)
      move_there(key: KEY)
      stub_request(:any, %r{\A#{Regexp.escape(THERE)}(?::443)?/}).to_rack(->(env) { answers.(env) || there.call(env) })
      get dev_session_path
      acting_as(:system) { Memory::Sync.new.run }
      in_person { Memory::Router.new.recall("Quando fecha na véspera de Natal?") }
      in_person { Memory::Dossier.new(people(:marina_demo).slug) }
      get settings_memory_path
      get settings_memory_banks_path
      Memory::Document.told.pluck(:last_error).compact.uniq
    end

    def assert_nowhere(name)
      places = tables.merge("the page" => CGI.unescapeHTML(response.body), "the log" => @log.string, "the errors reported" => @reported.join("\n"))
      places.each do |place, text|
        pieces.each { |piece| assert_not text.include?(piece), "#{name}: #{place} has #{piece}" }
      end
    end

    # A cut one still has one of these.
    def pieces = @pieces ||= WRITTEN.values.flat_map { [ it, it.first(12), it.last(12) ] }.uniq

    def tables
      connection = ActiveRecord::Base.connection
      connection.tables.to_h { |table| [ "the table #{table}", connection.select_rows("SELECT * FROM #{connection.quote_table_name(table)}").to_s ] }
    end
end
