class AppointmentsController < ApplicationController
  rescue_from ActiveRecord::StatementInvalid, with: :handle_statement_invalid
  rescue_from ActiveRecord::RecordNotUnique, with: :handle_record_not_unique

  def create
    # mock check that patient_id is provided
    # The real implementation should use JWT token to verify the patient_id
    # So patient cannot create appointment for other patient
    unless params[:patient_id].present? && params[:patient_id].to_s != ""
      render json: { error: "Unauthorized: Patient ID required" }, status: :unauthorized
      return
    end

    appointment = Appointment.new(appointment_params)

    if appointment.save
      render json: appointment, status: :created
    else
      render json: { errors: appointment.errors.full_messages }, status: :unprocessable_entity
    end
  end

  private

  def appointment_params
    params.permit(:doctor_id, :patient_id, :start_time, :end_time)
  end

  # This will be raised when the exclusion constraint is violated, preventing overlapping appointments
  def handle_statement_invalid(exception)
    if exception.message.include?("exclude_overlapping_appointments")
      render json: { error: "Time slot already taken. Overlapping appointments are not allowed." }, status: :conflict
    else
      raise exception
    end
  end

  # This will be raised when the unique index is violated
  def handle_record_not_unique(exception)
    render json: { error: "Duplicate appointment request detected." }, status: :conflict
  end
end
