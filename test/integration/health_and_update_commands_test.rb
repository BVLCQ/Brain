require "test_helper"
require "support/calls_as_agent"

# The look for a new version and Saúde's writes as commands (P3-16e), by the voices an agent may call with: a look is anybody's, a safe
# fix is his or his words', and what replaces the program or hands him a file is his page's.
class HealthAndUpdateCommandsTest < ActionDispatch::IntegrationTest
  include MachineZone, CallsAsAgent, ActiveJob::TestHelper

  setup :let_agents_bring_all

  FEED = Update::Source::DEFAULT_URL

  test "looks for a new version for every voice, says it without its addresses, and starts none" do
    VOICES.each do |voice|
      travel 2.minutes
      stub_request(:get, FEED).to_return(body: JSON.generate([ release("3.9.1") ]))
      assert_no_enqueued_jobs(only: Update::ApplyJob) { call voice, settings_update_check_path }
      assert_equal({ "installed" => Brain::Constants::VERSION, "available" => "3.9.1" }, response.parsed_body["data"], voice)

      call voice, settings_update_installation_path
      assert_response :forbidden, voice
    end

    travel 2.minutes
    stub_request(:get, FEED).to_timeout
    call :agent, settings_update_check_path
    assert_equal [ 422, I18n.t("configurations.update.notices.offline") ], [ response.status, response.parsed_body.dig("error", "message") ]
  end

  test "answers in words, and records, when the feed answers with an error or with no list" do
    [ { status: 403, body: '{"message":"rate limit"}' }, { status: 404 }, { status: 503 }, { body: "null" }, { body: '"ok"' } ].each do |answer|
      travel 2.minutes
      stub_request(:get, FEED).to_return(answer)
      call :agent, settings_update_check_path
      assert_equal [ 422, I18n.t("configurations.update.notices.unreadable") ], [ response.status, response.parsed_body.dig("error", "message") ], answer
      assert_equal "unreadable", Update.state.error
    end

    travel 2.minutes
    sign_in_as_owner
    post settings_update_check_path
    assert_redirected_to settings_update_path
    assert_equal I18n.t("configurations.update.notices.unreadable"), flash[:alert]
  end

  test "asks the feed once a minute, and says the answer is of the last look, his own press too" do
    feed = stub_request(:get, FEED).to_return(body: JSON.generate([ release("3.9.1") ]))
    call :agent, settings_update_check_path
    call :agent, settings_update_check_path
    assert_equal "3.9.1", response.parsed_body.dig("data", "available")
    assert_match "há menos de um minuto", response.parsed_body["summary"]

    sign_in_as_owner
    post settings_update_check_path
    assert_match(/há menos de um minuto.*3\.9\.1/, flash[:notice])
    assert_requested feed, times: 1

    travel 61.seconds
    failing = stub_request(:get, FEED).to_return(status: 403)
    2.times { post settings_update_check_path }
    assert_match "há menos de um minuto", flash[:alert]
    travel 2.minutes
    stub_request(:get, FEED).to_timeout
    post settings_update_check_path
    stub_request(:get, FEED).to_return(body: "[]")
    post settings_update_check_path
    assert_no_match "há menos de um minuto", flash[:notice], "his connection is back"
    assert_requested failing, times: 4 # one for each minute, and the two of the last one
  end

  test "keeps the undo of a fix that is not safe to him, as the fix" do
    event = acting_as(:owner) { Health::Fix.track("health_storage_repaired", particulars: { moves: [], check: "storage" }) }
    { agent: "gate_required", relay: "forbidden_presence", unattended: "forbidden_presence" }.each do |voice, code|
      call voice, event_undo_path(event)
      assert_equal code, response.parsed_body.dig("error", "code"), "#{voice}: #{response.body}"
    end
    assert_empty Event.where(action: "health_storage_undone")
  end

  test "runs the checks again for every voice, in the shape a read of them has" do
    VOICES.each do |voice|
      call voice, settings_health_check_path
      looked = response.parsed_body
      get settings_health_path(format: :json), headers: bearer(voice)

      assert_equal response.parsed_body.dig("data", "checks").map { it["check"] }, looked.dig("data", "checks").map { it["check"] }, voice
      assert_equal "Checagens feitas agora.", looked["summary"]
    end
    assert_empty Event.where("action LIKE 'health_%'")
  end

  test "fixes what is safe for him and with his words, and for no other voice" do
    { relay: 200, agent: 403, unattended: 403 }.each do |voice, status|
      [ settings_health_finding_fix_path("instance"), settings_health_safe_fixes_path ].each do |path|
        @health_machine.mode = 0o755
        call voice, path
        assert_equal [ status, status == 200 ? 0o700 : 0o755 ], [ response.status, @health_machine.mode ], "#{voice} #{path}"
      end
    end

    assert_equal [ "pode ligar" ], Event.where(action: "health_instance_repaired").distinct.pluck(:quote)
    @health_machine.mode = 0o700
    call :agent, settings_health_safe_fixes_path
    assert_response :forbidden, "an owner act is refused with nothing to fix too"
  end

  test "lets an agent alone put the search right, the one fix that is a fact" do
    Search.repair
    Search.index.remove(tasks(:forno))
    @health_machine.search_standing = Search::Standing.new

    call :agent, settings_health_finding_fix_path("search")
    assert_response :success
    assert_equal 1, Event.find_by!(action: "health_search_repaired").particulars["written"]
  end

  test "sends his page back to Saúde with why, when a fix has nothing to do" do
    sign_in_as_owner
    post settings_health_finding_fix_path("instance"), headers: { "Referer" => settings_url }

    assert_redirected_to settings_health_path
    assert_match "não há o que consertar agora", flash[:alert]
  end

  test "keeps how a relayed fix came in, and not in the event of his undo of it" do
    event = acting_as(:relay) { Current.set(via: "mcp") { Health::Fix.track("health_originals_repaired", particulars: { moves: [], check: "originals" }) } }
    assert_equal "mcp", event.particulars["via"]

    undone = acting_as(:owner) { event.undo; Event.order(:id).last }
    assert_equal [ event, false ], [ undone.undoes_event, undone.particulars.key?("via") ]
  end

  test "leaves a fix that is not safe to his own press on its card" do
    @health_machine.quick_checks["queue"] = "Page 7: btreeInitPage() returns error code 11"

    VOICES.each do |voice|
      call voice, settings_health_finding_fix_path("database")
      assert_equal "forbidden_presence", response.parsed_body.dig("error", "code"), voice
    end
    assert_empty @health_machine.reindexed

    sign_in_as_owner
    post settings_health_finding_fix_path("database")
    assert_equal %i[ queue ], @health_machine.reindexed.map(&:to_sym)
  end

  test "hands the support bundle to no token" do
    VOICES.each do |voice|
      call voice, settings_health_support_bundle_path
      assert_response :forbidden, voice
    end
  end

  private
    def release(version)
      package = "#{Update.release_name(version)}.tar.gz"
      { tag_name: "v#{version}", draft: false, prerelease: false,
        assets: [ package, "SHA256SUMS" ].map { { name: it, browser_download_url: "https://github.com/BVLCQ/Brain/releases/download/v#{version}/#{it}" } } }
    end
end
