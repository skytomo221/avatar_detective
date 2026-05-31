class AbuseReport < ApplicationRecord
  belongs_to :submission
  belongs_to :reviewed_by,
    class_name: "User",
    optional: true

  enum :reason, {
    nsfw: 0,
    abuse: 1,
    privacy: 2,
    spam: 3,
    unrelated: 4,
    other: 5
  }, prefix: true

  enum :status, {
    open: 0,
    reviewing: 1,
    resolved: 2,
    rejected: 3
  }

  validates :reason, presence: true
  validates :status, presence: true
end
