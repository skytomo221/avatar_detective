# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_05_31_100108) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "abuse_reports", force: :cascade do |t|
    t.text "body"
    t.string "contact"
    t.datetime "created_at", null: false
    t.integer "reason", null: false
    t.datetime "reviewed_at"
    t.bigint "reviewed_by_id"
    t.integer "status", default: 0, null: false
    t.bigint "submission_id", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_abuse_reports_on_created_at"
    t.index ["reason"], name: "index_abuse_reports_on_reason"
    t.index ["reviewed_by_id"], name: "index_abuse_reports_on_reviewed_by_id"
    t.index ["status"], name: "index_abuse_reports_on_status"
    t.index ["submission_id"], name: "index_abuse_reports_on_submission_id"
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "activity_logs", force: :cascade do |t|
    t.string "action", null: false
    t.bigint "actor_id"
    t.datetime "created_at", null: false
    t.jsonb "metadata", default: {}, null: false
    t.bigint "subject_id"
    t.string "subject_type"
    t.datetime "updated_at", null: false
    t.index ["action"], name: "index_activity_logs_on_action"
    t.index ["actor_id"], name: "index_activity_logs_on_actor_id"
    t.index ["created_at"], name: "index_activity_logs_on_created_at"
    t.index ["subject_type", "subject_id"], name: "index_activity_logs_on_subject_type_and_subject_id"
  end

  create_table "agreements", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "kind", null: false
    t.bigint "subject_id", null: false
    t.string "subject_type", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["kind"], name: "index_agreements_on_kind"
    t.index ["subject_type", "subject_id"], name: "index_agreements_on_subject"
    t.index ["user_id", "subject_type", "subject_id", "kind"], name: "index_agreements_on_user_subject_and_kind", unique: true
    t.index ["user_id"], name: "index_agreements_on_user_id"
  end

  create_table "answer_categories", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.string "icon"
    t.string "key", null: false
    t.integer "position", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_answer_categories_on_active"
    t.index ["key"], name: "index_answer_categories_on_key", unique: true
    t.index ["position"], name: "index_answer_categories_on_position"
  end

  create_table "answer_category_names", force: :cascade do |t|
    t.bigint "answer_category_id", null: false
    t.datetime "created_at", null: false
    t.string "lang", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.index ["answer_category_id", "lang"], name: "index_answer_category_names_on_answer_category_id_and_lang", unique: true
    t.index ["answer_category_id"], name: "index_answer_category_names_on_answer_category_id"
    t.index ["lang"], name: "index_answer_category_names_on_lang"
  end

  create_table "answer_slots", force: :cascade do |t|
    t.bigint "answer_category_id", null: false
    t.datetime "answered_at"
    t.bigint "assigned_to_id"
    t.datetime "created_at", null: false
    t.text "note"
    t.datetime "processing_started_at"
    t.integer "status", default: 0, null: false
    t.bigint "submission_id", null: false
    t.datetime "updated_at", null: false
    t.index ["answer_category_id"], name: "index_answer_slots_on_answer_category_id"
    t.index ["answered_at"], name: "index_answer_slots_on_answered_at"
    t.index ["assigned_to_id"], name: "index_answer_slots_on_assigned_to_id"
    t.index ["processing_started_at"], name: "index_answer_slots_on_processing_started_at"
    t.index ["status"], name: "index_answer_slots_on_status"
    t.index ["submission_id", "answer_category_id"], name: "index_answer_slots_on_submission_id_and_answer_category_id", unique: true
    t.index ["submission_id"], name: "index_answer_slots_on_submission_id"
  end

  create_table "answers", force: :cascade do |t|
    t.bigint "answer_slot_id", null: false
    t.bigint "answered_by_id", null: false
    t.integer "confidence"
    t.datetime "created_at", null: false
    t.bigint "metadata_candidate_id"
    t.string "name", null: false
    t.integer "position"
    t.string "target_label"
    t.datetime "updated_at", null: false
    t.string "url"
    t.index ["answer_slot_id"], name: "index_answers_on_answer_slot_id"
    t.index ["answered_by_id"], name: "index_answers_on_answered_by_id"
    t.index ["metadata_candidate_id"], name: "index_answers_on_metadata_candidate_id"
    t.index ["position"], name: "index_answers_on_position"
    t.index ["target_label"], name: "index_answers_on_target_label"
  end

  create_table "metadata_candidates", force: :cascade do |t|
    t.bigint "answer_slot_id", null: false
    t.integer "confidence"
    t.datetime "created_at", null: false
    t.string "external_id"
    t.string "name"
    t.text "note"
    t.string "raw_key"
    t.text "raw_value"
    t.integer "source", null: false
    t.datetime "updated_at", null: false
    t.string "url"
    t.index ["answer_slot_id"], name: "index_metadata_candidates_on_answer_slot_id"
    t.index ["confidence"], name: "index_metadata_candidates_on_confidence"
    t.index ["external_id"], name: "index_metadata_candidates_on_external_id"
    t.index ["source"], name: "index_metadata_candidates_on_source"
  end

  create_table "point_transactions", force: :cascade do |t|
    t.bigint "activity_log_id"
    t.datetime "created_at", null: false
    t.jsonb "metadata", default: {}, null: false
    t.integer "points", null: false
    t.string "reason", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["activity_log_id"], name: "index_point_transactions_on_activity_log_id"
    t.index ["created_at"], name: "index_point_transactions_on_created_at"
    t.index ["reason"], name: "index_point_transactions_on_reason"
    t.index ["user_id"], name: "index_point_transactions_on_user_id"
  end

  create_table "submission_metadata", force: :cascade do |t|
    t.datetime "captured_at"
    t.datetime "created_at", null: false
    t.datetime "extracted_at", null: false
    t.string "extractor_name", null: false
    t.string "extractor_version"
    t.boolean "has_vrchat_metadata", default: false, null: false
    t.jsonb "raw_metadata", default: {}, null: false
    t.bigint "submission_id", null: false
    t.datetime "updated_at", null: false
    t.string "vrchat_author_id"
    t.string "vrchat_author_name"
    t.string "vrchat_world_id"
    t.string "vrchat_world_name"
    t.index ["captured_at"], name: "index_submission_metadata_on_captured_at"
    t.index ["has_vrchat_metadata"], name: "index_submission_metadata_on_has_vrchat_metadata"
    t.index ["submission_id"], name: "index_submission_metadata_on_submission_id", unique: true
    t.index ["vrchat_author_id"], name: "index_submission_metadata_on_vrchat_author_id"
    t.index ["vrchat_world_id"], name: "index_submission_metadata_on_vrchat_world_id"
  end

  create_table "submissions", force: :cascade do |t|
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.integer "image_purge_reason"
    t.datetime "image_purged_at"
    t.bigint "image_purged_by_id"
    t.text "note"
    t.datetime "removed_at"
    t.bigint "removed_by_id"
    t.integer "removed_reason"
    t.datetime "submitted_at", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["completed_at"], name: "index_submissions_on_completed_at"
    t.index ["image_purge_reason"], name: "index_submissions_on_image_purge_reason"
    t.index ["image_purged_at"], name: "index_submissions_on_image_purged_at"
    t.index ["image_purged_by_id"], name: "index_submissions_on_image_purged_by_id"
    t.index ["removed_at"], name: "index_submissions_on_removed_at"
    t.index ["removed_by_id"], name: "index_submissions_on_removed_by_id"
    t.index ["removed_reason"], name: "index_submissions_on_removed_reason"
    t.index ["submitted_at"], name: "index_submissions_on_submitted_at"
    t.index ["uuid"], name: "index_submissions_on_uuid", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "disabled_at"
    t.string "display_name", null: false
    t.string "login_id", null: false
    t.string "password_digest", null: false
    t.integer "points", default: 0, null: false
    t.integer "role", null: false
    t.datetime "updated_at", null: false
    t.index ["disabled_at"], name: "index_users_on_disabled_at"
    t.index ["login_id"], name: "index_users_on_login_id", unique: true
    t.index ["points"], name: "index_users_on_points"
    t.index ["role"], name: "index_users_on_role"
  end

  add_foreign_key "abuse_reports", "submissions"
  add_foreign_key "abuse_reports", "users", column: "reviewed_by_id"
  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "activity_logs", "users", column: "actor_id"
  add_foreign_key "agreements", "users"
  add_foreign_key "answer_category_names", "answer_categories"
  add_foreign_key "answer_slots", "answer_categories"
  add_foreign_key "answer_slots", "submissions"
  add_foreign_key "answer_slots", "users", column: "assigned_to_id"
  add_foreign_key "answers", "answer_slots"
  add_foreign_key "answers", "metadata_candidates"
  add_foreign_key "answers", "users", column: "answered_by_id"
  add_foreign_key "metadata_candidates", "answer_slots"
  add_foreign_key "point_transactions", "activity_logs"
  add_foreign_key "point_transactions", "users"
  add_foreign_key "submission_metadata", "submissions"
  add_foreign_key "submissions", "users", column: "image_purged_by_id"
  add_foreign_key "submissions", "users", column: "removed_by_id"
end
