require "test_helper"
require "open3"
require_relative "import_test_helper"

# `bin/rails import:check <folder>` (P1-20, spec/09 §3, §5, C-07): the import runs into a fresh database of its own, and
# the report goes to the terminal and to a file beside that database, outside the repository. The database the
# checkout serves is never touched, and the report holds counts and codes.
class Brain2Import::CheckTest < ActiveSupport::TestCase
  include ImportTestHelper

  setup do
    @reports = Dir.mktmpdir("brain-import-check-")
  end

  teardown do
    FileUtils.rm_rf(@reports)
  end

  test "writes the report beside a fresh database outside the repository, leaving this database as it was" do
    folder = instance([ owner_added, event(2, "action.opened", id: "TASK-0001", data: { "title" => "Pedir orçamento", "owner" => "voce" }),
      event(3, "message.drafted", id: "MSG-0001", data: { "to" => "voce", "text" => "Oi" }) ])

    check = acting_as(:owner) { Brain2Import::Check.new(folder, dir: @reports).tap(&:run) }

    assert check.ok?, check.error&.message
    assert check.report_path.start_with?(File.realpath(@reports)) || check.report_path.start_with?(@reports)
    assert_not check.report_path.start_with?(Rails.root.to_s)
    assert_equal check.report, File.read(check.report_path)
    assert File.file?(File.join(check.run_dir, Brain2Import::Check::DATABASE))
    assert_match "| action.opened | 1 | 1 | ✓ |", check.report
    assert_match "| message.drafted | 1 | 1 | ✓ |", check.report
    assert_match "Tarefas (mine/aberta): 1", check.report
    assert_match "- TASK: 1", check.report
    assert_match "- MSG: 1", check.report
    assert_equal 0, Person.count, "the database this test runs on is untouched"
  end

  test "names in the report what a source had that did not come, by its field and never its text" do
    folder = instance([ owner_added ], watch_toml: "[[source]]\nkey = \"slack-socios\"\nkind = \"slack\"\nchannel = \"#socios-demo\"\nnote = \"segredo-demo\"\n")

    check = acting_as(:owner) { Brain2Import::Check.new(folder, dir: @reports).tap(&:run) }

    assert_match "- slack-socios (source_fields_left · note)", check.report
    assert_no_match "segredo-demo", check.report
  end

  test "says in the report why nothing was imported" do
    folder = instance([ owner_added, "{\"seq\": 2," ])

    check = acting_as(:owner) { Brain2Import::Check.new(folder, dir: @reports).tap(&:run) }

    assert_not check.ok?
    assert_match "Nada foi importado: Brain 2: a linha 2 do livro-razão não pôde ser lida", File.read(check.report_path)
  end

  test "refuses to write the report inside the repository" do
    error = assert_raises(Brain::Extensions::Refused) { Brain2Import::Check.new(@instances, dir: Rails.root.join("tmp/import-check").to_s) }

    assert_equal :import_check_inside_repository, error.reason
    assert_match Brain2Import::Check::DIR_VARIABLE, error.message
  end

  test "runs from the command line, with the folder as the next word" do
    folder = instance([ owner_added ])
    env = { "RAILS_ENV" => "test", Brain2Import::Check::DIR_VARIABLE => @reports }

    out, err, status = Open3.capture3(env, "bin/rails", "import:check", folder.to_s, chdir: Rails.root.to_s)

    assert status.success?, err
    assert_match "# Conferência da importação do Brain 2", out
    assert_match "Relatório gravado em #{@reports}", out
    assert_equal 1, Dir[File.join(@reports, "*", Brain2Import::Check::REPORT)].size
  end
end
