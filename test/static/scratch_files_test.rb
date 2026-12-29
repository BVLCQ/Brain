require "test_helper"

# A test names files by how they start through ScratchDatabase alone, which deletes nothing when there is no name.
class ScratchFilesTest < ActiveSupport::TestCase
  BY_NAME = /Dir(?:\[|\.glob\()\s*(?:"\#\{[^}]+\}\*|@?\w+(?:\.to_s)? \+ "\*)/
  OF_THE_ENVIRONMENT = /(?:remove_entry\w*|rm\w*)[( ]+ENV\b/

  test "names no files by their start outside ScratchDatabase" do
    assert_empty lines_like(BY_NAME), "use ScratchDatabase.remove, or .files"
    [ 'Dir["#{@scratch}*"]', 'Dir[@scratch.to_s + "*"]', 'Dir.glob("#{path}*")' ].each { assert_match BY_NAME, it }
  end

  # In a teardown whose setup failed, the folder the environment names is still the one of whoever runs the tests.
  test "deletes no folder by what the environment names" do
    assert_empty lines_like(OF_THE_ENVIRONMENT), "keep the folder the test made, and delete that one"
    assert_match OF_THE_ENVIRONMENT, 'FileUtils.remove_entry(ENV["BRAIN_DATA_DIR"])'
  end

  test "removes a scratch database with the files beside it" do
    path = Rails.root.join("tmp/scratch_files-#{Process.pid}.sqlite3")
    files = [ "", "-wal", "-shm" ].map { Pathname("#{path}#{it}") }.each { it.write("x") }

    ScratchDatabase.remove(path)

    assert files.none?(&:exist?)
  end

  test "deletes nothing without a name, and refuses any other place" do
    ScratchDatabase.remove(nil)
    [ "", "Gemfile", "/tmp/a.sqlite3", Rails.root.join("tmp/*.sqlite3"), Rails.root.join("db/a.sqlite3"), Rails.root.join("tmp") ].each do |path|
      assert_raises(ArgumentError, path.to_s) { ScratchDatabase.remove(path) }
    end

    assert_path_exists Rails.root.join("Gemfile")
  end

  private
    def lines_like(pattern)
      Rails.root.glob("test/**/*.rb").without(Pathname(__FILE__), Rails.root.join("test/support/scratch_database.rb"))
        .flat_map { |file| file.each_line.with_index(1).filter_map { |line, number| "#{file.relative_path_from(Rails.root)}:#{number}" if line.match?(pattern) } }
    end
end
