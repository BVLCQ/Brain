class CreateShifts < ActiveRecord::Migration[8.1]
  def change
    # Wall-clock "HH:MM" strings: the zone is the machine's, read on every request, never stored (B-14).
    create_table :shifts do |t|
      t.integer :weekday, null: false
      t.string :start_time, null: false
      t.string :end_time, null: false
      t.timestamps

      t.index [ :weekday, :start_time ]
    end
  end
end
