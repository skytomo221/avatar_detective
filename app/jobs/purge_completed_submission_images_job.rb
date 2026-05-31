class PurgeCompletedSubmissionImagesJob < ApplicationJob
  queue_as :maintenance

  def perform
    Submission.purge_due.find_each do |submission|
      next unless submission.image.attached?

      SubmissionImagePurger.call(
        submission: submission,
        actor: nil,
        reason: "expired",
        triggered_by: self.class.name
      )
    end
  end
end
