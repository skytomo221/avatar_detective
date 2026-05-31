class SubmissionMetadata < ApplicationRecord
  self.table_name = "submission_metadata"

  belongs_to :submission

  validates :extractor_name, presence: true
  validates :raw_metadata, presence: true
  validates :extracted_at, presence: true
end
