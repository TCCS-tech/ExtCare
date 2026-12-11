class Admin::CheckinsController < Admin::BaseController
  def index
    load_dashboard
  end

  def destroy
    attendance = Attendance.find(params[:id])
    attendance.destroy!

    redirect_to admin_checkins_path(day: params[:day], attendance_q: params[:attendance_q], student_q: params[:student_q], show_hidden: params[:show_hidden]),
      notice: "Check-in deleted."
  end

  def edit
    @attendance = Attendance.find(params[:id])
    @users = User.order(:email)
  end

  def update
    @attendance = Attendance.find(params[:id])
    @users = User.order(:email)
    attributes = attendance_params

    if @attendance.update(attributes)
      notice = if attributes.keys == [ "no_charge" ]
        @attendance.no_charge? ? "Check-in marked as no charge. (Late fees still apply)" : "No charge removed from check-in."
      else
        "Check-in updated."
      end
      redirect_to admin_checkins_path(
        day: params[:day].presence || @attendance.day,
        attendance_q: params[:attendance_q].presence,
        student_q: params[:student_q].presence,
        show_hidden: params[:show_hidden].presence
      ), notice: notice
    else
      render :edit, status: :unprocessable_entity
    end
  rescue ActiveRecord::StatementInvalid => error
    raise unless error.cause.is_a?(PG::CheckViolation)

    if error.cause.message.include?("must be at or after checkin")
      @attendance.errors.add(:checkout, "must be at or after the check-in time.")
    else
      @attendance.errors.add(:base, "This attendance record conflicts with an attendance rule. Review the date and times, then try again.")
    end
    render :edit, status: :unprocessable_entity
  end

  private
    def attendance_params
      params.expect(attendance: [ :day, :checkin, :checkout, :checkin_by, :pickup_notes, :no_charge ])
    end
end
