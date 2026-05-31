require "test_helper"

class PurgeCompletedSubmissionImagesJobTest < ActiveJob::TestCase
  setup do
    create_answer_categories
  end

  test "purges completed submissions older than one week" do
    submission = Submission.create!
    attach_png(submission)
    submission.update!(completed_at: 8.days.ago)

    PurgeCompletedSubmissionImagesJob.perform_now

    submission.reload
    assert_not_nil submission.image_purged_at
    assert_predicate submission, :image_purge_reason_expired?
    assert_not submission.image.attached?
  end

  test "does not purge unfinished submissions" do
    submission = Submission.create!
    attach_png(submission)

    PurgeCompletedSubmissionImagesJob.perform_now

    assert_nil submission.reload.image_purged_at
    assert submission.image.attached?
  end

  test "does not reprocess already purged submissions" do
    submission = Submission.create!(image_purged_at: Time.current, image_purge_reason: :expired, completed_at: 8.days.ago)
    attach_png(submission)

    assert_no_difference "ActivityLog.count" do
      PurgeCompletedSubmissionImagesJob.perform_now
    end
  end
end
