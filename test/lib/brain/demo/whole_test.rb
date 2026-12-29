require "test_helper"
require_relative "../../../support/demo_fixtures"

# A whole demo, with nothing stood in for: the real supervisor, a real Brain in production mode with the bakery's data, used
# over HTTP by a signed-in browser, and closed. The folder that stands for the owner's data is byte for byte the same after.
class Brain::Demo::WholeTest < ActiveSupport::TestCase
  include DemoFixtures

  setup do
    @health_machine.remove
    @health_machine.data_dir = @owner
    @base_before, @availability = Demo.base, Demo.availability
    base = @base
    Demo.base = -> { base }
    Demo.availability = -> { true }
    WebMock.disable!
  end

  teardown do
    WebMock.enable!
    Demo.base, Demo.availability = @base_before, @availability
  end

  test "opens, is used and closes, and the owner's data is byte for byte the same" do
    @owner.join("storage").mkdir
    { "storage/production.sqlite3" => "linhas do dono", "storage/production.sqlite3-wal" => "", "launch-code" => "codigo", "master.key" => "segredo" }.each do |name, bytes|
      @owner.join(name).write(bytes)
    end
    before = picture_of(@owner)
    left, other = left_folder, left_folder(key: "c" * 12)

    demo = acting_as(:owner) { Demo.open }
    folder = demo_folders.find { ![ left.path, other.path ].include?(it.path) }
    wait_until("the demo to be ready: #{folder.path}", seconds: 500) { demo.ready? || !demo.running? }
    assert_equal "ready", demo.state, -> { folder.log.read.last(3000) }

    assert_equal [ false, true ], [ left.path.exist?, other.path.exist? ], "its supervisor deleted what this Brain's last one left"
    entered = get(URI(acting_as(:owner) { demo.link }))
    cookie = entered["set-cookie"].split(";").first
    assert_match(/\A_brain_demo_session_\h{12}=/, cookie, "a cookie of its own, since cookies ignore ports")
    home = URI(entered["location"])
    page = get(home + "/tarefas/nova", "Cookie" => cookie)
    assert_equal "200", page.code
    made = Net::HTTP.post(home + "/tarefas", URI.encode_www_form("task[title]" => "Testar a massa de Natal", "task[list]" => "mine"),
      "Accept" => "text/html", "Cookie" => page["set-cookie"]&.split(";")&.first || cookie, "X-CSRF-Token" => Nokogiri::HTML(page.body).at("meta[name=csrf-token]")["content"])
    assert_equal "303", made.code, made.body
    assert_includes get(home + "/tarefas?visao=lista", "Cookie" => cookie).body.force_encoding("UTF-8"), "Testar a massa de Natal"

    acting_as(:owner) { demo.close }
    wait_until("the demo to close") { !folder.path.exist? }
    assert Outbound::Loopback.port_free?(home.port)
    assert_equal before, picture_of(@owner)
    assert_equal [ other.path, @owner ].sort, @base.children.sort
  end

  private
    def get(uri, headers = {}) = Net::HTTP.start(uri.host, uri.port, read_timeout: 60) { it.get(uri.request_uri, headers) }
end
