require "test_helper"

class PublicAndAdminFlowTest < ActionDispatch::IntegrationTest
  setup do
    create_answer_categories
    @model = create_user(login_id: "model")
    @admin = create_user(login_id: "admin", role: :administrator)
  end

  test "root displays upload form" do
    get root_path

    assert_response :success
    assert_includes response.body, "JPEG"
  end

  test "non JPEG or PNG upload is rejected" do
    file = Tempfile.new([ "upload", ".txt" ])
    file.write("not an image")
    file.rewind

    post cases_path, params: {
      image: Rack::Test::UploadedFile.new(file.path, "text/plain", original_filename: "bad.txt")
    }

    assert_response :unprocessable_entity
  end

  test "PNG upload redirects to public case page" do
    post cases_path, params: { image: png_upload }

    assert_response :redirect
    follow_redirect!

    assert_response :success
    assert_includes response.body, "案件"
  end

  test "purged or removed public case returns gone" do
    purged = Submission.create!(image_purged_at: Time.current, image_purge_reason: :manual)
    removed = Submission.create!(removed_at: Time.current, removed_reason: :manual)

    get case_path(purged)
    assert_response :gone

    get case_path(removed)
    assert_response :gone
  end

  test "admin authorization paths" do
    get admin_dashboard_path
    assert_redirected_to admin_login_path

    log_in(@model)
    get admin_submissions_path
    assert_response :success

    get admin_users_path
    assert_redirected_to admin_dashboard_path

    delete admin_session_path
    log_in(@admin)
    get admin_users_path
    assert_response :success
  end

  test "admin can open submission detail through uuid url" do
    submission = Submission.create!

    log_in(@model)
    get admin_submission_path(submission)

    assert_response :success
    assert_includes response.body, submission.uuid
  end

  private

  def log_in(user)
    post admin_session_path, params: {
      login_id: user.login_id,
      password: "password"
    }
  end
end
