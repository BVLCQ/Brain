require "test_helper"

class CodeableTest < ActiveSupport::TestCase
  # A throwaway record: the domain models arrive from P1-03 on. Its table is a plain one the test transaction rolls
  # back, not a temporary one: Rails sees no temporary table, generates no attribute methods for it and so skips the
  # attr_readonly guard a real model has.
  class Chore < ApplicationRecord
    self.table_name = "codeable_test_chores"

    include Codeable

    self.code_prefix = "TASK"
  end

  setup do
    ActiveRecord::Base.connection.create_table :codeable_test_chores, force: true do |t|
      t.string :code, null: false
      t.string :status, null: false, default: "aberta"
      t.string :merged_into
      t.index :code, unique: true
    end
  end

  test "assigns the next code of its prefix on create" do
    assert_equal %w[ TASK-0001 TASK-0002 ], 2.times.map { Chore.create!.code }
  end

  test "uses the code as its URL parameter" do
    assert_equal "TASK-0001", Chore.create!.to_param
  end

  test "finds a record by any form of its code" do
    chore = Chore.create!

    [ "TASK-0001", "task-1", "A-0001", "a-1", " A-0001\u2028" ].each do |input|
      assert_equal chore, Chore.find_by_code!(input), input.inspect
    end
  end

  test "answers not found for an unknown code or a non-code" do
    Chore.create!

    [ "TASK-0002", "marina-demo", "", nil ].each do |input|
      assert_raises(ActiveRecord::RecordNotFound, input.inspect) { Chore.find_by_code!(input) }
    end
  end

  # test_brain.py::IdsTests::test_ledger_still_in_old_names_is_readable_and_continues_in_the_new_ones (R01-42).
  test "never reuses a code after a drop, a merge or a delete" do
    dropped, merged, deleted = 3.times.map { Chore.create! }
    dropped.update!(status: "descartada")
    merged.update!(status: "descartada", merged_into: dropped.code)
    deleted.destroy!

    assert_equal "TASK-0004", Chore.create!.code

    Chore.delete_all
    assert_equal "TASK-0005", Chore.create!.code
  end

  test "keeps no code from a create that rolled back" do
    Chore.transaction do
      Chore.create!
      raise ActiveRecord::Rollback
    end

    assert_equal "TASK-0001", Chore.create!.code
  end

  # test_brain.py::IdsTests::test_legacy_input_is_stored_in_the_new_format_and_sequence_continues (R01-41, C-04).
  test "stores an imported legacy code in the current form and continues after it" do
    assert_equal "TASK-0146", Chore.create!(code: "A-0146").code
    assert_equal "TASK-0147", Chore.create!.code
  end

  test "refuses a given code of another prefix or that is not a code" do
    assert_no_difference -> { IdSequence.count } do
      [ "DEC-0001", "G1", "marina-demo" ].each do |code|
        chore = Chore.new(code:)

        assert_not chore.valid?, code
        assert chore.errors.of_kind?(:code, :invalid), code
      end
    end
  end

  test "raises on a changed code and keeps the stored one" do
    chore = Chore.create!

    assert_raises(ActiveRecord::ReadonlyAttributeError) { chore.update!(code: "TASK-0099") }
    assert_equal "TASK-0001", chore.reload.code
  end
end
