class AddEndpointsToMemorySetups < ActiveRecord::Migration[8.1]
  def change
    add_column :memory_setups, :base_urls, :json, null: false, default: {}
    add_column :memory_setups, :slot_models, :json, null: false, default: {}
  end
end
