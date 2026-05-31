class MetadataCandidateBuilder
  def self.call(...)
    new(...).call
  end

  def initialize(submission_metadata:)
    @submission_metadata = submission_metadata
    @submission = submission_metadata.submission
  end

  def call
    candidates = []
    candidates << build_photographer_candidate
    candidates << build_world_candidate
    candidates.compact
  end

  private

  def build_photographer_candidate
    return unless @submission_metadata.vrchat_author_name.present? || @submission_metadata.vrchat_author_id.present?

    create_candidate(
      category_key: "photographer",
      name: @submission_metadata.vrchat_author_name || @submission_metadata.vrchat_author_id,
      external_id: @submission_metadata.vrchat_author_id,
      raw_key: "vrchat_author",
      raw_value: [ @submission_metadata.vrchat_author_name, @submission_metadata.vrchat_author_id ].compact.join(" / ")
    )
  end

  def build_world_candidate
    return unless @submission_metadata.vrchat_world_name.present? || @submission_metadata.vrchat_world_id.present?

    create_candidate(
      category_key: "world",
      name: @submission_metadata.vrchat_world_name || @submission_metadata.vrchat_world_id,
      external_id: @submission_metadata.vrchat_world_id,
      raw_key: "vrchat_world",
      raw_value: [ @submission_metadata.vrchat_world_name, @submission_metadata.vrchat_world_id ].compact.join(" / ")
    )
  end

  def create_candidate(category_key:, name:, external_id:, raw_key:, raw_value:)
    slot = @submission.answer_slots.joins(:answer_category).find_by(answer_categories: { key: category_key })
    return unless slot

    slot.metadata_candidates.create!(
      source: :vrchat_metadata,
      name: name,
      external_id: external_id,
      confidence: 90,
      raw_key: raw_key,
      raw_value: raw_value
    )
  end
end
