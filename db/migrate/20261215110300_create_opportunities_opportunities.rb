class CreateOpportunitiesOpportunities < ActiveRecord::Migration[8.1]
  def change
    # The `opportunities` extension's table, prefixed with its name (N-02). The area is held by its slug; the process
    # (another extension's) and the plan nodes by their codes (spec/11 §5.4), so no foreign key ties them.
    create_table :opportunities_opportunities do |t|
      t.string :code, null: false
      t.string :title, null: false
      t.string :area_slug, null: false
      t.string :process_code
      t.string :kind, null: false, default: "melhoria-de-processo"
      t.text :problem
      t.text :suggestion
      t.text :gain
      t.float :hours_saved
      t.string :status, null: false, default: "ideia"
      t.integer :impact
      t.integer :confidence
      t.integer :ease
      t.boolean :ice_suggested, null: false, default: false
      t.text :ice_reason
      t.string :goal_code
      t.string :project_code
      t.string :deliverable_code
      t.string :promoted_level
      t.json :people, null: false, default: []
      t.json :evidence, null: false, default: []
      t.integer :evidence_count, null: false, default: 0
      t.string :prov
      t.string :source
      t.timestamps

      t.index :code, unique: true
      t.index :area_slug
      t.index :process_code
      t.index :status
      t.index :goal_code
      t.foreign_key :areas, column: :area_slug, primary_key: :slug
    end
  end
end
