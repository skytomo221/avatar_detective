class AnswerSlot < ApplicationRecord
  belongs_to :submission
  belongs_to :answer_category
  belongs_to :assigned_to,
    class_name: "User",
    optional: true

  has_many :answers, dependent: :destroy
  has_many :metadata_candidates, dependent: :destroy
  has_many :agreements, as: :subject, dependent: :destroy

  enum :status, {
    queued: 0,
    processing: 1,
    unknown: 2,
    answered: 3,
    skipped: 4
  }

  validates :status, presence: true
  validates :answer_category_id, uniqueness: { scope: :submission_id }

  def terminal?
    unknown? || answered? || skipped?
  end

  def mark_processing!(actor:)
    change_status!(
      actor: actor,
      to_status: :processing,
      attrs: {
        assigned_to: assigned_to || actor,
        processing_started_at: processing_started_at || Time.current
      }
    )
  end

  def mark_unknown!(actor:, note: nil)
    change_status!(
      actor: actor,
      to_status: :unknown,
      attrs: { answered_at: Time.current, note: note.presence || self.note },
      point_reason: "answer_slot_marked_unknown"
    )
  end

  def mark_skipped!(actor:, note: nil)
    change_status!(
      actor: actor,
      to_status: :skipped,
      attrs: { answered_at: Time.current, note: note.presence || self.note },
      point_reason: "answer_slot_marked_skipped"
    )
  end

  def requeue!(actor:)
    change_status!(
      actor: actor,
      to_status: :queued,
      attrs: {
        assigned_to: nil,
        processing_started_at: nil,
        answered_at: nil
      }
    )
  end

  private

  def change_status!(actor:, to_status:, attrs: {}, point_reason: nil)
    previous_status = status

    ApplicationRecord.transaction do
      update!(attrs.merge(status: to_status))
      submission.refresh_completed_at!

      activity_log = ActivityLogger.call(
        actor: actor,
        subject: self,
        action: "answer_slot.status_changed",
        metadata: {
          submission_id: submission_id,
          answer_slot_id: id,
          answer_category_key: answer_category.key,
          from_status: previous_status,
          to_status: status
        }
      )

      if point_reason
        PointAwarder.call(
          user: actor,
          reason: point_reason,
          activity_log: activity_log,
          metadata: {
            answer_slot_id: id,
            submission_id: submission_id,
            answer_category_key: answer_category.key,
            to_status: status
          }
        )
      end
    end
  end
end
