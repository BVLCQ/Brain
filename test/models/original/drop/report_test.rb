require "test_helper"

# The drop's report (P3-12): the paths of the owner's files, kept on the server for the one page that shows them, and
# nowhere longer than that.
class Original::Drop::ReportTest < ActiveSupport::TestCase
  LISTS = { "skipped" => { "count" => 1, "items" => [ "/pasta/atalho" ] } }.freeze

  test "is the owner's alone, read once, and gone" do
    id = Original::Drop::Report.keep(LISTS)

    assert_equal 0o600, file(id).stat.mode & 0o777
    assert_equal LISTS, Original::Drop::Report.take(id)
    assert_nil Original::Drop::Report.take(id)
    assert_not file(id).exist?
  end

  test "goes at the first look at Documentos an hour on, when nobody read it" do
    unread, fresh = Original::Drop::Report.keep(LISTS), Original::Drop::Report.keep(LISTS)
    File.utime(61.minutes.ago.to_time, 61.minutes.ago.to_time, file(unread))

    assert_nil Original::Drop::Report.take(nil)

    assert_not file(unread).exist?
    assert_equal LISTS, Original::Drop::Report.take(fresh)
  end

  test "reads nothing but a report" do
    outside = Original::Shelf.workroom.join("fora").tap { |path| path.dirname.mkpath && path.write("{}") }

    [ "../fora", "fora", "", nil, "a" * 32, [ "a" ] ].each { assert_nil Original::Drop::Report.take(it) }
    assert outside.exist?
  ensure
    outside&.delete
  end

  test "answers no report, never an error, when the disk refuses it" do
    just = Original::Shelf.workroom.join("relatorios")
    FileUtils.rm_rf(just)
    just.dirname.mkpath
    just.write("no lugar da pasta")

    assert_nil Original::Drop::Report.keep(LISTS)
  ensure
    FileUtils.rm_rf(just)
  end

  private
    def file(id)
      Original::Shelf.workroom.join("relatorios", id)
    end
end
