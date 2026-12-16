# Developer mode (N-06, spec/11 §8): off by default, turned on with a typed "ok" on Configurações › Extensões.
class AddDeveloperModeToPreferences < ActiveRecord::Migration[8.1]
  def change
    add_column :preferences, :developer_mode, :boolean, null: false, default: false
  end
end
