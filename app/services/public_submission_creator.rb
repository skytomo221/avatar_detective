require "fileutils"
require "tempfile"

class PublicSubmissionCreator
  class ValidationError < StandardError; end

  def self.call(...)
    new(...).call
  end

  def initialize(uploaded_file:, note: nil, request: nil)
    @uploaded_file = uploaded_file
    @note = note
    @request = request
    @cleanup_paths = []
  end

  def call
    raise ValidationError, I18n.t("errors.messages.image_required") unless @uploaded_file

    copy = copy_upload_to_tempfile
    validation = validate_image(copy.path)
    metadata_result = ImageMetadataExtractor.call(path: copy.path)

    submission = nil

    ApplicationRecord.transaction do
      submission = Submission.create!(note: @note)

      submission_metadata = submission.create_submission_metadata!(
        extractor_name: metadata_result.extractor_name,
        extractor_version: metadata_result.extractor_version,
        raw_metadata: metadata_result.raw_metadata,
        has_vrchat_metadata: metadata_result.has_vrchat_metadata,
        vrchat_author_name: metadata_result.vrchat_author_name,
        vrchat_author_id: metadata_result.vrchat_author_id,
        vrchat_world_name: metadata_result.vrchat_world_name,
        vrchat_world_id: metadata_result.vrchat_world_id,
        captured_at: metadata_result.captured_at,
        extracted_at: Time.current
      )

      MetadataCandidateBuilder.call(submission_metadata: submission_metadata)
    end

    attach_compressed_image!(submission, copy.path, validation)
    submission
  rescue ImageValidator::ValidationError => error
    submission&.destroy!
    raise ValidationError, error.message
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved => error
    submission&.destroy!
    Rails.logger.info("public submission creation failed: #{error.class}: #{error.message}")
    raise ValidationError, I18n.t("errors.messages.submission_failed")
  ensure
    cleanup!
  end

  private

  def copy_upload_to_tempfile
    extension = File.extname(@uploaded_file.original_filename.to_s)
    tempfile = Tempfile.new([ "avatar-detective-upload", extension ])
    tempfile.binmode

    @uploaded_file.rewind if @uploaded_file.respond_to?(:rewind)
    IO.copy_stream(@uploaded_file, tempfile)
    tempfile.close
    @cleanup_paths << tempfile.path
    tempfile
  end

  def validate_image(path)
    ImageValidator.call(
      path: path,
      content_type: @uploaded_file.content_type,
      byte_size: @uploaded_file.size
    )
  end

  def attach_compressed_image!(submission, path, validation)
    compressed = ImageCompressor.call(input_path: path, content_type: validation.content_type)
    @cleanup_paths.concat(compressed.cleanup_paths)

    filename = "case-#{submission.uuid}#{validation.extension}"

    File.open(compressed.path, "rb") do |file|
      submission.image.attach(
        io: file,
        filename: filename,
        content_type: compressed.content_type
      )
    end

    return if submission.image.attached?

    submission.destroy!
    raise ValidationError, I18n.t("errors.messages.submission_failed")
  end

  def cleanup!
    @cleanup_paths.each do |path|
      FileUtils.rm_f(path)
    end
  end
end
