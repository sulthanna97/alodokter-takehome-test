require 'rails_helper'

RSpec.describe "Appointments API", type: :request do
  let!(:doctor) { Doctor.create!(name: "Dr. Smith", specialty: "Cardiology") }
  let!(:patient) { Patient.create!(name: "John Doe", contact_info: "123-456-7890") }

  before do
    Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
  end

  describe "POST /appointments" do
    let(:valid_payload) do
      {
        doctor_id: doctor.id,
        patient_id: patient.id,
        start_time: "2026-02-10T10:00:00Z",
        end_time: "2026-02-10T10:30:00Z"
      }
    end

    context "when booking a valid appointment" do
      it "creates an appointment and returns 201 Created" do
        post '/appointments', params: valid_payload

        expect(response).to have_http_status(:created)
        json = JSON.parse(response.body)
        expect(json['doctor_id']).to eq(doctor.id)
        expect(json['patient_id']).to eq(patient.id)
        expect(json['status']).to eq('scheduled')
      end
    end

    context "when patient is not authorized" do
      it "returns 401 Unauthorized" do
        post '/appointments', params: valid_payload.except(:patient_id)
        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "when time slot overlaps" do
      before do
        Appointment.create!(
          doctor_id: doctor.id,
          patient_id: patient.id,
          status: 'scheduled',
          start_time: "2026-02-10T10:15:00Z",
          end_time: "2026-02-10T10:45:00Z"
        )
      end

      it "returns 409 Conflict due to overlapping constraint" do
        post '/appointments', params: valid_payload
        expect(response).to have_http_status(:conflict)
        json = JSON.parse(response.body)
        expect(json['error']).to include("Time slot already taken")
      end
    end

    context "when submitting an identical request twice (double booking)" do
      before do
        # We manually insert the exact same appointment to simulate double submission.
        # Although overlapping would also trigger constraint, a perfect identical constraint might trigger the unique index first.
        Appointment.create!(valid_payload.merge(status: 'scheduled'))
      end

      it "returns 409 Conflict" do
        post '/appointments', params: valid_payload
        # Depending on whether overlapping or unique index triggers first, it will still rescue and return 409
        expect(response).to have_http_status(:conflict)
      end
    end

    context "when hitting rate limits" do
      it "returns 429 Too Many Requests after 5 requests" do
        5.times do |i|
          # Different times to avoid unique/overlap constraint issues while testing rate limiting
          post '/appointments', params: valid_payload.merge(
            start_time: "2026-02-10T1#{i}:00:00Z",
            end_time: "2026-02-10T1#{i}:30:00Z"
          )
          expect(response.status).to be_in([ 201, 409 ]) # Accept 409 if overlap triggers during limits test
        end

        post '/appointments', params: valid_payload.merge(start_time: "2026-02-10T16:00:00Z", end_time: "2026-02-10T16:30:00Z")
        expect(response).to have_http_status(:too_many_requests)
      end
    end
  end
end
