# ADR-0008: Model Points and Activity Logs

## Status

Accepted

## Context

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、人間が画像を確認して推定結果を回答するRailsアプリケーションである。

このサービスでは、画像内容の判定をAI・機械学習モデルではなく、人間の `model` ロールユーザーが行う。

`model` ロールユーザーは、案件詳細を確認し、回答カテゴリごとの `AnswerSlot` に対して `Answer` を作成する。

また、必要に応じて `AnswerSlot.status` を変更し、メタデータ候補を採用、修正、無視する。

回答作業は人間の知識と時間に依存する。

そのため、`model` ロールユーザーが回答したくなる動機づけが必要である。

MVPでは、金銭報酬ではなく、サービス内のポイントを付与することで、回答への軽いインセンティブを作る。

また、ポイント付与や管理操作の根拠を追跡するため、操作履歴を活動ログとして保存する必要がある。

活動ログは、回答作成、回答編集、回答削除、回答枠の状態変更、メタデータ候補の採用、候補への同意、案件割り当て、画像削除、管理者操作などを記録する。

さらに、他の `model` ロールユーザーが既存の回答や状態判断に同意できるようにする。

同意は、回答品質の補助的な確認として扱い、同意した `model` ロールユーザーにも元の操作ポイントの半分を付与する。

## Decision

`model` ロールユーザーの回答活動に対してポイントを付与する。

ポイントの現在値は `users.points` にキャッシュとして保存する。

ポイントの正確な増減履歴は `PointTransaction` として保存する。

ユーザーや管理者の主要操作は `ActivityLog` として保存する。

既存の回答または状態判断への同意は `Agreement` として保存する。

`ActivityLog` は、誰が、何に対して、どのような操作をしたかを記録する。

`PointTransaction` は、誰に、何点が、どの理由で付与または減算されたかを記録する。

`Agreement` は、誰が、どの既存判断に、どの種別で同意したかを記録する。

`PointTransaction` は、可能な場合は対応する `ActivityLog` に紐づける。

`Agreement` は、可能な場合は対応する `PointTransaction` に紐づける。

中心構造は以下とする。

```txt
User
  ├─ ActivityLog[]
  ├─ PointTransaction[]
  └─ Agreement[]

ActivityLog
  ├─ actor: User
  └─ subject: polymorphic

PointTransaction
  ├─ user: User
  └─ activity_log: ActivityLog

Agreement
  ├─ user: User
  ├─ subject: polymorphic
  └─ point_transaction: PointTransaction
```

活動ログ、ポイント履歴、同意は分ける。

理由は、すべての活動がポイント対象になるわけではなく、すべてのポイント増減が通常活動から発生するわけでもなく、同意は回答や状態変更とは別の確認行為であるためである。

たとえば、管理者による手動ポイント調整は `PointTransaction` になるが、通常の回答作成とは異なる扱いになる。

また、回答そのものを作成したユーザーと、既存回答に同意したユーザーは区別して記録する必要がある。

## Scope

このADRで決定する範囲は、`model` ロールユーザーへのポイント付与、活動ログの保存方針、既存判断への同意機能である。

具体的には以下を決定する。

- `users.points` をポイント現在値のキャッシュとして使う
- `PointTransaction` でポイント増減履歴を管理する
- `ActivityLog` で主要操作を記録する
- `Agreement` で既存回答・状態判断への同意を記録する
- 回答作成をポイント付与対象にする
- メタデータ候補採用回答を通常回答より低いポイント付与対象にする
- 判定不能や対象外への状態変更も軽いポイント付与対象にする
- 他のModelが同意した場合、元の操作ポイントの半分を付与する
- メタデータ候補採用を活動ログ対象にする
- 管理者操作も活動ログ対象にする

このADRでは、以下の詳細は決定しない。

- 管理画面の詳細UI
- ポイントランキング画面
- 回答品質レビュー
- 報酬交換機能
- 通知連携
- 不正検知の詳細
- ポイント付与単価の恒久的な値
- Agreementを公開画面に表示するかどうか

これらは必要に応じて別ADRまたは実装時の設定で扱う。

## User Points

`users.points` は、そのユーザーの現在ポイントを表すキャッシュ値である。

`users.points` は、ランキングや管理画面表示などで高速に参照するために使う。

ただし、ポイントの正確な履歴は `point_transactions` を正とする。

`users.points` は、`point_transactions.points` の合計と一致するように保つ。

不整合が起きた場合は、`point_transactions` から再集計して修正できるようにする。

`users` テーブルには以下のカラムを持たせる。

```txt
users
- points
```

`points` は整数とする。

初期値は `0` とする。

負の値は原則として避ける。

MVPでは、負数を許容せず、減算後の値が0未満にならないようにする。

## PointTransaction

`PointTransaction` は、ポイントの増減履歴を表す。

`point_transactions` テーブルは以下のカラムを持つ。

- `id`
- `user_id`
- `activity_log_id`
- `points`
- `reason`
- `metadata`
- `created_at`
- `updated_at`

`user_id` はポイント付与または減算の対象ユーザーを表す。

`activity_log_id` は、ポイント増減の根拠になった活動ログを表す。

`activity_log_id` は任意とする。

理由は、管理者による手動調整など、特定の活動ログに紐づかないポイント増減がありうるためである。

`points` は増減量を表す。

正の値は付与、負の値は減算である。

`reason` はポイント増減理由である。

`metadata` には、補足情報をJSONとして保存する。

PostgreSQLでは `jsonb` を使う。

## PointTransaction Reasons

MVPでは、`PointTransaction.reason` として以下を想定する。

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

### answer_created

`model` ロールユーザーが、メタデータ候補採用ではない通常の `Answer` を作成した場合に使う。

MVPでは `+10` とする。

### metadata_candidate_adopted

`MetadataCandidate` を採用して `Answer` を作成した場合に使う。

MVPでは `+4` とする。

### answer_slot_marked_unknown

`AnswerSlot.status` を `unknown` にした場合に使う。

MVPでは `+2` とする。

### answer_slot_marked_skipped

`AnswerSlot.status` を `skipped` にした場合に使う。

MVPでは `+2` とする。

### answer_agreed

他の `model` ロールユーザーが、通常の `Answer` に同意した場合に使う。

MVPでは `+5` とする。

### metadata_candidate_answer_agreed

他の `model` ロールユーザーが、メタデータ候補採用によって作られた `Answer` に同意した場合に使う。

MVPでは `+2` とする。

### answer_slot_unknown_agreed

他の `model` ロールユーザーが、`unknown` の判断に同意した場合に使う。

MVPでは `+1` とする。

### answer_slot_skipped_agreed

他の `model` ロールユーザーが、`skipped` の判断に同意した場合に使う。

MVPでは `+1` とする。

### manual_adjustment

Administratorが手動でポイントを調整した場合に使う。

### reversal

誤付与や不適切回答の取り消しで、ポイントを戻す場合に使う。

## MVP Point Rules

MVPでは、ポイントルールを複雑にしすぎない。

初期値は以下とする。

```txt
Answer作成: +10
メタデータ候補を採用して回答した場合: +4
AnswerSlotを判定不能にする: +2
AnswerSlotを対象外にする: +2
管理者による手動調整: 任意
```

メタデータ候補を採用して回答した場合は、通常の手動回答より低い `+4` とする。

理由は、メタデータ候補の採用は確認作業を伴うものの、完全な人力調査よりも負荷が低いためである。

ただし、候補を無批判に採用する動機を作らないように、メタデータ候補採用のポイントは通常回答より低くする。

判定不能と対象外は、どちらも確認作業を伴うため `+2` とする。

ただし、判定不能や対象外は通常回答より低いポイントにする。

理由は、安易な `unknown` や `skipped` によるポイント稼ぎを抑えるためである。

## Agreement Points

他の `model` ロールユーザーが、既存の回答または状態判断に同意できるようにする。

同意したユーザーには、元の操作に対応するポイントの半分を付与する。

同意ポイントは、元の回答者または元の判断者ではなく、同意した `model` ロールユーザーに付与する。

初期値は以下とする。

```txt
Answer作成への同意: +5
メタデータ候補採用回答への同意: +2
判定不能への同意: +1
対象外への同意: +1
```

半分にした結果が小数になる場合は、小数点以下を切り捨てる。

例:

```txt
+10 / 2 = +5
+4 / 2 = +2
+2 / 2 = +1
```

同意は、既存判断への軽い確認作業として扱う。

そのため、一次回答より低いポイントにする。

同じユーザーが同じ対象に複数回同意してポイントを得ることはできない。

自分自身の回答や状態変更に同意してポイントを得ることもできない。

Administratorは、必要に応じて不適切な同意を削除または無効化できる。

## Agreements

`Agreement` は、他の `model` ロールユーザーによる同意を表す。

同意対象は、`Answer` または `AnswerSlot` とする。

MVPでは polymorphic な `subject` として管理する。

`agreements` テーブルは以下のカラムを持つ。

- `id`
- `user_id`
- `subject_type`
- `subject_id`
- `kind`
- `point_transaction_id`
- `created_at`
- `updated_at`

`user_id` は同意した `model` ロールユーザーを表す。

`subject_type` と `subject_id` は同意対象を表す。

`kind` は同意種別を表す。

`point_transaction_id` は、同意によって発生したポイント履歴を表す。

`point_transaction_id` は任意とする。

理由は、同意が後から無効化された場合や、ポイント付与が失敗した場合に記録を残す余地を持たせるためである。

MVPでは、`kind` として以下を想定する。

```txt
answer
metadata_candidate_answer
unknown
skipped
```

同じユーザーは、同じ対象に対して1回だけ同意できる。

自分が作成した回答、または自分が行った状態変更には同意できない。

必要に応じて、DB制約として以下の一意制約を追加する。

```txt
user_id + subject_type + subject_id + kind
```

## Agreement Targets

同意対象は以下とする。

### Answerへの同意

`Answer` に対する同意である。

通常の手動回答か、メタデータ候補採用回答かによって、同意ポイントを変える。

回答がどの種類で作成されたかは、`Answer` の作成時に `ActivityLog` または `PointTransaction.reason` で判別する。

MVPでは、`Agreement.kind` を以下のいずれかにする。

```txt
answer
metadata_candidate_answer
```

### unknownへの同意

`AnswerSlot.status` が `unknown` である判断への同意である。

MVPでは、`Agreement.subject` は `AnswerSlot` とし、`Agreement.kind` は `unknown` とする。

### skippedへの同意

`AnswerSlot.status` が `skipped` である判断への同意である。

MVPでは、`Agreement.subject` は `AnswerSlot` とし、`Agreement.kind` は `skipped` とする。

### processingやqueuedへの同意は作らない

`queued` や `processing` は作業途中の状態であり、同意対象にしない。

理由は、同意ポイントは既存判断への確認作業に対して付与するためである。

## Point Award Constraints

ポイント付与は、同じ操作に対して重複して発生しないようにする。

たとえば、同じ `Answer` に対して `answer_created` のポイントを複数回付与しない。

同じ `Agreement` に対して、同意ポイントを複数回付与しない。

MVPでは、`PointTransaction.metadata` に対象IDを保存し、重複付与を避ける。

回答作成の例:

```json
{
  "answer_id": 123,
  "answer_slot_id": 45,
  "submission_id": 9
}
```

同意の例:

```json
{
  "agreement_id": 55,
  "subject_type": "Answer",
  "subject_id": 123,
  "kind": "answer"
}
```

実装上は、必要に応じてユニーク制約を追加してよい。

ただし、JSONBへのユニーク制約は実装が複雑になるため、MVPではアプリケーション側で重複を避ける。

将来的に必要であれば、`pointable_type` と `pointable_id` のようなpolymorphic参照を追加する。

## ActivityLog

`ActivityLog` は、主要操作の履歴を表す。

`activity_logs` テーブルは以下のカラムを持つ。

- `id`
- `actor_id`
- `subject_type`
- `subject_id`
- `action`
- `metadata`
- `created_at`
- `updated_at`

`actor_id` は操作した `User` を表す。

`subject_type` と `subject_id` は操作対象を表す。

操作対象は polymorphic とする。

理由は、`Answer`、`AnswerSlot`、`Agreement`、`Submission`、`MetadataCandidate`、`User` など、さまざまな対象を記録する必要があるためである。

`action` は操作種別を表す文字列である。

`metadata` は補足情報をJSONとして保存する。

PostgreSQLでは `jsonb` を使う。

## ActivityLog Actions

MVPでは、以下の `ActivityLog.action` を想定する。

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
submission.deleted
user.created
user.updated
user.role_changed
user.disabled
point_transaction.created
```

### answer.created

`Answer` が作成されたときに記録する。

### answer.updated

`Answer` が編集されたときに記録する。

### answer.deleted

`Answer` が削除されたときに記録する。

### answer_slot.status_changed

`AnswerSlot.status` が変更されたときに記録する。

### answer_slot.assigned

`AnswerSlot.assigned_to_id` が設定されたときに記録する。

### answer_slot.unassigned

`AnswerSlot.assigned_to_id` が解除されたときに記録する。

### metadata_candidate.adopted

`MetadataCandidate` が `Answer` に採用されたときに記録する。

### metadata_candidate.ignored

`MetadataCandidate` が無視されたときに記録する。

MVPでは、無視操作をUIとして作らない場合は記録しなくてもよい。

### agreement.created

`Agreement` が作成されたときに記録する。

### agreement.deleted

`Agreement` が削除または無効化されたときに記録する。

### submission.image_purged

投稿画像が手動または自動で削除されたときに記録する。

### submission.deleted

案件が削除されたときに記録する。

### user.created

AdministratorがUserを作成したときに記録する。

### user.updated

AdministratorがUserを編集したときに記録する。

### user.role_changed

AdministratorがUserのロールを変更したときに記録する。

### user.disabled

AdministratorがUserを停止したときに記録する。

### point_transaction.created

ポイント増減が作成されたときに記録する。

ポイント手動調整の場合に有用である。

## ActivityLog Metadata

`ActivityLog.metadata` には、操作の詳細を保存する。

状態変更時の例:

```json
{
  "submission_id": 1,
  "answer_slot_id": 2,
  "answer_category_id": 3,
  "from_status": "processing",
  "to_status": "answered"
}
```

回答作成時の例:

```json
{
  "submission_id": 1,
  "answer_slot_id": 2,
  "answer_id": 10,
  "answer_category_name": "アバター",
  "target_label": "左の人物"
}
```

メタデータ候補採用時の例:

```json
{
  "submission_id": 1,
  "answer_slot_id": 2,
  "metadata_candidate_id": 5,
  "answer_id": 10
}
```

同意時の例:

```json
{
  "submission_id": 1,
  "answer_slot_id": 2,
  "agreement_id": 20,
  "subject_type": "Answer",
  "subject_id": 10,
  "kind": "answer"
}
```

User管理時の例:

```json
{
  "user_id": 7,
  "changed_fields": ["role"],
  "from_role": "model",
  "to_role": "administrator"
}
```

`metadata` には、パスワード、セッション情報、秘密情報を保存しない。

## Models

モデル関連は以下とする。

```rb
class User < ApplicationRecord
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

  validates :action, presence: true
  validates :metadata, presence: true
end
```

```rb
class PointTransaction < ApplicationRecord
  belongs_to :user
  belongs_to :activity_log, optional: true

  validates :points, presence: true
  validates :reason, presence: true
  validates :metadata, presence: true
end
```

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

  validates :kind, presence: true
  validates :user_id, uniqueness: {
    scope: %i[subject_type subject_id kind]
  }
end
```

```rb
class Answer < ApplicationRecord
  has_many :agreements, as: :subject, dependent: :destroy
end
```

```rb
class AnswerSlot < ApplicationRecord
  has_many :agreements, as: :subject, dependent: :destroy
end
```

`ActivityLog.actor` は optional とする。

理由は、対象Userが削除または停止された後もログ自体を残せるようにするためである。

ただし、MVPではUser物理削除ではなく停止を基本にしたほうがよい。

## Migrations

`activity_logs` のmigration概念例は以下とする。

```rb
class CreateActivityLogs < ActiveRecord::Migration[8.0]
  def change
    create_table :activity_logs do |t|
      t.references :actor, foreign_key: { to_table: :users }
      t.references :subject, polymorphic: true
      t.string :action, null: false
      t.jsonb :metadata, null: false, default: {}

      t.timestamps
    end

    add_index :activity_logs, :action
    add_index :activity_logs, :created_at
  end
end
```

`point_transactions` のmigration概念例は以下とする。

```rb
class CreatePointTransactions < ActiveRecord::Migration[8.0]
  def change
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
  end
end
```

`agreements` のmigration概念例は以下とする。

```rb
class CreateAgreements < ActiveRecord::Migration[8.0]
  def change
    create_table :agreements do |t|
      t.references :user, null: false, foreign_key: true
      t.references :subject, polymorphic: true, null: false
      t.integer :kind, null: false
      t.references :point_transaction, foreign_key: true

      t.timestamps
    end

    add_index :agreements,
      %i[user_id subject_type subject_id kind],
      unique: true
  end
end
```

`users.points` のmigration概念例は以下とする。

```rb
class AddPointsToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :points, :integer, null: false, default: 0
    add_index :users, :points
  end
end
```

## Point Awarding Service

ポイント付与処理はControllerに直接書かない。

サービスオブジェクトに分離する。

サービス名は以下を想定する。

```txt
PointAwarder
```

概念例は以下とする。

```rb
class PointAwarder
  POINTS_BY_REASON = {
    answer_created: 10,
    metadata_candidate_adopted: 4,
    answer_slot_marked_unknown: 2,
    answer_slot_marked_skipped: 2,
    answer_agreed: 5,
    metadata_candidate_answer_agreed: 2,
    answer_slot_unknown_agreed: 1,
    answer_slot_skipped_agreed: 1
  }.freeze

  def initialize(user:, reason:, activity_log: nil, metadata: {})
    @user = user
    @reason = reason.to_sym
    @activity_log = activity_log
    @metadata = metadata
  end

  def call
    points = POINTS_BY_REASON.fetch(@reason)

    ApplicationRecord.transaction do
      transaction = @user.point_transactions.create!(
        activity_log: @activity_log,
        points: points,
        reason: @reason,
        metadata: @metadata
      )

      @user.increment!(:points, points)

      transaction
    end
  end
end
```

この実装例は方針を示すものであり、実際には重複付与防止、手動調整、減算処理を考慮する。

## Activity Logging Service

活動ログ作成処理もControllerに直接書かない。

サービスオブジェクトに分離する。

サービス名は以下を想定する。

```txt
ActivityLogger
```

概念例は以下とする。

```rb
class ActivityLogger
  def initialize(actor:, subject:, action:, metadata: {})
    @actor = actor
    @subject = subject
    @action = action
    @metadata = metadata
  end

  def call
    ActivityLog.create!(
      actor: @actor,
      subject: @subject,
      action: @action,
      metadata: @metadata
    )
  end
end
```

MVPでは単純なサービスでよい。

将来的に重要操作の監査ログとして厳密性が必要になった場合は、追記専用性、削除禁止、変更差分、IPアドレス、User-Agentなどを検討する。

## Answer Creation Integration

`Answer` を作成した場合は、活動ログを作成し、ポイントを付与する。

メタデータ候補採用ではない通常回答の場合は、`answer_created` として `+10` を付与する。

概念例は以下とする。

```rb
ApplicationRecord.transaction do
  answer = answer_slot.answers.create!(
    answered_by: current_user,
    name: params[:name],
    url: params[:url],
    note: params[:note],
    confidence: params[:confidence],
    position: params[:position],
    target_label: params[:target_label]
  )

  answer_slot.update!(
    status: :answered,
    answered_at: Time.current
  )

  activity_log = ActivityLogger.new(
    actor: current_user,
    subject: answer,
    action: "answer.created",
    metadata: {
      submission_id: answer_slot.submission_id,
      answer_slot_id: answer_slot.id,
      answer_category_id: answer_slot.answer_category_id,
      target_label: answer.target_label
    }
  ).call

  PointAwarder.new(
    user: current_user,
    reason: :answer_created,
    activity_log: activity_log,
    metadata: {
      answer_id: answer.id,
      answer_slot_id: answer_slot.id,
      submission_id: answer_slot.submission_id
    }
  ).call
end
```

回答作成とポイント付与は、同一トランザクションで扱う。

理由は、回答だけ作成されてポイントが付かない、またはポイントだけ付いて回答がない、という不整合を避けるためである。

## Status Change Integration

`AnswerSlot.status` を変更した場合は、活動ログを作成する。

`unknown` または `skipped` に変更した場合は、MVPでは少量のポイントを付与してよい。

概念例は以下とする。

```rb
ApplicationRecord.transaction do
  from_status = answer_slot.status

  answer_slot.update!(
    status: :unknown,
    note: params[:note]
  )

  activity_log = ActivityLogger.new(
    actor: current_user,
    subject: answer_slot,
    action: "answer_slot.status_changed",
    metadata: {
      submission_id: answer_slot.submission_id,
      answer_slot_id: answer_slot.id,
      answer_category_id: answer_slot.answer_category_id,
      from_status: from_status,
      to_status: answer_slot.status
    }
  ).call

  PointAwarder.new(
    user: current_user,
    reason: :answer_slot_marked_unknown,
    activity_log: activity_log,
    metadata: {
      answer_slot_id: answer_slot.id,
      submission_id: answer_slot.submission_id
    }
  ).call
end
```

ただし、同じ `AnswerSlot` を何度も `unknown` や `skipped` に切り替えてポイントを稼げないようにする。

MVPでは、同じ `AnswerSlot` に対する同一理由のポイント付与は1回までとする。

## Metadata Candidate Adoption Integration

`MetadataCandidate` を採用して `Answer` を作成した場合は、活動ログを作成する。

ポイントは通常の `Answer` 作成とは別扱いにする。

MVPでは `metadata_candidate_adopted` として `+4` を付与する。

概念例は以下とする。

```rb
ApplicationRecord.transaction do
  answer = candidate.answer_slot.answers.create!(
    answered_by: current_user,
    name: candidate.name,
    url: candidate.url,
    confidence: candidate.confidence,
    note: "メタデータ候補から採用"
  )

  candidate.answer_slot.update!(
    status: :answered,
    answered_at: Time.current
  )

  activity_log = ActivityLogger.new(
    actor: current_user,
    subject: answer,
    action: "metadata_candidate.adopted",
    metadata: {
      submission_id: candidate.answer_slot.submission_id,
      answer_slot_id: candidate.answer_slot_id,
      metadata_candidate_id: candidate.id,
      answer_id: answer.id
    }
  ).call

  PointAwarder.new(
    user: current_user,
    reason: :metadata_candidate_adopted,
    activity_log: activity_log,
    metadata: {
      answer_id: answer.id,
      answer_slot_id: candidate.answer_slot_id,
      metadata_candidate_id: candidate.id
    }
  ).call
end
```

メタデータ候補採用は、完全な手動回答より低いポイントにする。

理由は、候補採用は確認作業を伴うものの、候補が既に存在しているため、完全な人力調査より負荷が低いためである。

## Agreement Integration

既存の回答または状態判断に同意した場合は、`Agreement` を作成し、活動ログを作成し、同意ポイントを付与する。

概念例は以下とする。

```rb
ApplicationRecord.transaction do
  agreement = Agreement.create!(
    user: current_user,
    subject: answer,
    kind: :answer
  )

  activity_log = ActivityLogger.new(
    actor: current_user,
    subject: agreement,
    action: "agreement.created",
    metadata: {
      submission_id: answer.answer_slot.submission_id,
      answer_slot_id: answer.answer_slot_id,
      answer_id: answer.id,
      kind: agreement.kind
    }
  ).call

  point_transaction = PointAwarder.new(
    user: current_user,
    reason: :answer_agreed,
    activity_log: activity_log,
    metadata: {
      agreement_id: agreement.id,
      answer_id: answer.id,
      answer_slot_id: answer.answer_slot_id,
      submission_id: answer.answer_slot.submission_id
    }
  ).call

  agreement.update!(point_transaction: point_transaction)
end
```

`unknown` や `skipped` への同意では、`subject` を `AnswerSlot` にする。

同意の対象となる判断を行ったユーザー自身は、その判断に同意できない。

通常の `Answer` の場合は、`answer.answered_by_id == current_user.id` なら同意できない。

`unknown` や `skipped` については、状態変更の `ActivityLog.actor_id` を参照し、同じユーザーであれば同意できないようにする。

MVPでは、状態変更者の判定が難しい場合は、同意時に管理画面側で警告する程度でもよい。

将来的には、`AnswerSlot` に `last_status_changed_by_id` を追加してもよい。

## Manual Point Adjustment

Administratorは、必要に応じてポイントを手動調整できる。

手動調整では、必ず理由を記録する。

手動調整の例は以下である。

- イベントボーナス
- 誤付与の修正
- 不適切回答による取り消し
- 管理者判断による補填
- 不適切な同意による取り消し

手動調整も `PointTransaction` と `ActivityLog` に記録する。

`metadata` には、管理者が入力した理由を保存する。

## Public Display

公開画面では、原則としてポイントや活動ログを表示しない。

公開案件ページに表示するのは、公開可能な回答結果と状態である。

ただし、回答結果に回答者表示名を出す方針にする場合、表示名と簡単なポイント情報を出してもよい。

MVPでは、公開案件ページにポイントを表示しない。

理由は、回答結果の信頼性をポイント数で誤解させないためである。

AgreementもMVPでは公開画面に表示しない。

理由は、同意数が回答の正確性を保証するものではなく、公開するとユーザーに過度な信頼を与える可能性があるためである。

## Admin Display

管理画面では、以下を表示できるようにする。

- Userごとのポイント
- Userごとのポイント履歴
- Userごとの活動ログ
- Userごとの同意履歴
- 案件ごとの活動ログ
- AnswerSlotごとの状態変更履歴
- Answerごとの作成・編集・削除履歴
- Answerごとの同意数
- MetadataCandidateの採用履歴
- 画像削除履歴

MVPでは、詳細な検索UIは必須にしない。

ただし、少なくともUser詳細または案件詳細から関連ログを確認できるようにする。

## Rationale

このサービスは、人間の `model` ロールユーザーが回答することで成立する。

回答作業には時間と知識が必要である。

そのため、回答したくなる気持ちを作る仕組みが必要である。

ポイントは、回答活動への軽い報酬として使える。

また、ポイントはランキングや活動量の可視化にも使える。

一方で、ポイントだけを `users.points` に加算する設計では、なぜそのポイントが増えたのか追跡できない。

誤付与や不適切回答の取り消しにも対応しにくい。

そのため、現在値のキャッシュとして `users.points` を持ちつつ、正確な履歴として `PointTransaction` を保存する。

さらに、ポイント対象外の操作も含めて、サービス運用上の重要操作を `ActivityLog` に記録する。

また、1人のModelだけでなく、他のModelが既存の回答や状態判断に同意できるようにすることで、回答品質の補助的な確認ができる。

同意にも少量のポイントを付与することで、回答を作れない場合でも確認作業に参加しやすくなる。

ただし、同意は一次回答より軽い作業であるため、元ポイントの半分にする。

これにより、一次回答、メタデータ候補採用、判定不能・対象外判断、同意の負荷差をポイントに反映できる。

## Consequences

### Positive

- Modelの回答意欲を高められる
- 回答活動をポイントとして可視化できる
- ポイント増減の根拠を追跡できる
- 回答作成や状態変更の履歴を確認できる
- メタデータ候補採用の履歴を残せる
- 同意によって複数Modelの確認を促せる
- 回答を作れないModelも確認作業で参加できる
- 管理者操作の説明責任を高められる
- 将来的なランキングやイベント施策に拡張しやすい
- 不適切回答や誤付与の取り消しに対応しやすい

### Negative

- `activity_logs`、`point_transactions`、`agreements` のテーブルが増える
- 回答作成や状態変更時の処理が複雑になる
- ポイント重複付与を防ぐ必要がある
- 同意の重複や自作自演を防ぐ必要がある
- ポイント目当ての雑な回答や安易な `unknown` が発生する可能性がある
- ポイント目当ての安易な同意が発生する可能性がある
- ポイント値の調整が運用課題になる
- ログ量が増えるため、将来的に保存期間や検索性を考える必要がある

### Neutral

- MVPではポイントを金銭価値に結びつけない
- MVPではランキング画面を必須にしない
- MVPでは回答承認フローを必須にしない
- MVPではAgreementを公開画面に表示しない
- 将来的にレビュー承認後にポイント確定する方式へ変更してもよい
- 将来的にイベント期間中のボーナスポイントを導入してもよい
- 将来的に同意数を管理画面の品質確認指標として使ってもよい

## Alternatives Considered

### Store only users.points

`users.points` だけを増減する案。

実装は最も簡単である。

しかし、ポイントがなぜ増えたのか追跡できない。

誤付与や取り消しにも弱い。

そのため採用しない。

### Use only ActivityLog for points

活動ログの `metadata` にポイント増減も入れる案。

テーブルを減らせる。

しかし、活動ログは操作履歴であり、ポイント会計とは責務が異なる。

ポイント集計や手動調整が扱いにくくなるため採用しない。

### Do not create Agreement table

同意を `ActivityLog` だけで記録する案。

テーブルを減らせる。

しかし、同意数の集計、重複同意防止、同意取り消し、同意ポイントとの紐づけが扱いにくい。

そのため、`Agreement` テーブルを作る。

### Award full points for agreement

同意にも元の操作と同じポイントを付ける案。

確認作業を強く促せる。

しかし、一次回答より軽い作業に同じポイントを付けると、安易な同意によるポイント稼ぎが起きやすい。

そのため採用しない。

### Award no points for agreement

同意にポイントを付けない案。

不正リスクは下がる。

しかし、他Modelによる確認作業への参加動機が弱くなる。

そのため、元ポイントの半分だけ付与する。

### Award points only after administrator review

Administratorが回答を承認してからポイントを付与する案。

品質管理には有利である。

しかし、MVPでは承認フローの実装が重くなる。

また、すぐにポイントが増えないため、回答の楽しさが弱くなる。

MVPでは回答作成時にポイントを付与し、将来的にレビュー承認方式へ変更できる余地を残す。

### Do not use points

ポイント機能を入れない案。

実装は単純である。

しかし、人間が回答するサービスでは、回答する動機づけが弱くなる。

Modelの活動量や貢献を可視化できない。

そのため採用しない。

### Use monetary rewards

回答に金銭報酬を付ける案。

強いインセンティブになる。

しかし、MVPでは運用、税務、品質管理、不正対策が重くなる。

ネタサービスとして始める段階では過剰であるため採用しない。

## Security and Privacy Considerations

活動ログには、内部操作や対象IDが含まれる。

そのため、活動ログは公開画面に表示しない。

活動ログを閲覧できるのは、原則として `administrator` とする。

`model` には、自分の活動ログや対象案件の関連ログのみを表示してもよい。

`metadata` には、パスワード、セッションID、秘密情報、生画像、不要な個人情報を保存しない。

ポイントは金銭価値を持たせない。

ポイントが外部報酬に交換できる設計にする場合は、別ADRで再検討する。

不適切回答や安易な同意によるポイント稼ぎを防ぐため、Administratorはポイントを手動で減算できる。

状態変更、回答削除、Agreement削除も活動ログに残し、後から確認できるようにする。

同じユーザーが同じ対象に複数回同意できないようにする。

自分自身の回答や状態判断には同意できないようにする。

## Future Considerations

将来的に以下を検討できる。

- Modelランキング
- 月間ランキング
- 案件カテゴリごとのポイント倍率
- 難易度に応じたポイント
- 回答承認後のポイント確定
- 不適切回答時の自動ポイント取り消し
- 不適切Agreement時の自動ポイント取り消し
- 重複回答の統合時のポイント調整
- イベント期間中のボーナスポイント
- バッジや実績
- 活動ログ検索画面
- 同意履歴検索画面
- 活動ログの保存期間
- 活動ログのCSVエクスポート
- ポイント再集計タスク
- ポイント不整合検出
- 監査ログとしての追記専用化
- IPアドレスやUser-Agentの記録
- 操作差分の詳細保存
- Agreementの公開表示
- Agreement数を使った回答品質レビュー
- Agreementの取り消しフロー
- Agreementに不同意や異議申し立てを追加するかどうか

ただし、MVPでは以下を採用する。

- `users.points` を現在値キャッシュとして使う
- `PointTransaction` でポイント履歴を保存する
- `ActivityLog` で主要操作を記録する
- `Agreement` で既存判断への同意を保存する
- Answer作成に `+10` を付与する
- メタデータ候補採用回答に `+4` を付与する
- 判定不能への状態変更に `+2` を付与する
- 対象外への状態変更に `+2` を付与する
- 他Modelの判断への同意には元ポイントの半分を付与する
- メタデータ候補採用は活動ログに記録する
- 管理者はポイントを手動調整できる
- ポイントは金銭価値を持たせない
