require "fileutils"

# The database a test builds for itself under tmp/, and the files SQLite leaves beside it (-wal, -shm).
#
# A teardown runs even when the setup before it failed, as when another run holds the test database. The name is nil
# then, and "everything that starts with this name" became every visible file of the checkout: twelve were deleted once.
module ScratchDatabase
  FOLDER = Rails.root.join("tmp").to_s

  def self.remove(path) = (FileUtils.rm_rf(files(path)) if path)

  # The database and what SQLite left beside it.
  def self.files(path)
    raise ArgumentError, "#{path} is not a file under #{FOLDER}" unless File.dirname(File.expand_path(path.to_s)) == FOLDER && path.to_s.match?(/\A[^*?\[\]{}]+\.sqlite3\z/)

    Dir["#{path}*"]
  end
end
