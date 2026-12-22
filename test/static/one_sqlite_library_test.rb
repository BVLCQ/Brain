require "test_helper"

# One SQLite library in Brain's process (issue #74): Active Record's, the sqlite3 gem's. A second one on the live
# database drops the first one's POSIX locks when it closes, and rows already committed are lost. Fiddle and its kin are
# the way a second one gets in, so no code Brain serves loads a native library through them. Work that needs another
# SQLite needs a process of its own.
class OneSqliteLibraryTest < ActiveSupport::TestCase
  ROOTS = %w[ app lib config extensions ]
  EXTENSIONS = %w[ .rb .rake .erb .jbuilder ]
  SECOND_LIBRARY = /\b(?:fiddle|ffi|dlopen|libsqlite3|extralite)\b/i

  test "loads no second SQLite, through Fiddle or any other way" do
    offences = files.flat_map { |path| offences_in(path.read).map { |line, text| "#{path.relative_path_from(Rails.root)}:#{line}: #{text}" } }

    assert_empty offences, "Only the sqlite3 gem may open a database in Brain's process (issue #74):\n#{offences.join("\n")}"
  end

  test "scans the models, the libraries and the extensions" do
    scanned = files.map { it.relative_path_from(Rails.root).to_s }

    assert_includes scanned, "app/models/brain2/index.rb"
    assert_includes scanned, "lib/brain/updater/snapshot.rb"
    assert scanned.any? { it.start_with?("extensions/") }
  end

  test "flags every way in, and no comment or ordinary word" do
    [
      "require \"fiddle\"", "native = Fiddle.dlopen(name)", "Fiddle::Function.new(native[name], params, result)",
      "extend FFI::Library", "\"/opt/homebrew/opt/sqlite/lib/libsqlite3.dylib\"", "Extralite::Database.new(path)"
    ].each { |code| assert_equal 1, offences_in(code).size, code }

    [ "# never through Fiddle", "SQLite3::Database.new(path, readonly: true)", "adapter: \"sqlite3\"" ].each { |code| assert_empty offences_in(code), code }
  end

  private
    def files
      ROOTS.flat_map { |root| Rails.root.join(root).glob("**/*").select { it.file? && EXTENSIONS.include?(it.extname) } }
    end

    def offences_in(source)
      source.scrub.lines.each.with_index(1).filter_map do |text, line|
        [ line, text.strip ] if !text.lstrip.start_with?("#") && text.match?(SECOND_LIBRARY)
      end
    end
end
