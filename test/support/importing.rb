require_relative "brain2_folder"
require_relative "empty_brain"

# An import into a Brain that has records (P9-01c), on the scratch installation of Restoring: the bakery's Brain 2 in a folder, and the
# program that makes the new Brain run in this process, on rows that are then undone. The real one is tried once, in
# test/models/backup/restore/from_import_test.rb.
module Importing
  extend ActiveSupport::Concern

  included do
    include Restoring, Brain2Folder, EmptyBrain

    setup do
      @brain2 = write_bakery(@workspace.join("padaria"))
      acting_as(:owner) { Extension.turn_on("brain2_import") }
      @builder = Backup::Restore::FromImport.builder
      Backup::Restore::FromImport.builder = ->(data, order) { build_beside(data, order) }
      Backup::Restore::Preparation.migrator = ->(data) { queue_of(data) unless data.join("storage/queue.sqlite3").exist?; true }
    end

    teardown { Backup::Restore::FromImport.builder = @builder }
  end

  def plan = Backup::Restore::ImportPlan.new(Brain2::Import::Found.new(**Brain2::Import.look(@brain2.to_s).symbolize_keys))

  # His yes, and what follows it, to the end.
  def import_over
    write_rows data.join("storage", primary), Restoring::OPENINGS
    in_person { plan.start(by: Backup::InPerson.now) }
    yield if block_given?
    perform_enqueued_jobs
    Backup::Restore.job.read
  end

  # The other process's half, whose database starts with nothing in it.
  def build_beside(data, order)
    answer = before = nil
    live, @health_machine.data_dir = @health_machine.data_dir, data
    another_brain(data.join("storage", primary)) do
      empty_the_brain
      [ Preference, AccessToken ].each(&:delete_all)
      before = Event.maximum(:id).to_i
      answer = Current.set(presence: nil, via: nil) { Backup::Restore::FromImport.build(order) }
    end
    Backup::Source.open(data.join("storage", primary), readonly: false) { it.execute("DELETE FROM events WHERE id <= ?", [ before ]) }
    answer
  ensure
    @health_machine.data_dir = live
  end

  # The titles of a Brain's tasks: which one it is.
  def titles(root = data) = Backup::Source.open(root.join("storage", primary)) { it.execute("SELECT title FROM tasks ORDER BY title").flatten }
  def rows_of(sql, root = data) = Backup::Source.open(root.join("storage", primary)) { it.execute(sql) }
end
