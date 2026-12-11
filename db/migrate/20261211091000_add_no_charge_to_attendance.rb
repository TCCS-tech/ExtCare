class AddNoChargeToAttendance < ActiveRecord::Migration[8.1]
  def change
    add_column :attendance, :no_charge, :boolean, default: false, null: false
  end
end
