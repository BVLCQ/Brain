# `bin/rails import:check <folder>` (spec/09 §5): imports a copy of a Brain 2 instance into a fresh database outside the
# repository and prints the check report, which it also writes beside that database. Rake reads every word after the
# task as another task, so the folder is declared as one that does nothing; the check exits before Rake reaches it.
# `bin/rails "import:check[<folder>]"` works too.
words = Rake.application.top_level_tasks
check_folder = words[words.index("import:check") + 1] if words.include?("import:check")
task(check_folder) { } if check_folder

namespace :import do
  desc "Import a copy of a Brain 2 instance into a fresh database and write the check report (spec/09 §3; never into the repository)"
  task :check, [ :folder ] => :environment do |_, args|
    folder = args[:folder].presence || check_folder
    abort I18n.t("brain2_import.check.usage") if folder.blank?

    check = Brain2Import::Check.new(folder)
    check.run
    $stdout.puts check.report, "", I18n.t("brain2_import.check.written", path: check.report_path)
    exit(check.ok? ? 0 : 1)
  end
end
