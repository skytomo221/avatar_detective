class User < ApplicationRecord
  has_secure_password

  enum :role, {
    model: 0,
    administrator: 1
  }, scopes: false

  has_many :assigned_answer_slots,
    class_name: "AnswerSlot",
    foreign_key: :assigned_to_id,
    dependent: :nullify,
    inverse_of: :assigned_to

  has_many :answers,
    foreign_key: :answered_by_id,
    dependent: :restrict_with_exception,
    inverse_of: :answered_by

  has_many :activity_logs,
    foreign_key: :actor_id,
    dependent: :nullify,
    inverse_of: :actor

  has_many :point_transactions, dependent: :restrict_with_exception
  has_many :agreements, dependent: :restrict_with_exception

  has_many :reviewed_abuse_reports,
    class_name: "AbuseReport",
    foreign_key: :reviewed_by_id,
    dependent: :nullify,
    inverse_of: :reviewed_by

  validates :login_id, presence: true, uniqueness: true
  validates :display_name, presence: true
  validates :role, presence: true
  validates :points, numericality: { greater_than_or_equal_to: 0 }

  def active?
    disabled_at.nil?
  end

  def disabled?
    disabled_at.present?
  end
end
