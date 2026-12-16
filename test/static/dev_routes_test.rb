require "test_helper"
require "open3"

# Development-only routes (/dev/session, /styleguide) exist in development and test, never in the production route
# set (docs/engineering/testing.md §5, live-testing.md §3, ui-style.md §2).
class DevRoutesTest < ActiveSupport::TestCase
  DEV_ROUTE = %r{\A/(dev|styleguide)(/|\(|\z)}

  test "serves /dev/session and /styleguide in test" do
    paths = route_paths(Rails.application.routes)

    assert_includes paths, "/dev/session(.:format)"
    assert_includes paths, "/styleguide(.:format)"
  end

  test "keeps every development-only route out of the production route set" do
    paths = production_route_paths

    assert_includes paths, "/release(.:format)", "the production route set was not read"
    assert_includes paths, "/session/new(.:format)"
    assert_empty paths.grep(DEV_ROUTE)
  end

  private
    def route_paths(routes)
      routes.routes.map { it.path.spec.to_s }
    end

    def production_route_paths
      Dir.mktmpdir do |data_dir|
        env = { "RAILS_ENV" => "production", "SECRET_KEY_BASE_DUMMY" => "1", "BRAIN_DATA_DIR" => data_dir }
        script = 'puts "ROUTES=" + Rails.application.routes.routes.map { it.path.spec.to_s }.to_json'
        stdout, stderr, status = Open3.capture3(env, "bin/rails", "runner", script, chdir: Rails.root.to_s)
        assert status.success?, stderr

        JSON.parse(stdout[/^ROUTES=(.*)$/, 1])
      end
    end
end
