require "test_helper"

# `people.resolve` (spec/03 §5, issue 319): who a name, another name or an e-mail is, for an agent that is about to mention
# somebody. One person, the candidates, or "Não consta": never a guess, and never a second record of someone Brain knows.
class PeopleResolveTest < ActionDispatch::IntegrationTest
  include McpCalls, TaskTestHelper

  test "answers the one person a name, another name, a slug or an e-mail names, whatever its case, accents and spaces" do
    { "Marina-demo" => "marina-demo", "MARI-DEMO" => "marina-demo", "@marina-demo" => "marina-demo", "marina-demo@example.com" => "marina-demo",
      "sonia-demo\u2028contadora\u0085" => "sonia-demo", "\u2029Sônia-demo " => "sonia-demo", "eu" => "voce" }.each do |who, slug|
      resolve who
      assert_response :success, who.inspect
      assert_equal slug, response.parsed_body.dig("data", "person", "slug"), who.inspect
    end

    resolve "Mari-demo"
    assert_equal({ "slug" => "marina-demo", "name" => "Marina-demo", "role" => "sócia, chef de confeitaria", "relation" => "sócia",
      "email" => "marina-demo@example.com", "aliases" => %w[ Chef-demo Mari-demo ] }, response.parsed_body.dig("data", "person").tap { it["aliases"].sort! })
    assert_equal "Marina-demo (marina-demo)", response.parsed_body["summary"]
  end

  test "answers a merged person as the one who absorbed them" do
    Person.create!(slug: "marina-demo-2", name: "Marina-demo Duplicada", merged_into: people(:marina_demo))

    resolve "Marina-demo Duplicada"
    assert_equal "marina-demo", response.parsed_body.dig("data", "person", "slug")
  end

  test "answers the candidates of a name several people answer to, and chooses none" do
    [ "Chef-demo", "ch" ].each do |who|
      resolve who
      assert_response :conflict, who
      error = response.parsed_body["error"]
      assert_equal [ "ambiguous", %w[ heitor-demo marina-demo ] ], [ error["code"], error["candidates"].sort ], who
    end
  end

  test "lists the first twenty of many, says how many there are and how to ask for one" do
    Person.insert_all!((1..21).map { |at| { slug: "ana-demo-#{at}", name: "Ana-demo #{at}", created_at: Time.current, updated_at: Time.current } })
    resolve "ana-demo"

    assert_response :conflict
    error = response.parsed_body["error"]
    assert_equal [ (1..20).map { "ana-demo-#{it}" }, 21 ], error.values_at("candidates", "candidates_total")
    assert_match(/21 pessoas respondem por ele, e estas são as primeiras 20: ana-demo-1, .+ diga o nome inteiro ou o e-mail/, error["message"])
    assert_no_match(/ana-demo-21/, response.body)

    Person.find_by!(slug: "ana-demo-21").destroy!
    resolve "ana-demo"
    assert_equal [ 20, false ], response.parsed_body["error"].then { [ it["candidates"].size, it.key?("candidates_total") ] }
  end

  test "answers Não consta for a name nobody has, and for a text with no name in it" do
    [ "Fulana de Tal", "...", " ", "\u2028" ].each do |who|
      resolve who
      assert_response :not_found, who.inspect
      assert_equal "not_found", response.parsed_body.dig("error", "code")
      assert_match(/\ANão consta: /, response.parsed_body.dig("error", "message"))
    end
  end

  test "refuses a call with no name, one too long, and any other param" do
    resolve nil
    assert_equal [ "usage", "who" ], response.parsed_body["error"].values_at("code", "field")
    resolve "x" * 321
    assert_equal [ "usage", "who" ], response.parsed_body["error"].values_at("code", "field")
    resolve "Marina-demo", create: true
    assert_equal [ "usage", "create" ], response.parsed_body["error"].values_at("code", "field")
  end

  test "answers every presence the same, by JSON and by brain_people, and records nothing" do
    answers = %i[ read write relay unattended ].flat_map do |kind|
      token = mcp_token(kind)
      assert_no_difference [ -> { Event.count }, -> { Person.count } ], kind do
        [ "Mari-demo", "Chef-demo", "Fulana de Tal" ].map do |who|
          resolve who, token: token
          json = response.parsed_body
          body, error = mcp_call("brain_people", { action: "resolve", params: { who: } }, token:)
          assert_equal [ json, !json["ok"] ], [ body, error == true ], "#{kind} #{who}"
          json
        end
      end
    end
    assert_equal 3, answers.uniq.size

    reset!
    get "/pessoas/nomes/resolucao.json", params: { who: "Mari-demo" }
    assert_response :unauthorized
  end

  private
    def resolve(who, token: nil, **others)
      if token
        reset!
        headers = { "Authorization" => "Bearer #{token}" }
      else
        get dev_session_path
      end

      get "/pessoas/nomes/resolucao.json", params: { who: }.compact.merge(others), headers: headers
    end
end
