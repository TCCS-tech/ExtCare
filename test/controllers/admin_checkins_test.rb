require "test_helper"

class AdminCheckinsTest < ActionDispatch::IntegrationTest
  setup do
    @admin = users(:admin)
    @staff = users(:staff)
    @student = Student.create!(first_name: "Mia", last_name: "Alvarez", grade: 1,
      blackbaud_id: "BB-MIA-CHK", student_id: "MIA-CHK")
    @day = Date.new(2026, 9, 25)
    @visit = Attendance.create!(
      student: @student,
      recorded_by: @staff,
      day: @day,
      checkin: Time.zone.local(2026, 9, 25, 15, 0),
      checkout: Time.zone.local(2026, 9, 25, 16, 0)
    )
  end

  test "admin toggles no_charge from check-ins page and updates billing record" do
    sign_in_as @admin

    get admin_checkins_path(day: @day, attendance_q: "Mia")
    assert_response :success
    assert_select "button[aria-label='No charge for Mia Alvarez'][aria-pressed='false']"
    assert_select "td .badge", text: "No Charge", count: 0

    patch admin_checkin_path(@visit), params: {
      day: @day,
      attendance_q: "Mia",
      attendance: { no_charge: true }
    }
    assert_redirected_to admin_checkins_path(day: @day, attendance_q: "Mia")
    assert @visit.reload.no_charge?

    billing = @student.billing_records.find_by!(day: @day)
    assert_equal 0, billing.pm_cents
    assert_equal 0, billing.total_cents
    assert_equal "no_charge", billing.billing_category

    follow_redirect!
    assert_select "button[aria-label='Remove no charge for Mia Alvarez'][aria-pressed='true']"
    assert_select "td .badge", text: "No Charge"

    patch admin_checkin_path(@visit), params: {
      day: @day,
      attendance_q: "Mia",
      attendance: { no_charge: false }
    }
    assert_redirected_to admin_checkins_path(day: @day, attendance_q: "Mia")
    assert_not @visit.reload.no_charge?

    billing.reload
    assert_equal 1_000, billing.pm_cents
    assert_equal 1_000, billing.total_cents
    assert_equal "", billing.billing_category
  end

  test "admin can edit no_charge on the check-in edit form" do
    sign_in_as @admin

    get edit_admin_checkin_path(@visit, day: @day)
    assert_response :success
    assert_select "input[type='checkbox'][name='attendance[no_charge]']"

    patch admin_checkin_path(@visit), params: {
      day: @day,
      attendance: {
        day: @day,
        checkin: "2026-09-25T15:00",
        checkout: "2026-09-25T16:00",
        checkin_by: @staff.id,
        pickup_notes: "Waived",
        no_charge: "1"
      }
    }
    assert_redirected_to admin_checkins_path(day: @day)
    assert @visit.reload.no_charge?
    assert_equal "Waived", @visit.pickup_notes
    assert_equal "no_charge", @student.billing_records.find_by!(day: @day).billing_category
  end

  test "non-admin staff cannot toggle no_charge" do
    sign_in_as @staff

    patch admin_checkin_path(@visit), params: { attendance: { no_charge: true } }
    assert_redirected_to root_path
    assert_not @visit.reload.no_charge?
  end
end
