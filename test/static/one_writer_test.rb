require "test_helper"

# One writer (C-06, ADR-0001 §6): rows change only inside the domain methods in app/models/, which record their event.
# Outside app/models/, no code calls a bulk or callback-skipping writer, nor sends raw SQL writes.
class OneWriterTest < ActiveSupport::TestCase
  ROOTS = %w[ app lib config extensions db/seeds.rb db/seeds ]
  EXTENSIONS = %w[ .rb .rake .erb .jbuilder ]
  MODELS = "app/models/"

  # The only exception is the one-time Brain 2 importer (ADR-0001 §6). Its Core half lives in app/models/brain2/ and its
  # extension half writes through import entries, so neither needs a bulk writer; a file that does is listed here.
  ALLOWED = []

  WRITERS = /\.(?:update_columns?|update_all|insert_all!?|upsert_all|upsert|delete_all|delete_by|destroy_all|update_counters|
    increment_counter|decrement_counter|exec_insert|exec_update|exec_delete)\b/x
  # SQL keywords in capitals anywhere (heredocs included), or in any case on a line that runs SQL.
  RAW_SQL_WRITES = /\b(?:INSERT\s+(?:OR\s+\w+\s+)?INTO|REPLACE\s+INTO|UPDATE\s+["`]?\w+["`]?\s+SET|DELETE\s+FROM)\b/
  RAW_SQL_CALLS = /\b(?:execute|exec_query|query)\b.*\b(?:insert|replace|update|delete)\b/i

  test "finds no writer outside app/models" do
    offences = files.flat_map { |path| offences_in(path.read).map { |line, text| "#{path.relative_path_from(Rails.root)}:#{line}: #{text}" } }

    assert_empty offences, "Write through a domain method in app/models/ (C-06):\n#{offences.join("\n")}"
  end

  test "scans the code outside app/models" do
    scanned = files.map { |path| path.relative_path_from(Rails.root).to_s }

    assert_includes scanned, "app/controllers/application_controller.rb"
    assert_includes scanned, "config/routes.rb"
    assert scanned.none? { |path| path.start_with?(MODELS) }
  end

  test "flags every writer and every raw SQL write" do
    [
      "task.update_columns(status: \"feita\")", "task.update_column(:status, \"feita\")", "Task.update_all(status: 1)",
      "Task.insert_all(rows)", "Task.insert_all!(rows)", "Task.upsert_all(rows)", "Task.upsert(row)", "Task.delete_all",
      "Task.delete_by(id: 1)", "Task.destroy_all", "Task.update_counters(1, n: 1)", "Task.increment_counter(:n, 1)",
      "connection.exec_update(sql)", "connection.execute(\"UPDATE tasks SET status = 'feita'\")",
      "connection.execute(\"DELETE FROM events\")", "execute \"INSERT INTO tasks (title) VALUES ('x')\"",
      "execute \"insert or replace into tasks values (1)\"", "execute 'REPLACE INTO tasks VALUES (1)'"
    ].each { |code| assert_equal 1, offences_in(code).size, code }
  end

  test "ignores comments, reads and ordinary words" do
    [
      "# Task.update_all is forbidden here", "Task.where(status: \"aberta\").count", "Task.find(1).close(how: \"ok\")",
      "list.insert(0, item)", "t(\".update\")", "select * from tasks", "puts \"Delete from the list\""
    ].each { |code| assert_empty offences_in(code), code }
  end

  private
    def files
      ROOTS.flat_map { |root| expand(Rails.root.join(root)) }
        .reject { |path| path.to_s.start_with?(Rails.root.join(MODELS).to_s) }
        .reject { |path| ALLOWED.include?(path.relative_path_from(Rails.root).to_s) }
    end

    def expand(path)
      if path.directory?
        path.glob("**/*").select { |file| file.file? && EXTENSIONS.include?(file.extname) }
      elsif path.file?
        [ path ]
      else
        []
      end
    end

    def offences_in(source)
      source.each_line.with_index(1).filter_map do |text, line|
        [ line, text.strip ] if !text.lstrip.start_with?("#") && [ WRITERS, RAW_SQL_WRITES, RAW_SQL_CALLS ].any? { text.match?(it) }
      end
    end
end
