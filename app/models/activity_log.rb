class ActivityLog < ApplicationRecord
  belongs_to :actor,
    class_name: "User",
    optional: true

  belongs_to :subject,
    polymorphic: true,
    optional: true

  has_many :point_transactions, dependent: :nullify

  validates :action, presence: true
  validates :metadata, presence: true
end
