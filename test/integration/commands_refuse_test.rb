require "test_helper"

# A command that is given less than it needs, or something that is not what it takes, refuses in words and never breaks (F-06):
# every command of the catalog, the official extensions' among them, with each of its params left out and each written wrong, over
# the JSON face, which the CLI and /mcp call too.
class CommandsRefuseTest < ActionDispatch::IntegrationTest
  include TestExtension, CommandControls, SweepMemoryRuns

  # What is no text, no list, no number and no choice of any param, and a text that is empty or that no database keeps.
  WRONG = [ nil, "", "texto", 7, [ nil ], { "a" => 1 }, "a\u0000b" ].freeze

  setup { get dev_session_path }

  test "refuses a call with a param left out or written wrong, and never breaks" do
    serve_every_command
    broken = Brain::Commands::Catalog.entries.flat_map do |entry|
      path, given = path_for(entry), example_for(entry).deep_stringify_keys
      calls = given.keys.map { [ "without #{it}", given.except(it) ] } + [ [ "with nothing", {} ] ] +
        entry.declaration.params.keys.product(WRONG).map { |param, wrong| [ "#{param}: #{wrong.inspect}", given.merge(param => wrong) ] }

      calls.filter_map { |how, params| breaks(entry, path, params)&.then { "#{entry.name} #{how}: #{it}" } }
    end

    assert_empty broken
  end

  private
    # What the call broke with, or nil when it was answered.
    def breaks(entry, path, params)
      if entry.verb == "GET" then get "#{path}.json", params: params
      else process entry.verb.downcase.to_sym, "#{path}.json", params:, as: :json
      end
      response.status if response.status >= 500
    rescue => raised
      "#{raised.class}: #{raised.message.lines.first.to_s.truncate(160)} at #{Rails.backtrace_cleaner.clean(raised.backtrace).first}"
    end
end
