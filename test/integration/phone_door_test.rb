require "test_helper"
require "support/phone_door"

# The phone's port in the whole of Rails (ADR-0035 items 2 and 3), closed: what its listener accepted gets nothing, whatever way is on
# and whatever it writes. That a real Puma's socket tells the two listeners apart is Brain::PhonePortTest's.
class PhoneDoorTest < ActionDispatch::IntegrationTest
  include PhoneDoor

  VERBS = %w[ GET HEAD POST PUT PATCH DELETE OPTIONS ].freeze

  test "answers 404 and nothing else to every route and verb, /up included, with no way on" do
    paths.each { |path| VERBS.each { |verb| assert_nothing door(verb, path), "#{verb} #{path}" } }
  end

  test "answers nothing with a way on either, by any name and with whatever a client brings" do
    open_way
    paths.each { |path| assert_nothing door("GET", path), path }

    get dev_session_path
    session = cookies.to_hash.map { |name, value| "#{name}=#{value}" }.join("; ")
    get root_path
    assert_response :success, "the computer's port answers as it always did"
    [ "localhost:8790", "127.0.0.1", HOST ].each do |host|
      assert_nothing door("GET", "/", host:, cookie: session), host
      assert_nothing door("POST", "/mcp", host:, HTTP_AUTHORIZATION: "Bearer x", HTTP_X_FORWARDED_HOST: "localhost"), host
    end
  end

  private
    def paths
      Rails.application.routes.routes.map { path_of(it) }.push("/up", "/cable", "/icon.png", "/assets/x.css", "/nada").uniq
    end

    def path_of(route)
      required = route.required_parts.index_with { "1" }
      route.path.spec.to_s.delete_suffix("(.:format)").gsub(/[:*](\w+)/) { required[$1.to_sym] || "1" }.delete("()")
    end
end
