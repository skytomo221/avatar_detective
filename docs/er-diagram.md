# ER Diagram

## 1. 目的

このドキュメントは、`avatar_detective` のMVPで利用する主要テーブルと関連を、ER図として整理するためのドキュメントである。

詳細なカラム定義や設計理由は `docs/data-model.md` と各ADRで扱う。このドキュメントでは、実装時にモデル間の関連を把握しやすくすることを優先する。

## 2. 前提

`avatar_detective` では、ユーザー向けには投稿された画像を「案件 / Case」と呼ぶ。

内部実装では、案件を `Submission` として管理する。

回答者はユーザー向けには「探偵モデル」と呼ぶが、内部実装では `users.role = model` の `User` として扱う。

`Model` というRailsクラスやテーブルは作らない。

画像はRailsのActive Storageで管理する。ER図上では `submissions` が1枚の画像を持つものとして扱い、Active Storage内部テーブルは原則として省略する。

## 3. 全体ER図

```mermaid
erDiagram
  users ||--o{ answer_slots : assigned_to
  users ||--o{ answers : answered_by
  users ||--o{ activity_logs : actor
  users ||--o{ point_transactions : earns
  users ||--o{ agreements : agrees
  users ||--o{ submissions : image_purged_by
  users ||--o{ submissions : removed_by

  submissions ||--|| submission_metadata : has_one
  submissions ||--o{ answer_slots : has_many

  answer_categories ||--o{ answer_category_names : has_many
  answer_categories ||--o{ answer_slots : has_many

  answer_slots ||--o{ answers : has_many
  answer_slots ||--o{ metadata_candidates : has_many
  answer_slots ||--o{ agreements : subject_when_status_judgment

  answers ||--o{ agreements : subject_when_answer

  activity_logs ||--o{ point_transactions : supports
  point_transactions ||--o| agreements : supports

  users {
    bigint id PK
    string login_id UK
    string display_name
    string password_digest
    integer role
    integer points
    datetime disabled_at
    datetime created_at
    datetime updated_at
  }

  submissions {
    bigint id PK
    uuid uuid UK
    integer status
    datetime submitted_at
    datetime processing_started_at
    datetime completed_at
    datetime image_purged_at
    string image_purge_reason
    bigint image_purged_by_id FK
    datetime removed_at
    string removed_reason
    bigint removed_by_id FK
    text note
    datetime created_at
    datetime updated_at
  }

  submission_metadata {
    bigint id PK
    bigint submission_id FK
    string extractor_name
    string extractor_version
    jsonb raw_metadata
    boolean has_vrchat_metadata
    string vrchat_author_name
    string vrchat_author_id
    string vrchat_world_name
    string vrchat_world_id
    datetime captured_at
    datetime extracted_at
    datetime created_at
    datetime updated_at
  }

  answer_categories {
    bigint id PK
    string key UK
    string icon
    integer position
    boolean active
    datetime created_at
    datetime updated_at
  }

  answer_category_names {
    bigint id PK
    bigint answer_category_id FK
    string lang
    string name
    datetime created_at
    datetime updated_at
  }

  answer_slots {
    bigint id PK
    bigint submission_id FK
    bigint answer_category_id FK
    integer status
    bigint assigned_to_id FK
    datetime processing_started_at
    datetime answered_at
    text note
    datetime created_at
    datetime updated_at
  }

  answers {
    bigint id PK
    bigint answer_slot_id FK
    bigint answered_by_id FK
    string name
    string url
    text note
    integer confidence
    integer position
    string target_label
    datetime created_at
    datetime updated_at
  }

  metadata_candidates {
    bigint id PK
    bigint answer_slot_id FK
    integer source
    string name
    string url
    string external_id
    integer confidence
    string raw_key
    text raw_value
    text note
    datetime created_at
    datetime updated_at
  }

  activity_logs {
    bigint id PK
    bigint actor_id FK
    string subject_type
    bigint subject_id
    string action
    jsonb metadata
    datetime created_at
    datetime updated_at
  }

  point_transactions {
    bigint id PK
    bigint user_id FK
    bigint activity_log_id FK
    integer points
    string reason
    jsonb metadata
    datetime created_at
    datetime updated_at
  }

  agreements {
    bigint id PK
    bigint user_id FK
    string subject_type
    bigint subject_id
    integer kind
    bigint point_transaction_id FK
    datetime created_at
    datetime updated_at
  }
```

## 4. 中心となる関連

### 4.1 Submission と AnswerSlot

`submissions` は案件全体を表す。

`answer_slots` は、1つの案件における1つの回答カテゴリの判定枠を表す。

```txt
Submission
  └─ AnswerSlot
       └─ AnswerCategory
```

1つの `Submission` には、初期カテゴリ分の `AnswerSlot` を作成する。

MVPの初期カテゴリは以下である。

```txt
avatar
subject
photographer
world
outfit
```

表示名は `answer_category_names` で管理する。

例:

```txt
avatar / ja -> アバター
subject / ja -> 被写体
photographer / ja -> 撮影者
world / ja -> ワールド
outfit / ja -> 衣装
```

### 4.2 AnswerSlot と Answer

`answers` は、人間の回答者が作成した最終回答である。

1つの `AnswerSlot` は、複数の `Answer` を持てる。

理由は、1枚のスクリーンショットに複数のアバター、複数の被写体、複数の衣装やアクセサリが含まれる場合があるためである。

```txt
Submission A / avatar
  - 左の人物 / Avatar A
  - 右の人物 / Avatar B

Submission A / outfit
  - 上着 / Outfit A
  - 靴 / Shoes B
  - アクセサリ / Accessory C
```

`answers.answered_by_id` は、回答を作成した `users.id` を参照する。

Administratorが回答を作成した場合も `answers.answered_by_id` は保存する。ただし、Administratorには原則としてポイントを付与しない。

### 4.3 SubmissionMetadata と MetadataCandidate

`submission_metadata` は、圧縮前画像から抽出したメタデータを保存する。

`metadata_candidates` は、メタデータから作成した回答候補を保存する。

`SubmissionMetadata` は `Submission` に1対1で紐づく。

`MetadataCandidate` は `AnswerSlot` に紐づく。

```txt
Submission
  ├─ SubmissionMetadata
  └─ AnswerSlot
       └─ MetadataCandidate
```

メタデータ候補は最終回答ではない。

`MetadataCandidate` が存在しても、自動的に `Answer` は作成しない。

`MetadataCandidate` が存在しても、自動的に `AnswerSlot.status` を `answered` にはしない。

ModelまたはAdministratorが候補を確認し、採用した場合だけ `Answer` を作成する。

MVPでは、メタデータ候補は主に以下のカテゴリに作成する。

```txt
photographer
world
```

## 5. ポイント・活動ログ・同意

ポイント、活動ログ、同意は分けて管理する。

```txt
ActivityLog       = 誰が、何に、何をしたか
PointTransaction  = 誰に、何点が、なぜ付いたか
Agreement         = 誰が、どの既存判断に同意したか
```

### 5.1 ActivityLog

`activity_logs` は主要操作の履歴を保存する。

操作対象は `subject_type` / `subject_id` によるpolymorphic関連で表す。

対象になりうる主なモデルは以下である。

```txt
Submission
AnswerSlot
Answer
MetadataCandidate
Agreement
User
PointTransaction
```

`activity_logs.metadata` は `jsonb` とし、操作に必要な補足情報を保存する。

例:

```json
{
  "submission_id": 1,
  "answer_slot_id": 2,
  "answer_id": 10,
  "answer_category_key": "avatar",
  "target_label": "左の人物"
}
```

### 5.2 PointTransaction

`point_transactions` はポイント増減の正とする。

`users.points` は現在ポイントのキャッシュである。

`point_transactions.activity_log_id` は任意である。

理由は、通常の回答作成のように活動ログを根拠にするポイントもあれば、Administratorによる手動調整のように通常活動とは異なるポイント増減もありうるためである。

`point_transactions.metadata` は `jsonb` とし、ポイント対象のIDや補足情報を保存する。

例:

```json
{
  "answer_id": 123,
  "answer_slot_id": 45,
  "submission_id": 9
}
```

MVPのポイント理由は以下を想定する。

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

MVPの基本ポイントは以下である。

```txt
Answer作成: +10
メタデータ候補を採用して回答: +4
AnswerSlotを判定不能にする: +2
AnswerSlotを対象外にする: +2
```

同意ポイントは、元の操作ポイントの半分とする。

```txt
Answer作成への同意: +5
メタデータ候補採用回答への同意: +2
判定不能への同意: +1
対象外への同意: +1
```

### 5.3 Agreement

`agreements` は、既存回答または既存状態判断への同意を保存する。

同意対象は `subject_type` / `subject_id` によるpolymorphic関連で表す。

MVPで同意対象にするモデルは以下である。

```txt
Answer
AnswerSlot
```

`Agreement.subject = Answer` の場合は、回答への同意である。

`Agreement.subject = AnswerSlot` の場合は、`unknown` または `skipped` の状態判断への同意である。

`queued` や `processing` は作業途中の状態であり、同意対象にしない。

同じユーザーが同じ対象に同じ種類の同意を複数回作成できないようにする。

```txt
unique: user_id + subject_type + subject_id + kind
```

自分自身の回答や状態判断には同意できない。

## 6. Polymorphic関連の扱い

MermaidのER図ではpolymorphic関連を厳密には表現しづらいため、以下の関連はカラムとして表現する。

```txt
activity_logs.subject_type / subject_id
agreements.subject_type / subject_id
```

概念的には以下である。

```mermaid
flowchart TD
  ActivityLog[activity_logs]
  Agreement[agreements]

  Submission[submissions]
  AnswerSlot[answer_slots]
  Answer[answers]
  MetadataCandidate[metadata_candidates]
  User[users]
  PointTransaction[point_transactions]

  ActivityLog -->|subject polymorphic| Submission
  ActivityLog -->|subject polymorphic| AnswerSlot
  ActivityLog -->|subject polymorphic| Answer
  ActivityLog -->|subject polymorphic| MetadataCandidate
  ActivityLog -->|subject polymorphic| User
  ActivityLog -->|subject polymorphic| PointTransaction

  Agreement -->|subject polymorphic| Answer
  Agreement -->|subject polymorphic| AnswerSlot
```

## 7. Active Storageの扱い

投稿画像はActive Storageで管理する。

`Submission` は1枚の圧縮済み画像を持つ。

```rb
class Submission < ApplicationRecord
  has_one_attached :image
end
```

Active Storageの内部テーブルはRails標準のため、このER図では省略する。

概念的には以下である。

```txt
Submission
  └─ image attachment
       └─ blob
```

圧縮前の元画像は永続保存しない。

永続保存するのは圧縮済み画像のみである。

画像削除後も、`Submission`、`AnswerSlot`、`Answer`、`SubmissionMetadata`、`MetadataCandidate`、`ActivityLog`、`PointTransaction`、`Agreement` は内部的に残してよい。

## 8. 削除・非公開化の考え方

### 8.1 画像削除

画像削除は、Active Storage上の画像ファイルを削除する操作である。

`submissions.image_purged_at` に削除時刻を保存する。

`submissions.image_purge_reason` には削除理由を保存する。

MVPの削除理由は以下である。

```txt
expired
nsfw
abuse
privacy
manual
```

`submissions.image_purged_by_id` は、手動削除したUserを表す。

期限切れ削除のように人間の操作主体が存在しない場合は `NULL` でよい。

### 8.2 案件の削除済み扱い

不適切案件は物理削除ではなく、削除済み扱いにする。

`submissions.removed_at` に削除済み化した時刻を保存する。

`submissions.removed_reason` に理由を保存する。

`submissions.removed_by_id` は、削除済み化したUserを表す。

ModelまたはAdministratorは、不適切案件を削除済み扱いにできる。

削除済み扱いにした場合は、必要に応じて画像も削除し、`ActivityLog` に記録する。

## 9. 主要な一意制約・インデックス

MVPでは、最低限以下の制約とインデックスを置く。

```txt
users.login_id
  unique

submissions.uuid
  unique

answer_categories.key
  unique

answer_category_names.answer_category_id + answer_category_names.lang
  unique

answer_slots.submission_id + answer_slots.answer_category_id
  unique

agreements.user_id + agreements.subject_type + agreements.subject_id + agreements.kind
  unique
```

検索・絞り込み用に、以下のインデックスを検討する。

```txt
submissions.status
submissions.completed_at
submissions.image_purged_at
submissions.removed_at

submission_metadata.vrchat_author_id
submission_metadata.vrchat_world_id

answer_slots.status
answer_slots.assigned_to_id
answer_slots.answer_category_id

answers.answered_by_id
metadata_candidates.source
metadata_candidates.external_id

activity_logs.actor_id
activity_logs.subject_type + activity_logs.subject_id
activity_logs.action

point_transactions.user_id
point_transactions.activity_log_id
point_transactions.reason

agreements.user_id
agreements.subject_type + agreements.subject_id
```

## 10. モデル関連の概念コード

### 10.1 User

```rb
class User < ApplicationRecord
  has_secure_password

  enum :role, {
    model: 0,
    administrator: 1
  }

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
end
```

### 10.2 Submission

```rb
class Submission < ApplicationRecord
  has_one_attached :image

  belongs_to :image_purged_by,
    class_name: "User",
    optional: true

  belongs_to :removed_by,
    class_name: "User",
    optional: true

  has_one :submission_metadata,
    dependent: :destroy

  has_many :answer_slots,
    dependent: :destroy

  has_many :answers,
    through: :answer_slots

  enum :status, {
    queued: 0,
    processing: 1,
    unknown: 2,
    answered: 3,
    skipped: 4
  }
end
```

### 10.3 AnswerCategory

```rb
class AnswerCategory < ApplicationRecord
  has_many :names,
    class_name: "AnswerCategoryName",
    dependent: :destroy

  has_many :answer_slots,
    dependent: :restrict_with_exception
end
```

```rb
class AnswerCategoryName < ApplicationRecord
  belongs_to :answer_category

  validates :lang, presence: true
  validates :name, presence: true
  validates :lang, uniqueness: { scope: :answer_category_id }
end
```

### 10.4 AnswerSlot

```rb
class AnswerSlot < ApplicationRecord
  belongs_to :submission
  belongs_to :answer_category

  belongs_to :assigned_to,
    class_name: "User",
    optional: true

  has_many :answers,
    dependent: :destroy

  has_many :metadata_candidates,
    dependent: :destroy

  has_many :agreements,
    as: :subject,
    dependent: :destroy

  enum :status, {
    queued: 0,
    processing: 1,
    unknown: 2,
    answered: 3,
    skipped: 4
  }
end
```

### 10.5 Answer

```rb
class Answer < ApplicationRecord
  belongs_to :answer_slot

  belongs_to :answered_by,
    class_name: "User"

  has_many :agreements,
    as: :subject,
    dependent: :destroy
end
```

### 10.6 MetadataCandidate

```rb
class MetadataCandidate < ApplicationRecord
  belongs_to :answer_slot

  enum :source, {
    vrchat_metadata: 0,
    filename: 1,
    manual: 2,
    other: 3
  }
end
```

### 10.7 ActivityLog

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

### 10.8 PointTransaction

```rb
class PointTransaction < ApplicationRecord
  belongs_to :user
  belongs_to :activity_log, optional: true
end
```

### 10.9 Agreement

```rb
class Agreement < ApplicationRecord
  belongs_to :user
  belongs_to :subject, polymorphic: true
  belongs_to :point_transaction, optional: true

  enum :kind, {
    answer: 0,
    metadata_candidate_answer: 1,
    unknown: 2,
    skipped: 3
  }

  validates :user_id,
    uniqueness: { scope: %i[subject_type subject_id kind] }
end
```

## 11. ER図上で意図的に省略しているもの

以下は、MVPで必要になる可能性はあるが、このER図では主図から省略する。

### Active Storage内部テーブル

Rails標準のため、省略する。

```txt
active_storage_blobs
active_storage_attachments
active_storage_variant_records
```

### AbuseReport

通報フォームをDB保存する場合は、別途 `abuse_reports` を追加してよい。

MVP初期では、通報内容を通知やメールに送るだけでもよいため、必須テーブルとしては扱わない。

作る場合の概念は以下である。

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

### 将来のレビュー・公開制御カラム

MVPでは、ModelまたはAdministratorが作成した `Answer` は原則として公開可能な回答として扱う。

将来的に回答レビューや競合整理が必要になった場合は、以下を検討する。

```txt
answers.visible
answers.primary
answers.review_status
answers.superseded_at
answers.reviewed_by_id
answers.reviewed_at
```

ただし、MVPでは公開前承認フローを作らないため、主ER図には含めない。
