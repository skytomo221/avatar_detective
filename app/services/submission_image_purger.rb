class SubmissionImagePurger
  def self.call(...)
    new(...).call
  end

  def initialize(submission:, actor: nil, reason:, triggered_by: nil)
    @submission = submission
    @actor = actor
    @reason = reason.to_s
    @triggered_by = triggered_by
  end

  def call
    return @submission if @submission.image_purged_at.present?

    ApplicationRecord.transaction do
      @submission.lock!
      return @submission if @submission.image_purged_at.present?

      @submission.image.purge if @submission.image.attached?

      @submission.update!(
        image_purged_at: Time.current,
        image_purge_reason: @reason,
        image_purged_by: @actor
      )

      ActivityLogger.call(
        actor: @actor,
        subject: @submission,
        action: "submission.image_purged",
        metadata: {
          submission_id: @submission.id,
          reason: @reason,
          triggered_by: @triggered_by
        }.compact
      )
    end

    @submission
  end
end
