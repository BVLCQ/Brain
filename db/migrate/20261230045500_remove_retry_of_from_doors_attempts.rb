# The attempt another one tried again (P6-01b). Nothing writes or reads it since P6-10: what is sent again is a new run, with a row of
# its own, and for an export a new yes. Every row stays, one that was a retry included; only which one it was of goes.
class RemoveRetryOfFromDoorsAttempts < ActiveRecord::Migration[8.1]
  def change
    remove_reference :doors_attempts, :retry_of, foreign_key: { to_table: :doors_attempts }, index: { unique: true }
  end
end
