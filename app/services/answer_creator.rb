class AnswerCreator
  def self.call(...)
    new(...).call
  end

  def initialize(answer_slot:, actor:, attributes:, metadata_candidate: nil, point_reason: "answer_created")
    @answer_slot = answer_slot
    @actor = actor
    @attributes = attributes
    @metadata_candidate = metadata_candidate
    @point_reason = point_reason
  end

  def call
    answer = nil

    ApplicationRecord.transaction do
      answer = @answer_slot.answers.create!(
        @attributes.slice(:name, :url, :confidence, :position, :target_label)
          .merge(answered_by: @actor, metadata_candidate: @metadata_candidate)
      )

      @answer_slot.update!(
        status: :answered,
        answered_at: Time.current
      )
      @answer_slot.submission.refresh_completed_at!

      activity_log = ActivityLogger.call(
        actor: @actor,
        subject: answer,
        action: "answer.created",
        metadata: {
          submission_id: @answer_slot.submission_id,
          answer_slot_id: @answer_slot.id,
          answer_id: answer.id,
          answer_category_key: @answer_slot.answer_category.key,
          metadata_candidate_id: @metadata_candidate&.id,
          target_label: answer.target_label
        }.compact
      )

      PointAwarder.call(
        user: @actor,
        reason: @point_reason,
        activity_log: activity_log,
        metadata: {
          answer_id: answer.id,
          metadata_candidate_id: @metadata_candidate&.id,
          answer_slot_id: @answer_slot.id,
          submission_id: @answer_slot.submission_id,
          answer_category_key: @answer_slot.answer_category.key
        }.compact
      )
    end

    answer
  end
end
