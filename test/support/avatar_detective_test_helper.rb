module AvatarDetectiveTestHelper
  PNG_1X1 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/p9sAAAAASUVORK5CYII="

  def create_answer_categories
    [
      [ "avatar", 10 ],
      [ "subject", 20 ],
      [ "photographer", 30 ],
      [ "world", 40 ],
      [ "outfit", 50 ]
    ].each do |key, position|
      category = AnswerCategory.find_or_create_by!(key: key) do |record|
        record.position = position
        record.active = true
      end
      category.answer_category_names.find_or_create_by!(lang: "ja") { |name| name.name = key }
    end
  end

  def create_user(login_id:, role: :model)
    User.create!(
      login_id: login_id,
      display_name: login_id.humanize,
      password: "password",
      role: role
    )
  end

  def png_upload
    file = Tempfile.new([ "upload", ".png" ])
    file.binmode
    file.write(Base64.decode64(PNG_1X1))
    file.rewind
    Rack::Test::UploadedFile.new(file.path, "image/png", original_filename: "image.png")
  end

  def attach_png(submission)
    submission.image.attach(
      io: StringIO.new(Base64.decode64(PNG_1X1)),
      filename: "image.png",
      content_type: "image/png"
    )
  end
end
