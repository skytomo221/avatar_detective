# Data Model

## 1. Document Purpose

このドキュメントは、`avatar_detective` のMVPにおけるデータモデル設計を定義する。

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、画像に写っているアバター、被写体、撮影者、ワールド、衣装などを、人間の回答者が推定するRailsアプリケーションである。

本ドキュメントでは、MVPで作成するテーブル、カラム、関連、enum、index、制約、削除方針をまとめる。

ADR間で差分がある場合、MVP実装ではこのドキュメントの内容を優先する。

## 2. Design Principles

MVPでは、以下の方針でデータモデルを設計する。

* ユーザー向け概念は「案件 / Case」とする
* Rails内部の中心モデルは `Submission` とする
* `Case` というRailsモデルは作らない
* 回答者は `User.role = model` で表現する
* `Model` というRailsモデルは作らない
* 画像内容の判定はAI・機械学習モデルではなく人間が行う
* 投稿画像は機械学習モデルの学習・訓練に使用しない
* 画像は1案件につき1枚のみとする
* 投稿可能形式は JPEG / PNG のみとする
* 圧縮前の元画像は永続保存しない
* 圧縮済み画像のみActive Storageで保存する
* 画像メタデータは圧縮前に抽出する
* メタデータは最終回答ではなく回答候補として扱う
* `AnswerSlot.status` をカテゴリ別判定状態の正とする
* `Submission.status` は持たない
* 案件全体の状態は `AnswerSlot` 群から算出する
* ポイント履歴は `PointTransaction` を正とする
* `users.points` は現在ポイントのキャッシュとする
* `ActivityLog.metadata` と `PointTransaction.metadata` はJSONBで補足情報を保存する
* `metadata` という単独テーブルは作らない

## 3. Database Tables

MVPで作成する主なテーブルは以下である。

```txt
users
submissions
submission_metadata
answer_categories
answer_category_names
answer_slots
answers
metadata_candidates
activity_logs
point_transactions
agreements
abuse_reports
```

Rails標準のActive Storage関連テーブルも利用する。

```txt
active_storage_blobs
active_storage_attachments
active_storage_variant_records
```

Active Storage標準テーブルの詳細カラム定義は、このドキュメントでは扱わない。

## 4. High-Level ER Diagram

```mermaid
erDiagram
  USER ||--o{ ANSWER : creates
  USER ||--o{ ANSWER_SLOT : assigned
  USER ||--o{ ACTIVITY_LOG : acts
  USER ||--o{ POINT_TRANSACTION : earns
  USER ||--o{ AGREEMENT : agrees
  USER ||--o{ SUBMISSION : removes
  USER ||--o{ ABUSE_REPORT : reviews

  SUBMISSION ||--|| SUBMISSION_METADATA : has_one
  SUBMISSION ||--o{ ANSWER_SLOT : has_many
  SUBMISSION ||--o{ ABUSE_REPORT : receives

  ANSWER_CATEGORY ||--o{ ANSWER_CATEGORY_NAME : has_many
  ANSWER_CATEGORY ||--o{ ANSWER_SLOT : has_many

  ANSWER_SLOT ||--o{ ANSWER : has_many
  ANSWER_SLOT ||--o{ METADATA_CANDIDATE : has_many
  ANSWER_SLOT ||--o{ AGREEMENT : receives

  METADATA_CANDIDATE ||--o{ ANSWER : adopted_as
  ANSWER ||--o{ AGREEMENT : receives

  ACTIVITY_LOG ||--o{ POINT_TRANSACTION : supports
```

## 5. Common Column Conventions

すべての通常テーブルは、原則として以下を持つ。

```txt
id
created_at
updated_at
```

主キーはRails標準の `bigint` IDを使う。

外部キーは `t.references` を基本とする。

enumはRails enumを前提に、DB上はintegerで保存する。

JSONBカラムは、PostgreSQLの `jsonb` を使う。

```rb
t.jsonb :metadata, null: false, default: {}
```

## 6. User

`User` は、管理画面にログインできる利用者を表す。

未ログイン投稿者は `User` として管理しない。

### 6.1 Columns

```txt
users
- id
- login_id
- display_name
- password_digest
- role
- points
- disabled_at
- created_at
- updated_at
```

### 6.2 Column Details

| column            |     type |  null | description                 |
| ----------------- | -------: | ----: | --------------------------- |
| `login_id`        |   string | false | ログインに使う識別子                  |
| `display_name`    |   string | false | 管理画面や探偵モデル表示に使う名前           |
| `password_digest` |   string | false | `has_secure_password` 用     |
| `role`            |  integer | false | `model` または `administrator` |
| `points`          |  integer | false | 現在ポイントのキャッシュ                |
| `disabled_at`     | datetime |  true | 停止日時。停止されていなければNULL         |

### 6.3 Role Enum

```rb
class User < ApplicationRecord
  has_secure_password

  enum :role, {
    model: 0,
    administrator: 1
  }
end
```

### 6.4 Points

`users.points` はポイント現在値のキャッシュである。

正確なポイント履歴は `point_transactions` を正とする。

不整合が起きた場合は、`point_transactions.points` の合計から `users.points` を再集計できるようにする。

### 6.5 Disable Policy

MVPでは、Userの物理削除よりも停止を優先する。

回答、活動ログ、ポイント履歴、同意履歴との整合性を保つため、通常の運用では `disabled_at` を設定してログイン不可にする。

### 6.6 Indexes

```txt
unique index users.login_id
index users.role
index users.points
index users.disabled_at
```

### 6.7 Associations

```rb
class User < ApplicationRecord
  has_many :assigned_answer_slots,
    class_name: "AnswerSlot",
    foreign_key: :assigned_to_id,
    dependent: :nullify,
    inverse_of: :assigned_to

  has_many :answers,
    foreign_key: :answered_by_id,
    dependent: :restrict_with_exception,
    inverse_of: :answered_by

  has_many :activity_logs,
    foreign_key: :actor_id,
    dependent: :nullify,
    inverse_of: :actor

  has_many :point_transactions,
    dependent: :restrict_with_exception

  has_many :agreements,
    dependent: :restrict_with_exception

  has_many :reviewed_abuse_reports,
    class_name: "AbuseReport",
    foreign_key: :reviewed_by_id,
    dependent: :nullify,
    inverse_of: :reviewed_by
end
```

## 7. Submission

`Submission` は、投稿された案件を表す中心モデルである。

ユーザー向けには「Case / 案件」と呼ぶ。

公開URLは `/cases/:uuid` とする。

### 7.1 Columns

```txt
submissions
- id
- uuid
- submitted_at
- completed_at
- image_purged_at
- image_purge_reason
- image_purged_by_id
- removed_at
- removed_reason
- removed_by_id
- note
- created_at
- updated_at
```

### 7.2 Column Details

| column               |     type |  null | description                |
| -------------------- | -------: | ----: | -------------------------- |
| `uuid`               |   string | false | 公開URL用UUID                 |
| `submitted_at`       | datetime | false | 投稿日時                       |
| `completed_at`       | datetime |  true | 全AnswerSlotが終端状態になった日時     |
| `image_purged_at`    | datetime |  true | 圧縮済み画像を削除した日時              |
| `image_purge_reason` |  integer |  true | 画像削除理由                     |
| `image_purged_by_id` |   bigint |  true | 手動画像削除を行ったUser             |
| `removed_at`         | datetime |  true | 案件を削除済み扱いにした日時             |
| `removed_reason`     |  integer |  true | 案件削除済み扱いの理由                |
| `removed_by_id`      |   bigint |  true | 案件削除済み扱いを行ったUser           |
| `note`               |     text |  true | 投稿者補足または内部補足。公開扱いは画面側で制御する |

### 7.3 No Submission Status Column

MVPでは `submissions.status` は持たない。

案件全体の状態は、紐づく `answer_slots.status` から都度算出する。

理由は以下である。

* `AnswerSlot.status` がカテゴリ別判定状態の正である
* 初期カテゴリは少数であり、パフォーマンス上の問題が小さい
* キャッシュカラムを持つことによる不整合を避けられる
* MVPでは状態集約ロジックを単純に保てる

### 7.4 Computed Status

案件全体の表示用状態は、以下の優先順位で算出する。

```txt
1. removed_at がある場合: removed
2. image_purged_at がある場合: gone
3. 1つ以上の AnswerSlot が processing: processing
4. 1つ以上の AnswerSlot が queued: queued
5. すべての AnswerSlot が skipped: skipped
6. 1つ以上の AnswerSlot が answered: answered
7. それ以外: unknown
```

実装例は以下である。

```rb
class Submission < ApplicationRecord
  TERMINAL_ANSWER_SLOT_STATUSES = %w[unknown answered skipped].freeze

  def computed_status
    return :removed if removed_at.present?
    return :gone if image_purged_at.present?

    slots = answer_slots.to_a

    if slots.any?(&:processing?)
      :processing
    elsif slots.any?(&:queued?)
      :queued
    elsif slots.all?(&:skipped?)
      :skipped
    elsif slots.any?(&:answered?)
      :answered
    else
      :unknown
    end
  end

  def completed?
    answer_slots.all? do |slot|
      TERMINAL_ANSWER_SLOT_STATUSES.include?(slot.status)
    end
  end
end
```

### 7.5 Completed At

`completed_at` は、すべての `AnswerSlot` が終端状態になったときに設定する。

終端状態は以下である。

```txt
unknown
answered
skipped
```

終端状態から `queued` または `processing` に戻った場合は、`completed_at` を解除してよい。

### 7.6 Image Purge Reason Enum

画像削除理由は以下とする。

```rb
enum :image_purge_reason, {
  expired: 0,
  nsfw: 1,
  abuse: 2,
  privacy: 3,
  manual: 4
}, prefix: true
```

意味は以下である。

| value     | description            |
| --------- | ---------------------- |
| `expired` | 案件完了後1週間が経過したため自動削除    |
| `nsfw`    | NSFWまたは性的に不適切な画像として削除  |
| `abuse`   | 晒し、嫌がらせ、攻撃、追跡、スパムなどの疑い |
| `privacy` | 個人情報、機密情報、追跡につながる情報を含む |
| `manual`  | その他の運営判断による手動削除        |

### 7.7 Removed Reason Enum

案件削除済み扱いの理由も、MVPでは画像削除理由と同じ5種類を使う。

```rb
enum :removed_reason, {
  expired: 0,
  nsfw: 1,
  abuse: 2,
  privacy: 3,
  manual: 4
}, prefix: true
```

ただし、通常の期限切れ削除では `removed_at` は設定しない。

`removed_at` は、不適切案件、晒し目的、プライバシー問題などにより、案件自体を公開不能にする場合に使う。

### 7.8 Public Access After Purge or Removal

以下のいずれかに該当する場合、公開案件ページは `410 Gone` とする。

```txt
image_purged_at がある
removed_at がある
```

画像削除後または案件削除済み扱い後は、公開画面では回答結果も表示しない。

### 7.9 Image Attachment

画像はActive Storageで管理する。

```rb
class Submission < ApplicationRecord
  has_one_attached :image
end
```

保存する画像は圧縮済み画像のみである。

圧縮前の元画像は永続保存しない。

### 7.10 Indexes

```txt
unique index submissions.uuid
index submissions.submitted_at
index submissions.completed_at
index submissions.image_purged_at
index submissions.image_purge_reason
index submissions.image_purged_by_id
index submissions.removed_at
index submissions.removed_reason
index submissions.removed_by_id
```

### 7.11 Associations

```rb
class Submission < ApplicationRecord
  has_one_attached :image

  has_one :submission_metadata, dependent: :destroy
  has_many :answer_slots, dependent: :destroy
  has_many :answers, through: :answer_slots
  has_many :abuse_reports, dependent: :destroy

  belongs_to :image_purged_by,
    class_name: "User",
    optional: true

  belongs_to :removed_by,
    class_name: "User",
    optional: true
end
```

## 8. SubmissionMetadata

`SubmissionMetadata` は、1つの `Submission` に対して1件作成する。

画像ファイルから抽出した生メタデータと、VRChat由来と判断した正規化済み情報を保存する。

`metadata` という単独テーブルは作らない。

### 8.1 Columns

```txt
submission_metadata
- id
- submission_id
- extractor_name
- extractor_version
- raw_metadata
- has_vrchat_metadata
- vrchat_author_name
- vrchat_author_id
- vrchat_world_name
- vrchat_world_id
- captured_at
- extracted_at
- created_at
- updated_at
```

### 8.2 Column Details

| column                |     type |  null | description         |
| --------------------- | -------: | ----: | ------------------- |
| `submission_id`       |   bigint | false | 対象Submission        |
| `extractor_name`      |   string | false | 抽出処理名。例: `ExifTool` |
| `extractor_version`   |   string |  true | 抽出ツールバージョン          |
| `raw_metadata`        |    jsonb | false | 抽出した生メタデータ          |
| `has_vrchat_metadata` |  boolean | false | VRChat由来らしきメタデータ有無  |
| `vrchat_author_name`  |   string |  true | 撮影者名または作者名として抽出した値  |
| `vrchat_author_id`    |   string |  true | 撮影者または作者IDとして抽出した値  |
| `vrchat_world_name`   |   string |  true | ワールド名として抽出した値       |
| `vrchat_world_id`     |   string |  true | ワールドIDとして抽出した値      |
| `captured_at`         | datetime |  true | 撮影日時として抽出した値        |
| `extracted_at`        | datetime | false | メタデータ抽出日時           |

### 8.3 raw_metadata

`raw_metadata` はJSONBとする。

画像や抽出ツールによってキーが変わるため、正規カラム化せず生データとして保持する。

`raw_metadata` は公開画面には表示しない。

### 8.4 Indexes

```txt
unique index submission_metadata.submission_id
index submission_metadata.has_vrchat_metadata
index submission_metadata.vrchat_author_id
index submission_metadata.vrchat_world_id
index submission_metadata.captured_at
```

### 8.5 Associations

```rb
class SubmissionMetadata < ApplicationRecord
  belongs_to :submission

  validates :extractor_name, presence: true
  validates :raw_metadata, presence: true
  validates :extracted_at, presence: true
end
```

## 9. AnswerCategory

`AnswerCategory` は回答カテゴリを表す。

初期カテゴリは以下である。

```txt
avatar
subject
photographer
world
outfit
```

表示名は `AnswerCategoryName` で言語別に管理する。

### 9.1 Columns

```txt
answer_categories
- id
- key
- icon
- position
- active
- created_at
- updated_at
```

### 9.2 Column Details

| column     |    type |  null | description   |
| ---------- | ------: | ----: | ------------- |
| `key`      |  string | false | 安定識別子。英語で定義する |
| `icon`     |  string |  true | 表示用アイコン識別子    |
| `position` | integer | false | 表示順           |
| `active`   | boolean | false | 有効カテゴリかどうか    |

### 9.3 Initial Keys

```txt
avatar
subject
photographer
world
outfit
```

### 9.4 Why key is required

候補生成や実装上の分岐でカテゴリを特定するため、表示名ではなく `key` を使う。

表示名は変更や多言語化の対象になるため、実装上の識別子には使わない。

### 9.5 Indexes

```txt
unique index answer_categories.key
index answer_categories.position
index answer_categories.active
```

### 9.6 Associations

```rb
class AnswerCategory < ApplicationRecord
  has_many :answer_category_names, dependent: :destroy
  has_many :answer_slots, dependent: :restrict_with_exception
  has_many :answers, through: :answer_slots

  validates :key, presence: true, uniqueness: true
  validates :position, presence: true
end
```

## 10. AnswerCategoryName

`AnswerCategoryName` は、回答カテゴリの表示名を言語別に管理する。

### 10.1 Columns

```txt
answer_category_names
- id
- answer_category_id
- lang
- name
- created_at
- updated_at
```

### 10.2 Column Details

| column               |   type |  null | description         |
| -------------------- | -----: | ----: | ------------------- |
| `answer_category_id` | bigint | false | 対象AnswerCategory    |
| `lang`               | string | false | 言語コード。例: `ja`, `en` |
| `name`               | string | false | 表示名                 |

### 10.3 Initial Records

```txt
avatar / ja / アバター
subject / ja / 被写体
photographer / ja / 撮影者
world / ja / ワールド
outfit / ja / 衣装
```

必要に応じて英語名も追加する。

```txt
avatar / en / Avatar
subject / en / Subject
photographer / en / Photographer
world / en / World
outfit / en / Outfit
```

### 10.4 Indexes

```txt
unique index answer_category_names.answer_category_id + lang
index answer_category_names.lang
```

### 10.5 Associations

```rb
class AnswerCategoryName < ApplicationRecord
  belongs_to :answer_category

  validates :lang, presence: true
  validates :name, presence: true
  validates :lang, uniqueness: { scope: :answer_category_id }
end
```

## 11. AnswerSlot

`AnswerSlot` は、1つの `Submission` における1つの `AnswerCategory` の回答枠を表す。

カテゴリ別判定状態の正は `AnswerSlot.status` である。

### 11.1 Columns

```txt
answer_slots
- id
- submission_id
- answer_category_id
- status
- assigned_to_id
- processing_started_at
- answered_at
- note
- created_at
- updated_at
```

### 11.2 Column Details

| column                  |     type |  null | description      |
| ----------------------- | -------: | ----: | ---------------- |
| `submission_id`         |   bigint | false | 対象Submission     |
| `answer_category_id`    |   bigint | false | 対象カテゴリ           |
| `status`                |  integer | false | カテゴリ別判定状態        |
| `assigned_to_id`        |   bigint |  true | 担当User           |
| `processing_started_at` | datetime |  true | 判定開始日時           |
| `answered_at`           | datetime |  true | 回答完了日時           |
| `note`                  |     text |  true | 内部メモ。公開画面には表示しない |

### 11.3 Status Enum

```rb
enum :status, {
  queued: 0,
  processing: 1,
  unknown: 2,
  answered: 3,
  skipped: 4
}
```

### 11.4 Status Meanings

| status       | 表示名     | meaning            |
| ------------ | ------- | ------------------ |
| `queued`     | 判定キュー待ち | Modelによる判定作業を待っている |
| `processing` | 判定中     | Modelが調査している       |
| `unknown`    | 判定不能    | 情報不足などで回答できない      |
| `answered`   | 回答済み    | 1件以上のAnswerが作成された  |
| `skipped`    | 対象外     | そのカテゴリはこの案件では対象外   |

### 11.5 Terminal Statuses

終端状態は以下である。

```txt
unknown
answered
skipped
```

すべての `AnswerSlot` が終端状態になったとき、`Submission.completed_at` を設定する。

### 11.6 Default Slot Creation

`Submission` 作成時に、有効な `AnswerCategory` ごとに `AnswerSlot` を作成する。

```rb
class Submission < ApplicationRecord
  after_create :create_default_answer_slots

  private

  def create_default_answer_slots
    AnswerCategory.where(active: true).order(:position).find_each do |category|
      answer_slots.create!(
        answer_category: category,
        status: :queued
      )
    end
  end
end
```

### 11.7 Indexes

```txt
unique index answer_slots.submission_id + answer_category_id
index answer_slots.status
index answer_slots.assigned_to_id
index answer_slots.processing_started_at
index answer_slots.answered_at
```

### 11.8 Associations

```rb
class AnswerSlot < ApplicationRecord
  belongs_to :submission
  belongs_to :answer_category
  belongs_to :assigned_to,
    class_name: "User",
    optional: true

  has_many :answers, dependent: :destroy
  has_many :metadata_candidates, dependent: :destroy
  has_many :agreements, as: :subject, dependent: :destroy
end
```

## 12. Answer

`Answer` は、人間の回答者が作成した最終的な回答を表す。

1つの `AnswerSlot` は複数の `Answer` を持てる。

### 12.1 Columns

```txt
answers
- id
- answer_slot_id
- answered_by_id
- metadata_candidate_id
- name
- url
- confidence
- position
- target_label
- created_at
- updated_at
```

### 12.2 Column Details

| column                  |    type |  null | description                     |
| ----------------------- | ------: | ----: | ------------------------------- |
| `answer_slot_id`        |  bigint | false | 対象AnswerSlot                    |
| `answered_by_id`        |  bigint | false | 回答したUser                        |
| `metadata_candidate_id` |  bigint |  true | 採用元MetadataCandidate。手動回答ならNULL |
| `name`                  |  string | false | 回答名                             |
| `url`                   |  string |  true | 関連URL                           |
| `confidence`            | integer |  true | 確信度                             |
| `position`              | integer |  true | 表示順                             |
| `target_label`          |  string |  true | 画像内対象ラベル                        |

### 12.3 No note Column

MVPでは `answers.note` は作らない。

回答に公開しない補足を書く運用を避け、内部メモは必要に応じて `AnswerSlot.note` や `ActivityLog.metadata` に寄せる。

将来的に回答ごとの内部メモや公開コメントが必要になった場合は、別途 `internal_note` や `public_note` の追加を検討する。

### 12.4 Metadata Candidate Adoption

`answers.metadata_candidate_id` がNULLでなければ、メタデータ候補を採用して作成された回答である。

`answers.source` は作らない。

手動回答かどうかは以下で判定する。

```rb
class Answer < ApplicationRecord
  scope :manual, -> { where(metadata_candidate_id: nil) }
  scope :adopted_from_metadata, -> { where.not(metadata_candidate_id: nil) }

  def manual?
    metadata_candidate_id.nil?
  end

  def adopted_from_metadata?
    metadata_candidate_id.present?
  end
end
```

### 12.5 Indexes

```txt
index answers.answer_slot_id
index answers.answered_by_id
index answers.metadata_candidate_id
index answers.position
index answers.target_label
```

### 12.6 Associations

```rb
class Answer < ApplicationRecord
  belongs_to :answer_slot
  belongs_to :answered_by,
    class_name: "User"
  belongs_to :metadata_candidate,
    optional: true

  has_many :agreements, as: :subject, dependent: :destroy
end
```

## 13. MetadataCandidate

`MetadataCandidate` は、画像メタデータなどから作られた回答候補を表す。

最終回答ではない。

公開画面には表示しない。

### 13.1 Columns

```txt
metadata_candidates
- id
- answer_slot_id
- source
- name
- url
- external_id
- confidence
- raw_key
- raw_value
- note
- created_at
- updated_at
```

### 13.2 Column Details

| column           |    type |  null | description           |
| ---------------- | ------: | ----: | --------------------- |
| `answer_slot_id` |  bigint | false | 候補が属するAnswerSlot      |
| `source`         | integer | false | 候補の出所                 |
| `name`           |  string |  true | 候補名                   |
| `url`            |  string |  true | 候補URL                 |
| `external_id`    |  string |  true | VRChatユーザーIDやワールドIDなど |
| `confidence`     | integer |  true | 候補としての確度              |
| `raw_key`        |  string |  true | 候補生成に使ったキー            |
| `raw_value`      |    text |  true | 候補生成に使った値             |
| `note`           |    text |  true | 内部メモ                  |

### 13.3 Source Enum

```rb
enum :source, {
  vrchat_metadata: 0,
  filename: 1,
  manual: 2,
  other: 3
}
```

MVPでは主に `vrchat_metadata` を使う。

### 13.4 Candidate Categories

MVPでは、メタデータ候補は主に以下のカテゴリに作成する。

```txt
photographer
world
```

アバター、被写体、衣装については、メタデータから直接回答できる前提にしない。

### 13.5 Indexes

```txt
index metadata_candidates.answer_slot_id
index metadata_candidates.source
index metadata_candidates.external_id
index metadata_candidates.confidence
```

### 13.6 Associations

```rb
class MetadataCandidate < ApplicationRecord
  belongs_to :answer_slot
  has_many :answers, dependent: :nullify
end
```

## 14. ActivityLog

`ActivityLog` は、主要操作の履歴を表す。

誰が、何に対して、どのような操作を行ったかを保存する。

### 14.1 Columns

```txt
activity_logs
- id
- actor_id
- subject_type
- subject_id
- action
- metadata
- created_at
- updated_at
```

### 14.2 Column Details

| column         |   type |  null | description          |
| -------------- | -----: | ----: | -------------------- |
| `actor_id`     | bigint |  true | 操作したUser。ジョブ等ではNULL可 |
| `subject_type` | string |  true | 操作対象モデル名             |
| `subject_id`   | bigint |  true | 操作対象ID               |
| `action`       | string | false | 操作種別                 |
| `metadata`     |  jsonb | false | 操作の補足情報              |

### 14.3 metadata JSONB

`ActivityLog.metadata` はJSONBとする。

操作種別ごとに詳細内容が異なるため、固定カラム化しない。

ただし、以下は保存しない。

* パスワード
* セッションID
* 秘密情報
* 生画像
* 不要な個人情報

### 14.4 Action Values

MVPでは以下を想定する。

```txt
answer.created
answer.updated
answer.deleted
answer_slot.status_changed
answer_slot.assigned
answer_slot.unassigned
metadata_candidate.adopted
metadata_candidate.ignored
agreement.created
agreement.deleted
submission.image_purged
submission.removed
user.created
user.updated
user.role_changed
user.disabled
point_transaction.created
abuse_report.created
abuse_report.reviewed
abuse_report.resolved
abuse_report.rejected
```

### 14.5 Metadata Examples

回答作成時の例。

```json
{
  "submission_id": 1,
  "answer_slot_id": 2,
  "answer_id": 10,
  "answer_category_key": "avatar",
  "target_label": "左の人物"
}
```

状態変更時の例。

```json
{
  "submission_id": 1,
  "answer_slot_id": 2,
  "answer_category_key": "world",
  "from_status": "queued",
  "to_status": "answered"
}
```

画像削除時の例。

```json
{
  "submission_id": 1,
  "reason": "expired",
  "triggered_by": "PurgeCompletedSubmissionImagesJob"
}
```

### 14.6 Indexes

```txt
index activity_logs.actor_id
index activity_logs.subject_type + subject_id
index activity_logs.action
index activity_logs.created_at
```

### 14.7 Associations

```rb
class ActivityLog < ApplicationRecord
  belongs_to :actor,
    class_name: "User",
    optional: true

  belongs_to :subject,
    polymorphic: true,
    optional: true

  has_many :point_transactions,
    dependent: :nullify
end
```

## 15. PointTransaction

`PointTransaction` は、ポイントの増減履歴を表す。

MVPでは、ポイント付与の根拠対象を専用の外部キー、STI、polymorphic associationでは表現しない。

理由は、ポイント付与理由ごとに根拠対象が異なり、MVP段階で構造を固定しすぎると実装が重くなるためである。

ポイント付与の根拠は `metadata` JSONB に保存する。

### 15.1 Columns

```txt
point_transactions
- id
- user_id
- activity_log_id
- points
- reason
- metadata
- created_at
- updated_at
```

### 15.2 Column Details

| column            |    type |  null | description       |
| ----------------- | ------: | ----: | ----------------- |
| `user_id`         |  bigint | false | ポイント付与または減算対象User |
| `activity_log_id` |  bigint |  true | 根拠となるActivityLog  |
| `points`          | integer | false | 増減量。付与は正、減算は負     |
| `reason`          |  string | false | ポイント増減理由          |
| `metadata`        |   jsonb | false | ポイント根拠の補足情報       |

### 15.3 Reason Values

MVPでは以下を使う。

```txt
answer_created
metadata_candidate_adopted
answer_slot_marked_unknown
answer_slot_marked_skipped
answer_agreed
metadata_candidate_answer_agreed
answer_slot_unknown_agreed
answer_slot_skipped_agreed
manual_adjustment
reversal
```

### 15.4 Point Rules

| reason                             |    points |
| ---------------------------------- | --------: |
| `answer_created`                   |       +10 |
| `metadata_candidate_adopted`       |        +4 |
| `answer_slot_marked_unknown`       |        +2 |
| `answer_slot_marked_skipped`       |        +2 |
| `answer_agreed`                    |        +5 |
| `metadata_candidate_answer_agreed` |        +2 |
| `answer_slot_unknown_agreed`       |        +1 |
| `answer_slot_skipped_agreed`       |        +1 |
| `manual_adjustment`                |        任意 |
| `reversal`                         | 取り消し量に応じる |

Administratorが回答作業を行った場合、`ActivityLog` には記録するが、原則として `PointTransaction` は作成しない。

### 15.5 metadata JSONB

`PointTransaction.metadata` には、ポイント付与の根拠を追跡するための情報を保存する。

通常回答の例。

```json
{
  "answer_id": 123,
  "answer_slot_id": 45,
  "submission_id": 9,
  "answer_category_key": "avatar"
}
```

メタデータ候補採用の例。

```json
{
  "answer_id": 124,
  "metadata_candidate_id": 88,
  "answer_slot_id": 45,
  "submission_id": 9,
  "answer_category_key": "world"
}
```

同意の例。

```json
{
  "agreement_id": 55,
  "subject_type": "Answer",
  "subject_id": 123,
  "kind": "answer",
  "submission_id": 9
}
```

状態変更の例。

```json
{
  "answer_slot_id": 45,
  "submission_id": 9,
  "answer_category_key": "outfit",
  "to_status": "skipped"
}
```

手動調整の例。

```json
{
  "adjusted_by_id": 1,
  "comment": "誤付与の調整"
}
```

### 15.6 Duplicate Prevention

MVPでは、重複付与防止は `PointAwarder` サービス内で行う。

同じ `user_id`、`reason`、対象IDを持つ `PointTransaction` がすでに存在する場合、新しい `PointTransaction` は作成しない。

重複判定の目安は以下である。

| reason                             | duplicate key                                |
| ---------------------------------- | -------------------------------------------- |
| `answer_created`                   | `user_id + reason + metadata.answer_id`      |
| `metadata_candidate_adopted`       | `user_id + reason + metadata.answer_id`      |
| `answer_slot_marked_unknown`       | `user_id + reason + metadata.answer_slot_id` |
| `answer_slot_marked_skipped`       | `user_id + reason + metadata.answer_slot_id` |
| `answer_agreed`                    | `user_id + reason + metadata.agreement_id`   |
| `metadata_candidate_answer_agreed` | `user_id + reason + metadata.agreement_id`   |
| `answer_slot_unknown_agreed`       | `user_id + reason + metadata.agreement_id`   |
| `answer_slot_skipped_agreed`       | `user_id + reason + metadata.agreement_id`   |
| `manual_adjustment`                | 重複防止対象外                                      |
| `reversal`                         | 取り消し対象に応じてアプリケーション側で制御                       |

MVPではJSONB上のユニーク制約は作らない。

将来的にポイントの厳密性が必要になった場合は、以下を検討する。

* `idempotency_key` の追加
* `pointable_type` / `pointable_id` の追加
* STIによる `AnswerPoint` / `AnswerSlotPoint` / `AgreementPoint` への分割
* DB式indexによるJSONBキーへの一意制約

### 15.7 Indexes

```txt
index point_transactions.user_id
index point_transactions.activity_log_id
index point_transactions.reason
index point_transactions.created_at
```

必要に応じてJSONB検索用のGIN indexを追加してよい。

```txt
optional index point_transactions.metadata using gin
```

ただし、MVPでは必須ではない。

### 15.8 Associations

```rb
class PointTransaction < ApplicationRecord
  belongs_to :user
  belongs_to :activity_log, optional: true

  validates :points, presence: true
  validates :reason, presence: true
  validates :metadata, presence: true
end
```

## 16. Agreement

`Agreement` は、他の `model` ロールユーザーが既存の回答または状態判断に同意したことを表す。

### 16.1 Columns

```txt
agreements
- id
- user_id
- subject_type
- subject_id
- kind
- created_at
- updated_at
```

### 16.2 Column Details

| column         |    type |  null | description |
| -------------- | ------: | ----: | ----------- |
| `user_id`      |  bigint | false | 同意したUser    |
| `subject_type` |  string | false | 同意対象モデル名    |
| `subject_id`   |  bigint | false | 同意対象ID      |
| `kind`         | integer | false | 同意種別        |

### 16.3 No point_transaction_id Column

MVPでは、`agreements.point_transaction_id` は持たない。

同意によって発生したポイント履歴は、`point_transactions.metadata.agreement_id` または対応する `activity_log_id` から追跡する。

### 16.4 Kind Enum

```rb
enum :kind, {
  answer: 0,
  metadata_candidate_answer: 1,
  unknown: 2,
  skipped: 3
}
```

### 16.5 Agreement Targets

| kind                        | subject_type | description     |
| --------------------------- | ------------ | --------------- |
| `answer`                    | `Answer`     | 通常回答への同意        |
| `metadata_candidate_answer` | `Answer`     | メタデータ候補採用回答への同意 |
| `unknown`                   | `AnswerSlot` | 判定不能判断への同意      |
| `skipped`                   | `AnswerSlot` | 対象外判断への同意       |

`queued` や `processing` への同意は作らない。

### 16.6 Constraints

同じユーザーは、同じ対象に同じ種別で1回だけ同意できる。

自分自身の回答や状態変更には同意できない。

自分自身への同意禁止はDB制約ではなく、モデルバリデーションまたはサービス層で制御する。

### 16.7 Indexes

```txt
unique index agreements.user_id + subject_type + subject_id + kind
index agreements.subject_type + subject_id
index agreements.kind
```

### 16.8 Associations

```rb
class Agreement < ApplicationRecord
  belongs_to :user
  belongs_to :subject, polymorphic: true

  enum :kind, {
    answer: 0,
    metadata_candidate_answer: 1,
    unknown: 2,
    skipped: 3
  }

  validates :kind, presence: true
  validates :user_id, uniqueness: {
    scope: %i[subject_type subject_id kind]
  }
end
```

## 17. AbuseReport

`AbuseReport` は、公開案件ページから送信される通報または削除依頼を表す。

MVPから作成する。

### 17.1 Columns

```txt
abuse_reports
- id
- submission_id
- reason
- body
- contact
- status
- reviewed_by_id
- reviewed_at
- created_at
- updated_at
```

### 17.2 Column Details

| column           |     type |  null | description    |
| ---------------- | -------: | ----: | -------------- |
| `submission_id`  |   bigint | false | 通報対象Submission |
| `reason`         |  integer | false | 通報理由           |
| `body`           |     text |  true | 補足説明           |
| `contact`        |   string |  true | 任意の連絡先         |
| `status`         |  integer | false | 対応状態           |
| `reviewed_by_id` |   bigint |  true | 確認したUser       |
| `reviewed_at`    | datetime |  true | 確認日時           |

### 17.3 Reason Enum

```rb
enum :reason, {
  nsfw: 0,
  abuse: 1,
  privacy: 2,
  spam: 3,
  unrelated: 4,
  other: 5
}, prefix: true
```

### 17.4 Status Enum

```rb
enum :status, {
  open: 0,
  reviewing: 1,
  resolved: 2,
  rejected: 3
}
```

### 17.5 Public Submission

通報はログイン不要で送信できる。

通報者を `User` として管理しない。

`contact` は任意とし、公開画面や通常のModel向け画面には不用意に表示しない。

### 17.6 Indexes

```txt
index abuse_reports.submission_id
index abuse_reports.reason
index abuse_reports.status
index abuse_reports.reviewed_by_id
index abuse_reports.created_at
```

### 17.7 Associations

```rb
class AbuseReport < ApplicationRecord
  belongs_to :submission
  belongs_to :reviewed_by,
    class_name: "User",
    optional: true

  enum :reason, {
    nsfw: 0,
    abuse: 1,
    privacy: 2,
    spam: 3,
    unrelated: 4,
    other: 5
  }, prefix: true

  enum :status, {
    open: 0,
    reviewing: 1,
    resolved: 2,
    rejected: 3
  }
end
```

## 18. JSONB Usage Policy

この設計では、JSONBを限定的に使う。

### 18.1 Use JSONB For

```txt
submission_metadata.raw_metadata
activity_logs.metadata
point_transactions.metadata
```

### 18.2 Do Not Use JSONB For

```txt
users.role
submissions.uuid
submissions.removed_reason
submissions.image_purge_reason
answer_categories.key
answer_slots.status
answers.name
answers.metadata_candidate_id
metadata_candidates.name
agreements.kind
abuse_reports.status
```

### 18.3 Rationale

JSONBは、以下に向いている。

* 補足情報
* ログ詳細
* 外部ツールの生データ
* 項目が固定しづらいデータ
* 検索頻度が低いデータ
* 後から見返せればよいデータ

一方で、アプリケーションの主要概念、検索・絞り込みに頻繁に使う値、外部キー制約を張りたい値、enumとして扱いたい値は、通常カラムとして定義する。

## 19. Rate Limiting Data

MVPでは、投稿時のIPアドレスとUser-Agentを `submissions` に長期保存しない。

レート制限はRack::Attackなどで行う。

必要に応じて、RedisやRails cacheなどの短期ストアでIPアドレスを扱う。

将来的に荒らし調査のためDB保存が必要になった場合は、以下の追加を検討する。

```txt
submissions.submitter_ip_hash
submissions.submitter_user_agent_hash
```

ただし、MVPでは採用しない。

## 20. Active Storage

画像はActive Storageで管理する。

`Submission` は1枚の画像を持つ。

```rb
class Submission < ApplicationRecord
  has_one_attached :image
end
```

MVPでは、保存する画像は圧縮済み画像のみである。

圧縮前の元画像は一時ファイルとしてのみ扱い、処理完了後に即削除する。

Active Storage標準テーブルの詳細設計はRailsに従う。

## 21. Image Lifecycle

### 21.1 Submission Creation Order

MVPでは、`Submission` を作成してから圧縮済み画像をattachする。

```txt
画像投稿
↓
一時ファイル化
↓
画像検証
↓
JPEG / PNG 以外なら拒否
↓
Submission作成
↓
AnswerSlot作成
↓
圧縮前画像からメタデータ抽出
↓
SubmissionMetadata作成
↓
MetadataCandidate作成
↓
画像圧縮
↓
圧縮済み画像をSubmissionにattach
↓
元画像の一時ファイルを削除
↓
/cases/:uuid へリダイレクト
```

画像attachやメタデータ処理に失敗した場合は、公開可能な中途半端な案件を残さない。

MVPでは、作成済み `Submission` を削除するか、公開されない失敗状態として処理する。

### 21.2 Purge Condition

画像削除ジョブは、以下を満たす `Submission` を対象にする。

```txt
completed_at <= 1.week.ago
image_purged_at IS NULL
image attached
removed_at IS NULL
```

削除後、以下を設定する。

```txt
image_purged_at
image_purge_reason = expired
```

可能であれば `ActivityLog` も作成する。

### 21.3 Manual Purge

ModelまたはAdministratorは、不適切画像を手動削除できる。

手動削除では以下を設定する。

```txt
image_purged_at
image_purge_reason
image_purged_by_id
```

さらに、必要に応じて案件自体を削除済み扱いにする。

```txt
removed_at
removed_reason
removed_by_id
```

## 22. Scopes and Query Helpers

### 22.1 Submission Scopes

`Submission.status` は持たないため、一覧や絞り込みは `AnswerSlot` を使う。

実装例は以下である。

```rb
class Submission < ApplicationRecord
  scope :not_removed, -> { where(removed_at: nil) }
  scope :not_image_purged, -> { where(image_purged_at: nil) }
  scope :completed, -> { where.not(completed_at: nil) }
  scope :purge_due, -> {
    where.not(completed_at: nil)
      .where(image_purged_at: nil)
      .where(removed_at: nil)
      .where(completed_at: ..1.week.ago)
  }

  scope :with_slot_status, ->(status) {
    joins(:answer_slots).where(answer_slots: { status: AnswerSlot.statuses.fetch(status.to_s) }).distinct
  }
end
```

### 22.2 Answer Scopes

```rb
class Answer < ApplicationRecord
  scope :manual, -> { where(metadata_candidate_id: nil) }
  scope :adopted_from_metadata, -> { where.not(metadata_candidate_id: nil) }
end
```

### 22.3 PointTransaction Queries

JSONBの中身を検索する場合は、PostgreSQLのJSONB containmentを使う。

```rb
PointTransaction.where(
  "metadata @> ?",
  { answer_id: 123 }.to_json
)
```

MVPでは、この検索は主に `PointAwarder` の重複付与防止や管理画面での確認に使う。

## 23. Deletion and Dependency Policy

### 23.1 Physical Deletion

MVPでは、以下の物理削除は慎重に扱う。

* `User`
* `Submission`
* `AnswerCategory`
* `PointTransaction`
* `ActivityLog`

特に、`User` は停止を基本とし、物理削除しない。

`Submission` は不適切案件でも物理削除せず、`removed_at` を設定する。

### 23.2 Dependent Policy Summary

| model                               | dependent policy          |
| ----------------------------------- | ------------------------- |
| `User -> answers`                   | `restrict_with_exception` |
| `User -> point_transactions`        | `restrict_with_exception` |
| `User -> agreements`                | `restrict_with_exception` |
| `User -> activity_logs`             | `nullify`                 |
| `Submission -> submission_metadata` | `destroy`                 |
| `Submission -> answer_slots`        | `destroy`                 |
| `Submission -> abuse_reports`       | `destroy`                 |
| `AnswerSlot -> answers`             | `destroy`                 |
| `AnswerSlot -> metadata_candidates` | `destroy`                 |
| `Answer -> agreements`              | `destroy`                 |
| `ActivityLog -> point_transactions` | `nullify`                 |

`Submission` の物理削除は通常運用では行わないため、`destroy` は開発・管理者限定操作時の整合性維持を意図する。

## 24. MVP Migrations Overview

MVPでは、概ね以下の順にmigrationを作成する。

```txt
1. users
2. submissions
3. submission_metadata
4. answer_categories
5. answer_category_names
6. answer_slots
7. metadata_candidates
8. answers
9. activity_logs
10. point_transactions
11. agreements
12. abuse_reports
13. Active Storage install migrations
```

Active StorageのmigrationはRails標準に従う。

## 25. Future Considerations

MVPでは採用しないが、将来的に必要になった場合は以下を検討する。

* `answers.visible`
* `answers.primary`
* `answers.review_status`
* `answers.superseded_at`
* `answers.internal_note`
* `answers.public_note`
* `submissions.submitter_ip_hash`
* `submissions.submitter_user_agent_hash`
* `point_transactions.idempotency_key`
* `point_transactions.pointable_type` / `pointable_id`
* `AnswerPoint` / `AnswerSlotPoint` / `AgreementPoint` へのSTI分割
* `Submission.status` キャッシュカラム
* `upload_status` または `image_processing_status`
* 投稿者アカウント
* クリエイター本人アカウント

MVPでは、実装を小さく保ち、必要になった時点で追加する。
