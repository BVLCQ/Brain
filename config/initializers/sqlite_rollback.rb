# On a full disk SQLite ends the whole transaction itself, so the ROLLBACK Rails then sends fails ("cannot rollback - no
# transaction is active"), and Rails never runs what waits for the rollback: a save left its file with no row (apps/brain
# #109). There is nothing left to roll back then, and the rollback goes on as any other.
module SqliteRollback
  # Rails has taken the transaction off its stack by the time a COMMIT fails, so only SQLite knows.
  def exec_rollback_db_transaction
    super if @raw_connection.nil? || @raw_connection.transaction_active?
  end

  def exec_rollback_to_savepoint(name = current_savepoint_name)
    super unless transaction_gone?
  end

  # Whether Rails is still inside a transaction that SQLite has ended. Its COMMIT can only fail.
  def transaction_gone?
    current_transaction.materialized? && !@raw_connection&.transaction_active?
  end
end

ActiveSupport.on_load(:active_record_sqlite3adapter) { prepend SqliteRollback }
