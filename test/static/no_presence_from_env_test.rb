require "test_helper"

# Presence comes from the token, never from an environment variable (D-10, L-02). Brain 2 read BRAIN_NIGHTLY and
# BRAIN_AGENT through one helper (test_nightly_flag.py::SingleReaderGuardTest); Brain 3 has no reader at all: no code
# reads a presence, an agent flag or a nightly flag from the environment.
class NoPresenceFromEnvTest < ActiveSupport::TestCase
  ROOTS = %w[ app lib config bin extensions ].freeze
  EXTENSIONS = %w[ .rb .rake .erb ].freeze
  # Reading `.presence` is Rails' blank-to-nil (`ENV["X"].presence || default`), not a presence; setting it is.
  FLAG = /(?:NIGHTLY|BRAIN_AGENT|(?<!\.)PRESENCE|\.presence\s*=(?![=~>])|UNATTENDED|AUTO_?SYNC)/i
  READ = /\b(?:ENV|getenv)\b/

  test "finds no presence read from the environment" do
    offences = files.flat_map { |path| offences_in(path.read).map { |line, text| "#{path.relative_path_from(Rails.root)}:#{line}: #{text}" } }

    assert_empty offences, "Presence comes from Current, set from the session or the token (D-10):\n#{offences.join("\n")}"
  end

  test "flags every way of reading a flag, and nothing else" do
    [
      "ENV[\"BRAIN_NIGHTLY\"]", "ENV.fetch(\"BRAIN_AGENT\", nil)", "ENV[\"BRAIN_PRESENCE\"].presence", "ENV.key?(\"BRAIN_NIGHTLY\")",
      "Current.presence = ENV[\"AUTOSYNC\"] ? \"unattended\" : \"owner\"", "nightly = ENV.to_h[\"brain_nightly\"]",
      "Current.presence = ENV[\"MODE\"]"
    ].each { |code| assert_equal 1, offences_in(code).size, code }

    [
      "# BRAIN_NIGHTLY is gone: presence comes from the token", "ENV[\"TZ\"]", "Current.presence = \"unattended\"",
      "ENV.fetch(\"PORT\", 3000)", "dir = ENV[\"BRAIN_IMPORT_CHECK_DIR\"].presence || Dir.tmpdir"
    ].each { |code| assert_empty offences_in(code), code }
  end

  private
    def files
      ROOTS.flat_map { |root| Rails.root.join(root).glob("**/*") }.select { it.file? && (EXTENSIONS.include?(it.extname) || it.extname.empty?) }
    end

    def offences_in(source)
      source.each_line.with_index(1).filter_map do |text, line|
        [ line, text.strip ] if !text.lstrip.start_with?("#") && READ.match?(text) && FLAG.match?(text)
      end
    end
end
