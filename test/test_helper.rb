ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "webmock/minitest"
require "vcr"

WebMock.disable_net_connect!(allow_localhost: true)

VCR.configure do |config|
  config.cassette_library_dir = Rails.root.join("test/vcr_cassettes")
  config.hook_into :webmock
  config.allow_http_connections_when_no_cassette = true
  config.default_cassette_options = {
    record: :none,
    match_requests_on: %i[method uri body]
  }
end

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # The presences a domain method is tested under (AGENTS.md, Testing): the owner, an agent, an agent relaying the
    # owner's words, an unattended Auto-sync run, and the system's own steps.
    PRESENCE_CASES = {
      owner: { presence: "owner" },
      agent: { presence: "agent", actor_name: "claude-code" },
      relay: { presence: "agent", actor_name: "claude-code", quote: "pode registrar" },
      unattended: { presence: "unattended", actor_name: "auto-sync" },
      system: { presence: "system" }
    }.freeze

    def acting_as(who, &)
      Current.set(**PRESENCE_CASES.fetch(who), &)
    end

    # What an agent's or an unattended run's fact must state; the owner and the system have defaults.
    def provenance_of(who)
      who.in?(%i[ agent unattended ]) ? { prov: "observado", source: "SRC-0001" } : {}
    end
  end
end

# Brain answers loopback names only (spec/01 §8), so every integration session talks to 127.0.0.1.
class ActionDispatch::IntegrationTest
  def create_session(app)
    super.tap { it.host! "127.0.0.1" }
  end
end

# The task fixtures are read on Monday 14 December 2026, in the zone set below (test/fixtures/tasks.yml).
module TaskTestHelper
  extend ActiveSupport::Concern

  included do
    setup do
      Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
      travel_to Time.utc(2026, 12, 14, 15)
    end
  end
end
