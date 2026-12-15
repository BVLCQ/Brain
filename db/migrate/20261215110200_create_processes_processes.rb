class CreateProcessesProcesses < ActiveRecord::Migration[8.1]
  def change
    # The `processes` extension's table, prefixed with its name (N-02). Areas and people are held by their slugs, the
    # codes an extension keeps of the Core's records (spec/11 §5.4).
    create_table :processes_processes do |t|
      t.string :code, null: false
      t.string :title, null: false
      t.string :area_slug, null: false
      t.string :owner_slug
      t.json :executor_slugs, null: false, default: []
      t.string :recurrence
      t.float :per_month
      t.integer :duration_minutes
      t.json :tools, null: false, default: []
      t.text :io
      t.json :pains, null: false, default: []
      t.integer :maturity
      t.json :notes, null: false, default: []
      t.string :status, null: false, default: "ativo"
      t.text :retired_reason
      t.string :prov
      t.string :source
      t.timestamps

      t.index :code, unique: true
      t.index :area_slug
      t.index :owner_slug
      t.foreign_key :areas, column: :area_slug, primary_key: :slug
      t.foreign_key :people, column: :owner_slug, primary_key: :slug
    end
  end
end
