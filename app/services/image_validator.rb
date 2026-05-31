class ImageValidator
  class ValidationError < StandardError; end

  MAX_FILE_SIZE = 10.megabytes
  JPEG_MAGIC = "\xFF\xD8\xFF".b.freeze
  PNG_MAGIC = "\x89PNG\r\n\x1A\n".b.freeze
  CONTENT_TYPES = {
    "image/jpeg" => ".jpg",
    "image/png" => ".png"
  }.freeze

  Result = Struct.new(:content_type, :extension, keyword_init: true)

  def self.call(...)
    new(...).call
  end

  def initialize(path:, content_type: nil, byte_size: nil)
    @path = path
    @content_type = content_type
    @byte_size = byte_size
  end

  def call
    raise ValidationError, I18n.t("errors.messages.image_required") unless @path.present?
    raise ValidationError, I18n.t("errors.messages.image_too_large") if file_size > MAX_FILE_SIZE

    detected_content_type = detect_content_type
    raise ValidationError, I18n.t("errors.messages.unsupported_image_type") unless detected_content_type

    if @content_type.present? && CONTENT_TYPES.exclude?(@content_type)
      raise ValidationError, I18n.t("errors.messages.unsupported_image_type")
    end

    ensure_image_loadable!

    Result.new(
      content_type: detected_content_type,
      extension: CONTENT_TYPES.fetch(detected_content_type)
    )
  end

  private

  def file_size
    @byte_size || File.size(@path)
  end

  def detect_content_type
    header = File.binread(@path, 16)
    return "image/jpeg" if header.start_with?(JPEG_MAGIC)
    return "image/png" if header.start_with?(PNG_MAGIC)

    nil
  end

  def ensure_image_loadable!
    require "vips"

    Vips::Image.new_from_file(@path, access: :sequential)
  rescue LoadError
    true
  rescue Vips::Error
    raise ValidationError, I18n.t("errors.messages.image_unreadable")
  end
end
