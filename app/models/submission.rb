class Submission < ApplicationRecord
  TERMINAL_ANSWER_SLOT_STATUSES = %w[unknown answered skipped].freeze

  has_one_attached :image

  has_one :submission_metadata, dependent: :destroy
  has_many :answer_slots, dependent: :destroy
  has_many :answers, through: :answer_slots
  has_many :abuse_reports, dependent: :destroy

  belongs_to :image_purged_by,
    class_name: "User",
    optional: true

  belongs_to :removed_by,
    class_name: "User",
    optional: true

  enum :image_purge_reason, {
    expired: 0,
    nsfw: 1,
    abuse: 2,
    privacy: 3,
    manual: 4
  }, prefix: true

  enum :removed_reason, {
    expired: 0,
    nsfw: 1,
    abuse: 2,
    privacy: 3,
    manual: 4
  }, prefix: true

  before_validation :assign_uuid, on: :create
  before_validation :assign_submitted_at, on: :create
  after_create :create_default_answer_slots

  validates :uuid, presence: true, uniqueness: true
  validates :submitted_at, presence: true

  scope :not_removed, -> { where(removed_at: nil) }
  scope :not_image_purged, -> { where(image_purged_at: nil) }
  scope :completed, -> { where.not(completed_at: nil) }
  scope :purge_due, -> {
    where.not(completed_at: nil)
      .where(image_purged_at: nil)
      .where(removed_at: nil)
      .where(completed_at: ..1.week.ago)
  }
  scope :with_slot_status, ->(status) {
    joins(:answer_slots)
      .where(answer_slots: { status: AnswerSlot.statuses.fetch(status.to_s) })
      .distinct
  }

  def to_param
    uuid
  end

  def computed_status
    return :removed if removed_at.present?
    return :gone if image_purged_at.present?

    slots = answer_slots.to_a
    return :unknown if slots.empty?

    if slots.any?(&:processing?)
      :processing
    elsif slots.any?(&:queued?)
      :queued
    elsif slots.all?(&:skipped?)
      :skipped
    elsif slots.any?(&:answered?)
      :answered
    else
      :unknown
    end
  end

  def completed?
    slots = answer_slots.to_a
    slots.any? && slots.all?(&:terminal?)
  end

  def refresh_completed_at!
    update!(completed_at: completed? ? (completed_at || Time.current) : nil)
  end

  def purged_or_removed?
    image_purged_at.present? || removed_at.present?
  end

  private

  def assign_uuid
    self.uuid ||= SecureRandom.uuid
  end

  def assign_submitted_at
    self.submitted_at ||= Time.current
  end

  def create_default_answer_slots
    AnswerCategory.where(active: true).order(:position).find_each do |category|
      answer_slots.create!(answer_category: category, status: :queued)
    end
  end
end
