class Answer < ApplicationRecord
  belongs_to :answer_slot
  belongs_to :answered_by,
    class_name: "User"
  belongs_to :metadata_candidate,
    optional: true

  has_many :agreements, as: :subject, dependent: :destroy

  validates :name, presence: true

  scope :manual, -> { where(metadata_candidate_id: nil) }
  scope :adopted_from_metadata, -> { where.not(metadata_candidate_id: nil) }

  def manual?
    metadata_candidate_id.nil?
  end

  def adopted_from_metadata?
    metadata_candidate_id.present?
  end
end
