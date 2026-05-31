class SubmissionRemover
  def self.call(...)
    new(...).call
  end

  def initialize(submission:, actor:, reason:)
    @submission = submission
    @actor = actor
    @reason = reason.to_s
  end

  def call
    ApplicationRecord.transaction do
      unless @submission.image_purged_at.present?
        SubmissionImagePurger.call(
          submission: @submission,
          actor: @actor,
          reason: @reason,
          triggered_by: "SubmissionRemover"
        )
      end

      @submission.update!(
        removed_at: @submission.removed_at || Time.current,
        removed_reason: @reason,
        removed_by: @actor
      )

      ActivityLogger.call(
        actor: @actor,
        subject: @submission,
        action: "submission.removed",
        metadata: {
          submission_id: @submission.id,
          reason: @reason
        }
      )
    end

    @submission
  end
end
