class CreateAvatarDetectiveCore < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :login_id, null: false
      t.string :display_name, null: false
      t.string :password_digest, null: false
      t.integer :role, null: false
      t.integer :points, null: false, default: 0
      t.datetime :disabled_at

      t.timestamps
    end

    add_index :users, :login_id, unique: true
    add_index :users, :role
    add_index :users, :points
    add_index :users, :disabled_at

    create_table :submissions do |t|
      t.string :uuid, null: false
      t.datetime :submitted_at, null: false
      t.datetime :completed_at
      t.datetime :image_purged_at
      t.integer :image_purge_reason
      t.bigint :image_purged_by_id
      t.datetime :removed_at
      t.integer :removed_reason
      t.bigint :removed_by_id
      t.text :note

      t.timestamps
    end

    add_index :submissions, :uuid, unique: true
    add_index :submissions, :submitted_at
    add_index :submissions, :completed_at
    add_index :submissions, :image_purged_at
    add_index :submissions, :image_purge_reason
    add_index :submissions, :image_purged_by_id
    add_index :submissions, :removed_at
    add_index :submissions, :removed_reason
    add_index :submissions, :removed_by_id
    add_foreign_key :submissions, :users, column: :image_purged_by_id
    add_foreign_key :submissions, :users, column: :removed_by_id

    create_table :submission_metadata do |t|
      t.references :submission, null: false, foreign_key: true, index: { unique: true }
      t.string :extractor_name, null: false
      t.string :extractor_version
      t.jsonb :raw_metadata, null: false, default: {}
      t.boolean :has_vrchat_metadata, null: false, default: false
      t.string :vrchat_author_name
      t.string :vrchat_author_id
      t.string :vrchat_world_name
      t.string :vrchat_world_id
      t.datetime :captured_at
      t.datetime :extracted_at, null: false

      t.timestamps
    end

    add_index :submission_metadata, :has_vrchat_metadata
    add_index :submission_metadata, :vrchat_author_id
    add_index :submission_metadata, :vrchat_world_id
    add_index :submission_metadata, :captured_at

    create_table :answer_categories do |t|
      t.string :key, null: false
      t.string :icon
      t.integer :position, null: false
      t.boolean :active, null: false, default: true

      t.timestamps
    end

    add_index :answer_categories, :key, unique: true
    add_index :answer_categories, :position
    add_index :answer_categories, :active

    create_table :answer_category_names do |t|
      t.references :answer_category, null: false, foreign_key: true
      t.string :lang, null: false
      t.string :name, null: false

      t.timestamps
    end

    add_index :answer_category_names, [ :answer_category_id, :lang ], unique: true
    add_index :answer_category_names, :lang

    create_table :answer_slots do |t|
      t.references :submission, null: false, foreign_key: true
      t.references :answer_category, null: false, foreign_key: true
      t.integer :status, null: false, default: 0
      t.bigint :assigned_to_id
      t.datetime :processing_started_at
      t.datetime :answered_at
      t.text :note

      t.timestamps
    end

    add_index :answer_slots, [ :submission_id, :answer_category_id ], unique: true
    add_index :answer_slots, :status
    add_index :answer_slots, :assigned_to_id
    add_index :answer_slots, :processing_started_at
    add_index :answer_slots, :answered_at
    add_foreign_key :answer_slots, :users, column: :assigned_to_id

    create_table :metadata_candidates do |t|
      t.references :answer_slot, null: false, foreign_key: true
      t.integer :source, null: false
      t.string :name
      t.string :url
      t.string :external_id
      t.integer :confidence
      t.string :raw_key
      t.text :raw_value
      t.text :note

      t.timestamps
    end

    add_index :metadata_candidates, :source
    add_index :metadata_candidates, :external_id
    add_index :metadata_candidates, :confidence

    create_table :answers do |t|
      t.references :answer_slot, null: false, foreign_key: true
      t.bigint :answered_by_id, null: false
      t.bigint :metadata_candidate_id
      t.string :name, null: false
      t.string :url
      t.integer :confidence
      t.integer :position
      t.string :target_label

      t.timestamps
    end

    add_index :answers, :answered_by_id
    add_index :answers, :metadata_candidate_id
    add_index :answers, :position
    add_index :answers, :target_label
    add_foreign_key :answers, :users, column: :answered_by_id
    add_foreign_key :answers, :metadata_candidates

    create_table :activity_logs do |t|
      t.bigint :actor_id
      t.string :subject_type
      t.bigint :subject_id
      t.string :action, null: false
      t.jsonb :metadata, null: false, default: {}

      t.timestamps
    end

    add_index :activity_logs, :actor_id
    add_index :activity_logs, [ :subject_type, :subject_id ]
    add_index :activity_logs, :action
    add_index :activity_logs, :created_at
    add_foreign_key :activity_logs, :users, column: :actor_id

    create_table :point_transactions do |t|
      t.references :user, null: false, foreign_key: true
      t.references :activity_log, foreign_key: true
      t.integer :points, null: false
      t.string :reason, null: false
      t.jsonb :metadata, null: false, default: {}

      t.timestamps
    end

    add_index :point_transactions, :reason
    add_index :point_transactions, :created_at

    create_table :agreements do |t|
      t.references :user, null: false, foreign_key: true
      t.references :subject, polymorphic: true, null: false
      t.integer :kind, null: false

      t.timestamps
    end

    add_index :agreements,
      [ :user_id, :subject_type, :subject_id, :kind ],
      unique: true,
      name: "index_agreements_on_user_subject_and_kind"
    add_index :agreements, :kind

    create_table :abuse_reports do |t|
      t.references :submission, null: false, foreign_key: true
      t.integer :reason, null: false
      t.text :body
      t.string :contact
      t.integer :status, null: false, default: 0
      t.bigint :reviewed_by_id
      t.datetime :reviewed_at

      t.timestamps
    end

    add_index :abuse_reports, :reason
    add_index :abuse_reports, :status
    add_index :abuse_reports, :reviewed_by_id
    add_index :abuse_reports, :created_at
    add_foreign_key :abuse_reports, :users, column: :reviewed_by_id
  end
end
