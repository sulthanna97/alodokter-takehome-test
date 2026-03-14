class CreateAppointments < ActiveRecord::Migration[8.1]
  def change
    enable_extension "btree_gist"

    create_table :appointments do |t|
      t.references :doctor, null: false, foreign_key: true
      t.references :patient, null: false, foreign_key: true
      t.datetime :start_time, null: false
      t.datetime :end_time, null: false
      t.string :status, null: false, default: 'scheduled'

      t.timestamps
    end

    add_exclusion_constraint :appointments,
      "doctor_id WITH =, tsrange(start_time, end_time) WITH &&",
      using: :gist,
      name: "exclude_overlapping_appointments"

    add_index :appointments, [ :patient_id, :doctor_id, :start_time ], unique: true, name: "index_appointments_on_patient_doctor_start"
  end
end
