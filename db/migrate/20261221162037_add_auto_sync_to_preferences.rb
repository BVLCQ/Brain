# Auto-sync's settings, as the owner sets them on Rotina (P4-11a, spec/07 §5; D-10, G-05): whether the routine runs by
# itself, whether it catches up once after the machine slept, and the times it runs (besides the default, before the
# first shift of the day). One JSON column, like the preferences table's other bags: nothing speculative, each key is
# written by the settings' editor alone (P4-11a's code).
class AddAutoSyncToPreferences < ActiveRecord::Migration[8.1]
  def change
    add_column :preferences, :auto_sync, :json, default: {}, null: false
  end
end
