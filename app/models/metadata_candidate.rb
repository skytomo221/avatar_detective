class MetadataCandidate < ApplicationRecord
  belongs_to :answer_slot

  has_many :answers, dependent: :nullify

  enum :source, {
    vrchat_metadata: 0,
    filename: 1,
    manual: 2,
    other: 3
  }

  validates :source, presence: true
end
