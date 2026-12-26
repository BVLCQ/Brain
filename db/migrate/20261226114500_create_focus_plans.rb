# The `focus` extension's table (P6-02a, spec/06 §3, spec/02 §7, N-02): one row per focus plan, coded `FOCUS-####`. A plan is
# approved, applied and undone whole, so its blocks are a list in its row and not a table (ADR-0032 item 1): `blocks` is each
# block's number, task and moments; `left_out` is what found no room, or was taken out by the owner; `basis` is what the plan
# was worked out from (the tasks' due dates and efforts, the shifts, the calendar's snapshot), so a later change is told.
# `digest` is the seal of the blocks. `previous` is the plan it took the place of, kept so Desfazer can bring it back, and one
# plan at a time is proposed. Beyond the count a restore's gate makes of the table, nothing reads it until P6-02b.
class CreateFocusPlans < ActiveRecord::Migration[8.1]
  def change
    create_table :focus_plans do |t|
      t.string :code, null: false
      t.string :status, null: false, default: "proposto"
      t.date :starts_on, null: false
      t.date :ends_on, null: false
      t.string :zone, null: false
      t.json :blocks, null: false, default: []
      t.json :left_out, null: false, default: []
      t.json :basis, null: false, default: {}
      t.string :digest, null: false
      t.references :previous, foreign_key: { to_table: :focus_plans }
      t.string :prov
      t.string :source

      t.timestamps

      t.index :code, unique: true
      t.index :status, unique: true, where: "status = 'proposto'", name: "index_focus_plans_on_the_proposed_one"
    end
  end
end
