class ImageCompressor
  Result = Struct.new(:path, :content_type, :cleanup_paths, keyword_init: true)

  def self.call(...)
    new(...).call
  end

  def initialize(input_path:, content_type:)
    @input_path = input_path.to_s
    @content_type = content_type
  end

  def call
    case @content_type
    when "image/png"
      compress_png
    when "image/jpeg"
      Result.new(path: @input_path, content_type: @content_type, cleanup_paths: [])
    else
      raise ArgumentError, "unsupported content type"
    end
  end

  private

  def compress_png
    return original unless pngquant_available?

    output = Tempfile.new([ "avatar-detective-compressed", ".png" ])
    output.close

    success = system(
      "pngquant",
      "--force",
      "--strip",
      "--output",
      output.path,
      @input_path,
      out: File::NULL,
      err: File::NULL
    )

    return original unless success && File.size?(output.path)

    Result.new(path: output.path, content_type: @content_type, cleanup_paths: [ output.path ])
  end

  def pngquant_available?
    @pngquant_available ||= system("which", "pngquant", out: File::NULL, err: File::NULL)
  end

  def original
    Result.new(path: @input_path, content_type: @content_type, cleanup_paths: [])
  end
end
