class Agreement < ApplicationRecord
  belongs_to :user
  belongs_to :subject, polymorphic: true

  enum :kind, {
    answer: 0,
    metadata_candidate_answer: 1,
    unknown: 2,
    skipped: 3
  }

  validates :kind, presence: true
  validates :user_id, uniqueness: { scope: %i[subject_type subject_id kind] }
end
