class PointTransaction < ApplicationRecord
  REASON_POINTS = {
    "answer_created" => 10,
    "metadata_candidate_adopted" => 4,
    "answer_slot_marked_unknown" => 2,
    "answer_slot_marked_skipped" => 2,
    "answer_agreed" => 5,
    "metadata_candidate_answer_agreed" => 2,
    "answer_slot_unknown_agreed" => 1,
    "answer_slot_skipped_agreed" => 1
  }.freeze

  belongs_to :user
  belongs_to :activity_log, optional: true

  validates :points, presence: true
  validates :reason, presence: true
  validates :metadata, presence: true
end
