require "test_helper"
require "rake"

# `bin/rails originals:check` (P-05): the folder is for looking, not for editing, so a file renamed or moved there by
# hand is reported by a task anyone can run, before Saúde shows it (P2-11).
class OriginalsRakeTest < ActiveSupport::TestCase
  include TaskTestHelper

  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("originals:check")
    Rake::Task["originals:check"].reenable
  end

  test "originals:check says every file is in place" do
    output, status = check

    assert_equal [ 0, "every original's file is in place\n" ], [ status, output ]
  end

  test "originals:check reports a file renamed by hand, and fails" do
    original = acting_as(:owner) { Original.capture(io: StringIO.new("Receita do pão de mel"), filename: "pao-de-mel.md") }
    stored = File.join(ActiveStorage::Blob.service.root, original.file.key)
    File.rename(stored, stored.sub("pao-de-mel.md", "pao-de-mel-renomeado.md"))

    output, status = check

    assert_equal 1, status
    assert_match "file missing: 1", output
    assert_match "#{original.code} · pao-de-mel.md · 2026/12/documents/pao-de-mel.md", output
    assert_equal [ original ], Original.missing_files
  end

  private
    def check
      output = StringIO.new
      stdout, $stdout = $stdout, output
      Rake::Task["originals:check"].invoke
      [ output.string, 0 ]
    rescue SystemExit => exit
      [ output.string, exit.status ]
    ensure
      $stdout = stdout
    end
end
