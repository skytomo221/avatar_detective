class AnswerCategory < ApplicationRecord
  has_many :answer_category_names, dependent: :destroy
  has_many :answer_slots, dependent: :restrict_with_exception
  has_many :answers, through: :answer_slots

  accepts_nested_attributes_for :answer_category_names

  validates :key, presence: true, uniqueness: true
  validates :position, presence: true

  def display_name(locale: I18n.locale)
    answer_category_names.find { |name| name.lang == locale.to_s }&.name ||
      answer_category_names.find { |name| name.lang == I18n.default_locale.to_s }&.name ||
      key
  end
end
