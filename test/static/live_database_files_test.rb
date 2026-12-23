require "test_helper"

# A live database's files are SQLite's alone (issue #89, ADR-0001's amendment): closing a plain copy or read of one, in the
# process that serves Brain, drops the locks Active Record's connections hold, and committed rows are lost. Whoever takes
# such a file whole has to name its -wal and -shm, so no code Brain serves names them but the two that work while no
# connection is open. This does not see a copy of the whole storage folder, or a read of the main file alone, which drops
# half of the locks: Health::LiveDatabaseTest shows the loss itself, and review-pitfalls 15a asks the question.
class LiveDatabaseFilesTest < ActiveSupport::TestCase
  ROOTS = %w[ app lib config extensions ]
  EXTENSIONS = %w[ .rb .rake .erb .jbuilder ]
  SIDE_FILES = /-(?:wal|shm)\b/
  WITH_NO_CONNECTION_OPEN = {
    "lib/brain/storage_location.rb" => "renames the sets, before Puma's app opens a database or on a copy Brain does not use",
    "lib/brain/updater/snapshot.rb" => "a script's own process, with Brain stopped"
  }

  test "names no live database's -wal or -shm in the code Brain serves" do
    offences = files.reject { WITH_NO_CONNECTION_OPEN.key?(relative(it)) }.flat_map do |path|
      offences_in(path.read).map { |line, text| "#{relative(path)}:#{line}: #{text}" }
    end

    assert_empty offences, "Copy a live database through SQLite (VACUUM INTO, or the online backup), never its files (issue #89):\n#{offences.join("\n")}"
  end

  test "flags the side files however they are named, and no comment, and excepts only files that name them" do
    [ '[ "", "-wal", "-shm" ].each { FileUtils.cp("#{file}#{it}", folder) }', 'Digest::SHA256.file("#{path}-wal")', 'file.sub_ext(".sqlite3-shm").read' ]
      .each { |code| assert_equal 1, offences_in(code).size, code }
    [ "# with its -wal and -shm", 'execute("VACUUM INTO ?", [ target ])', 'title: "-walnut"' ].each { |code| assert_empty offences_in(code), code }

    WITH_NO_CONNECTION_OPEN.each_key { |path| assert_not_empty offences_in(Rails.root.join(path).read), "#{path} needs no exception" }
  end

  private
    def files
      ROOTS.flat_map { |root| Rails.root.join(root).glob("**/*").select { it.file? && EXTENSIONS.include?(it.extname) } }
    end

    def relative(path) = path.relative_path_from(Rails.root).to_s

    def offences_in(source)
      source.scrub.lines.each.with_index(1).filter_map do |text, line|
        [ line, text.strip ] if !text.lstrip.start_with?("#") && text.match?(SIDE_FILES)
      end
    end
end
