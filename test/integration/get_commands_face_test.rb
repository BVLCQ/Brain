require "test_helper"

# GET commands (spec/03 §1, #313): a JSON-only read refuses HTML and `Accept: */*` before the action, and every GET
# command's params are judged on every face it answers.
class GetCommandsFaceTest < ActionDispatch::IntegrationTest
  include CatalogSamples

  setup { get dev_session_path }

  test "refuses every JSON-only GET outside the JSON face before anything runs, and serves every GET page" do
    get_commands.each do |entry|
      path = filled_path(entry)
      params = entry.example

      if entry.declaration.ui
        get path, params: params
        assert_response :success, entry.name
      else
        [ {}, { "Accept" => "*/*" } ].each do |headers|
          assert_no_difference [ -> { Event.count }, -> { EgressEntry.count } ], "#{entry.name} #{headers.inspect}" do
            get path, params: params, headers: headers
          end
          assert_response :not_acceptable, "#{entry.name} #{headers.inspect}"
        end
      end
    end
  end

  test "judges a GET command's params on the HTML face as on the JSON face" do
    get "/configuracoes.json", params: { extra: "nao" }
    assert_response :bad_request
    assert_equal "extra", response.parsed_body.dig("error", "field")

    error = assert_raises(Brain::Error::Usage) { get "/configuracoes", params: { extra: "nao" } }
    assert_equal "extra", error.details[:field]
  end

  private
    def get_commands
      Brain::Commands::Catalog.entries.select { it.verb == "GET" }
    end

    def filled_path(entry)
      sample = CatalogSamples::SAMPLES[entry.name]
      sample = instance_exec(&sample) if sample.respond_to?(:call)
      path = entry.path.dup
      (sample || {}).each { |key, value| path = path.sub(":#{key}", value.to_s) }
      path
    end
end
