class AnswerCategoryName < ApplicationRecord
  belongs_to :answer_category

  validates :lang, presence: true, uniqueness: { scope: :answer_category_id }
  validates :name, presence: true
end
