require "test_helper"

class BillingRecordTest < ActiveSupport::TestCase
  setup do
    @student = Student.create!(first_name: "Mia", last_name: "Alvarez", grade: 1,
      blackbaud_id: "BB-MIA-BILLING", student_id: "MIA-BILLING")
    @day = Date.new(2026, 9, 25) # Friday
    @default_schedule = ExtendedCareSchedule.find_or_create_by!(day: nil, day_of_week: nil) do |schedule|
      schedule.start_time = "15:00"
      schedule.end_time = "17:30"
    end
  end

  test "billing snapshots active categories and only refreshes them when recalculated" do
    @student.update!(staff: true, prepaid_am: true, prepaid_pm: true)
    Attendance.create!(student: @student, recorded_by: users(:staff), day: @day,
      checkin: Time.zone.local(2026, 9, 25, 7),
      checkout: Time.zone.local(2026, 9, 25, 8))
    record = @student.billing_records.find_by!(day: @day)
    assert_equal "staff, prepaid_am, prepaid_pm", record.billing_category

    @student.update!(staff: false, prepaid_am: false)
    assert_equal "staff, prepaid_am, prepaid_pm", record.reload.billing_category

    BillingRecord.recalculate!(student: @student, day: @day)
    assert_equal "prepaid_pm", record.reload.billing_category

    @student.update!(prepaid_pm: false)
    BillingRecord.recalculate!(student: @student, day: @day)
    assert_equal "", record.reload.billing_category
  end

  test "billing uses a weekday override and lets a date override take priority" do
    @default_schedule.update!(start_time: "15:00", end_time: "17:30")
    friday_schedule = ExtendedCareSchedule.create!(day_of_week: "friday",
      start_time: "13:00", end_time: "15:00")
    date_schedule = ExtendedCareSchedule.create!(day: @day,
      start_time: "14:00", end_time: "16:00")
    Attendance.create!(student: @student, recorded_by: users(:staff), day: @day,
      checkin: Time.zone.local(2026, 9, 25, 14, 0),
      checkout: Time.zone.local(2026, 9, 25, 15, 5))

    assert_equal 0, BillingRecord.recalculate!(student: @student, day: @day).late_fee_cents

    date_schedule.destroy!
    assert_equal 2_500, BillingRecord.recalculate!(student: @student, day: @day).late_fee_cents

    friday_schedule.destroy!
    assert_equal 0, BillingRecord.recalculate!(student: @student, day: @day).late_fee_cents
  end

  test "no_charge waives AM and PM fees, still charges late fees, and flows to billing_category" do
    @default_schedule.update!(start_time: "15:00", end_time: "17:30")
    visit = Attendance.create!(student: @student, recorded_by: users(:staff), day: @day,
      checkin: Time.zone.local(2026, 9, 25, 15, 0),
      checkout: Time.zone.local(2026, 9, 25, 17, 35))

    record = @student.billing_records.find_by!(day: @day)
    assert_equal 3_000, record.pm_cents
    assert_equal 2_500, record.late_fee_cents
    assert_equal 5_500, record.total_cents
    assert_equal "", record.billing_category

    visit.update!(no_charge: true)
    record.reload
    assert_equal 0, record.am_cents
    assert_equal 0, record.pm_cents
    assert_equal 2_500, record.late_fee_cents
    assert_equal 2_500, record.total_cents
    assert_equal "no_charge", record.billing_category
    assert_equal [ "No Charge" ], record.flag_labels

    visit.update!(no_charge: false)
    record.reload
    assert_equal 3_000, record.pm_cents
    assert_equal 2_500, record.late_fee_cents
    assert_equal 5_500, record.total_cents
    assert_equal "", record.billing_category
  end

  test "no_charge on one visit waives only that visit and combines with student flags" do
    @student.update!(staff: false)
    am_visit = Attendance.create!(student: @student, recorded_by: users(:staff), day: @day,
      checkin: Time.zone.local(2026, 9, 25, 7, 30),
      checkout: Time.zone.local(2026, 9, 25, 8, 0),
      no_charge: true)
    Attendance.create!(student: @student, recorded_by: users(:staff), day: @day,
      checkin: Time.zone.local(2026, 9, 25, 15, 0),
      checkout: Time.zone.local(2026, 9, 25, 16, 0),
      no_charge: false)

    record = @student.billing_records.find_by!(day: @day)
    assert_equal 0, record.am_cents
    assert_equal 1_000, record.pm_cents
    assert_equal 1_000, record.total_cents
    assert_equal "no_charge", record.billing_category

    @student.update!(staff: true)
    BillingRecord.recalculate!(student: @student, day: @day)
    assert_equal "staff, no_charge", record.reload.billing_category
    assert_equal [ "Staff", "No Charge" ], record.flag_labels

    am_visit.update!(no_charge: false)
    assert_equal "staff", record.reload.billing_category
  end
end
