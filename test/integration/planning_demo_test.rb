require "test_helper"

# L-05 on the bakery demo (P1-19), as Brain 2 fixed it in 2.62.0: a deliverable lists only the documents linked to it,
# one row per document (Original · Resumo), never its project's whole list. The demo links three documents to PROJ-1
# and one to PROJ-2 and PROJ-4 with its deliverable PROJ-2.2, so a page that listed a project's files under each
# deliverable would show them here. `reset` replaces the database it runs in, so the demo is built in a scratch
# database, as DemoContentTest does, and the test database comes back afterwards.
class PlanningDemoTest < ActionDispatch::IntegrationTest
  self.use_transactional_tests = false

  setup do
    @connected = ActiveRecord::Base.connection_db_config
    @scratch = Rails.root.join("tmp/planning_demo_test-#{Process.pid}.sqlite3")
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: @scratch.to_s)
    DemoContent.reset
    get dev_session_path
  end

  teardown do
    ActiveStorage::Blob.find_each { it.service.delete(it.key) } if ActiveStorage::Blob.table_exists?
  ensure
    ActiveRecord::Base.establish_connection(@connected)
    FileUtils.rm_f(Dir[@scratch.to_s + "*"])
  end

  test "lists under each deliverable of the demo only its own documents, one row per document (L-05)" do
    own = Artifact.where.not(deliverable_code: nil).to_h { [ it.deliverable_code, [ it.original.code ] ] }
    assert_equal [ "PROJ-2.2" ], own.keys, "the demo links one document to a deliverable"
    assert_operator LinkedFiles.new("PROJ-1").files.size, :>=, 3, "the demo's PROJ-1 holds several documents of its own"

    Deliverable.includes(:project).find_each do |deliverable|
      get Nav.record_path(deliverable.code)

      assert_response :success, deliverable.code
      assert_select "[data-column=tasks] h2", text: "#{deliverable.title} · #{deliverable.code}"
      assert_equal own.fetch(deliverable.code, []), css_select("[data-column=tasks] [data-file]").map { it["data-file"] }, deliverable.code
    end
  end

  test "opens the demo's document in the reader from its own deliverable, as Original and Resumo" do
    code = Artifact.find_by!(deliverable_code: "PROJ-2.2").original.code
    get "/planejamento/PROJ-2.2"

    assert_select "[data-files] summary", text: "1 arquivo deste entregável"
    assert_select "[data-files] li[data-file=#{code}]", text: /1:1 com Marina-demo\s+Original\s+·\s+Resumo/ do
      assert_select "a[href=?]", "/documentos/#{code}?aba=original", text: "Original"
      assert_select "a[href=?]", "/documentos/#{code}?aba=resumo", text: "Resumo"
    end
  end

  test "lists on every goal page each deliverable with only its own documents (L-05)" do
    Goal.find_each do |goal|
      get "/planejamento/#{goal.code}?aba=projetos"

      assert_response :success, goal.code
      rows = css_select("[data-deliverable]").to_h { [ it["data-deliverable"], it.css("[data-file]").map { |file| file["data-file"] } ] }
      expected = goal.plan_deliverables.to_h { [ it.code, Artifact.of_deliverable(it.code).map { |artifact| artifact.original.code } ] }
      assert_equal expected, rows, goal.code
    end
  end
end
