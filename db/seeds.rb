categories = [
  { key: "avatar", icon: "user", position: 10 },
  { key: "outfit", icon: "shirt", position: 20 },
  { key: "world", icon: "globe", position: 30 },
  { key: "photographer", icon: "camera", position: 40 },
  { key: "subject", icon: "scan-face", position: 50 }
]

names = {
  "avatar" => {
    "ja" => "アバター",
    "en" => "Avatar",
    "ko" => "아바타",
    "zh" => "虚拟形象"
  },
  "subject" => {
    "ja" => "被写体",
    "en" => "Subject",
    "ko" => "피사체",
    "zh" => "被摄对象"
  },
  "photographer" => {
    "ja" => "撮影者",
    "en" => "Photographer",
    "ko" => "촬영자",
    "zh" => "拍摄者"
  },
  "world" => {
    "ja" => "ワールド",
    "en" => "World",
    "ko" => "월드",
    "zh" => "世界"
  },
  "outfit" => {
    "ja" => "衣装",
    "en" => "Outfit",
    "ko" => "의상",
    "zh" => "服装"
  }
}

categories.each do |attrs|
  category = AnswerCategory.find_or_initialize_by(key: attrs.fetch(:key))
  category.update!(attrs.merge(active: true))

  names.fetch(category.key).each do |lang, name|
    category.answer_category_names.find_or_initialize_by(lang: lang).update!(name: name)
  end
end

admin_login_id = ENV["AVATAR_DETECTIVE_ADMIN_LOGIN_ID"]
admin_password = ENV["AVATAR_DETECTIVE_ADMIN_PASSWORD"]
admin_display_name = ENV["AVATAR_DETECTIVE_ADMIN_DISPLAY_NAME"].presence || "Administrator"

if admin_login_id.present? && admin_password.present?
  User.find_or_initialize_by(login_id: admin_login_id).tap do |user|
    user.display_name = admin_display_name
    user.role = :administrator
    user.password = admin_password if user.new_record? || admin_password.present?
    user.save!
  end
elsif !Rails.env.production?
  User.find_or_initialize_by(login_id: "admin").tap do |user|
    user.display_name = "Development Administrator"
    user.role = :administrator
    user.password = "password" if user.new_record?
    user.save!
  end
end
