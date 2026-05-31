require "json"
require "open3"

class ImageMetadataExtractor
  Result = Struct.new(
    :extractor_name,
    :extractor_version,
    :raw_metadata,
    :has_vrchat_metadata,
    :vrchat_author_name,
    :vrchat_author_id,
    :vrchat_world_name,
    :vrchat_world_id,
    :captured_at,
    keyword_init: true
  )

  def self.call(...)
    new(...).call
  end

  def initialize(path:)
    @path = path
  end

  def call
    metadata = exiftool_metadata
    normalized = normalize(metadata)

    Result.new(
      extractor_name: "ExifTool",
      extractor_version: exiftool_version,
      raw_metadata: metadata,
      has_vrchat_metadata: normalized.values.compact.any?,
      **normalized
    )
  rescue StandardError => error
    Rails.logger.info("metadata extraction failed: #{error.class}: #{error.message}")
    empty_result
  end

  private

  def exiftool_metadata
    return {} unless exiftool_available?

    stdout, _stderr, status = Open3.capture3("exiftool", "-json", @path.to_s)
    return {} unless status.success?

    JSON.parse(stdout).first || {}
  end

  def exiftool_version
    return nil unless exiftool_available?

    stdout, _stderr, status = Open3.capture3("exiftool", "-ver")
    status.success? ? stdout.strip : nil
  end

  def exiftool_available?
    @exiftool_available ||= system("which", "exiftool", out: File::NULL, err: File::NULL)
  end

  def normalize(metadata)
    lower = metadata.transform_keys { |key| key.to_s.downcase }

    author_name = first_present(lower, "author", "artist", "creator", "vrchat author", "vrchat_author_name")
    author_id = first_present(lower, "author id", "user id", "vrchat_author_id", "vrchat user id")
    world_name = first_present(lower, "world", "world name", "vrchat_world_name", "vrchat world")
    world_id = first_present(lower, "world id", "vrchat_world_id", "vrchat world id")

    {
      vrchat_author_name: author_name,
      vrchat_author_id: author_id,
      vrchat_world_name: world_name,
      vrchat_world_id: world_id,
      captured_at: parse_time(first_present(lower, "createdate", "datetimeoriginal", "date/time original"))
    }
  end

  def first_present(hash, *keys)
    keys.map { |key| hash[key] }.find(&:present?)
  end

  def parse_time(value)
    Time.zone.parse(value.to_s) if value.present?
  rescue ArgumentError
    nil
  end

  def empty_result
    Result.new(
      extractor_name: "BasicMetadataExtractor",
      extractor_version: nil,
      raw_metadata: {},
      has_vrchat_metadata: false,
      vrchat_author_name: nil,
      vrchat_author_id: nil,
      vrchat_world_name: nil,
      vrchat_world_id: nil,
      captured_at: nil
    )
  end
end
