class MetadataCandidateAdopter
  def self.call(...)
    new(...).call
  end

  def initialize(metadata_candidate:, actor:)
    @metadata_candidate = metadata_candidate
    @actor = actor
  end

  def call
    answer = AnswerCreator.call(
      answer_slot: @metadata_candidate.answer_slot,
      actor: @actor,
      attributes: {
        name: @metadata_candidate.name,
        url: @metadata_candidate.url,
        confidence: @metadata_candidate.confidence
      },
      metadata_candidate: @metadata_candidate,
      point_reason: "metadata_candidate_adopted"
    )

    ActivityLogger.call(
      actor: @actor,
      subject: @metadata_candidate,
      action: "metadata_candidate.adopted",
      metadata: {
        submission_id: @metadata_candidate.answer_slot.submission_id,
        answer_slot_id: @metadata_candidate.answer_slot_id,
        metadata_candidate_id: @metadata_candidate.id,
        answer_id: answer.id
      }
    )

    answer
  end
end
