# Brain's own usage record (P5-09b, spec/05 §7): one ledger of what the month's memory calls cost their tokens,
# read by the cost meter before it asks the memory server for anything. Two sources write it:
#
# - `decider`: Brain's own call to the hosted or local decider (Memory::Decider), one row per call, with the
#   tokens the wire gave (`recorded` is `calls` when it gave none, as on a call that failed after leaving);
# - `server`: the daily fold (Memory::UsageFold) of the memory server's own record of the model calls it made,
#   one row per day, kind of call, operation and model.
#
# Each row carries the price snapshot it was computed with — the rates, the provider page they were read on and
# the date — so a later change to the catalog never rewrites what a past day cost, and a row without one stays
# "custo não estimado" instead of reading as free. The `day` is the calendar date in the machine's zone (B-14).
#
# The ledger references no row of the domain (it is bookkeeping of calls, as the egress register is) and is
# referenced by none, so it has no foreign keys; the meter's month query runs on the `day` index, and the fold's
# idempotency on the unique partial `fold_key` index, which decider rows (null key) never touch.
class CreateMemoryUsages < ActiveRecord::Migration[8.1]
  def change
    create_table :memory_usages do |t|
      t.date :day, null: false
      t.string :source, null: false
      t.string :kind, null: false
      t.string :operation
      t.string :model, null: false
      t.integer :calls, null: false, default: 1
      t.integer :input_tokens, null: false, default: 0
      t.integer :output_tokens, null: false, default: 0
      t.string :recorded, null: false
      t.string :fold_key
      t.decimal :price_input, precision: 12, scale: 6
      t.decimal :price_output, precision: 12, scale: 6
      t.decimal :price_request, precision: 12, scale: 6
      t.string :price_source
      t.date :price_measured_on

      t.timestamps
    end

    add_index :memory_usages, :day
    add_index :memory_usages, :fold_key, unique: true, where: "fold_key IS NOT NULL"
  end
end
