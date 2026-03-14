# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).

puts "Seeding data..."

# Create 4 Doctors
[
  { id: 1, name: "Dr. Gregory House", specialty: "Diagnostic Medicine" },
  { id: 2, name: "Dr. Stephen Strange", specialty: "Neurosurgery" },
  { id: 3, name: "Dr. John Watson", specialty: "General Practice" },
  { id: 4, name: "Dr. Meredith Grey", specialty: "General Surgery" }
].each do |doctor_attrs|
  Doctor.find_or_create_by!(id: doctor_attrs[:id]) do |doctor|
    doctor.name = doctor_attrs[:name]
    doctor.specialty = doctor_attrs[:specialty]
  end
end

puts "Created #{Doctor.count} doctors"

# Create 3 Patients
[
  { id: 1, name: "John Doe", contact_info: "john.doe@example.com" },
  { id: 2, name: "Jane Smith", contact_info: "jane.smith@example.com" },
  { id: 3, name: "Bob Johnson", contact_info: "bob.j@example.com" }
].each do |patient_attrs|
  Patient.find_or_create_by!(id: patient_attrs[:id]) do |patient|
    patient.name = patient_attrs[:name]
    patient.contact_info = patient_attrs[:contact_info]
  end
end

puts "Created #{Patient.count} patients"
puts "Seeding complete!"
