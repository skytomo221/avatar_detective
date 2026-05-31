class AgreementCreator
  class AgreementError < StandardError; end

  def self.call(...)
    new(...).call
  end

  def initialize(user:, subject:, kind: nil)
    @user = user
    @subject = subject
    @kind = kind&.to_s || infer_kind
  end

  def call
    validate!

    agreement = nil

    ApplicationRecord.transaction do
      agreement = Agreement.create!(
        user: @user,
        subject: @subject,
        kind: @kind
      )

      activity_log = ActivityLogger.call(
        actor: @user,
        subject: agreement,
        action: "agreement.created",
        metadata: metadata_for(agreement)
      )

      PointAwarder.call(
        user: @user,
        reason: point_reason,
        activity_log: activity_log,
        metadata: metadata_for(agreement)
      )
    end

    agreement
  rescue ActiveRecord::RecordInvalid => error
    raise AgreementError, error.record.errors.full_messages.to_sentence
  end

  private

  def validate!
    raise AgreementError, I18n.t("errors.messages.invalid_agreement_target") unless @subject
    raise AgreementError, I18n.t("errors.messages.invalid_agreement_target") unless Agreement.kinds.key?(@kind)
    raise AgreementError, I18n.t("errors.messages.self_agreement") if self_agreement?

    if @subject.is_a?(AnswerSlot) && @subject.status != @kind
      raise AgreementError, I18n.t("errors.messages.invalid_agreement_target")
    end
  end

  def infer_kind
    case @subject
    when Answer
      @subject.adopted_from_metadata? ? "metadata_candidate_answer" : "answer"
    when AnswerSlot
      @subject.status if @subject.unknown? || @subject.skipped?
    end
  end

  def self_agreement?
    case @subject
    when Answer
      @subject.answered_by_id == @user.id
    when AnswerSlot
      latest_status_log&.actor_id == @user.id
    else
      false
    end
  end

  def latest_status_log
    return nil unless @subject.is_a?(AnswerSlot)

    ActivityLog
      .where(subject: @subject, action: "answer_slot.status_changed")
      .where("metadata ->> 'to_status' = ?", @subject.status)
      .order(created_at: :desc)
      .first
  end

  def point_reason
    case @kind
    when "answer"
      "answer_agreed"
    when "metadata_candidate_answer"
      "metadata_candidate_answer_agreed"
    when "unknown"
      "answer_slot_unknown_agreed"
    when "skipped"
      "answer_slot_skipped_agreed"
    end
  end

  def metadata_for(agreement)
    base = {
      agreement_id: agreement.id,
      subject_type: agreement.subject_type,
      subject_id: agreement.subject_id,
      kind: agreement.kind
    }

    case @subject
    when Answer
      base.merge(
        submission_id: @subject.answer_slot.submission_id,
        answer_slot_id: @subject.answer_slot_id,
        answer_id: @subject.id
      )
    when AnswerSlot
      base.merge(
        submission_id: @subject.submission_id,
        answer_slot_id: @subject.id
      )
    else
      base
    end
  end
end
