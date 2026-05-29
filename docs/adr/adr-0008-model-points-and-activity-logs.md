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

活動ログは、回答作成、回答編集、回答削除、回答枠の状態変更、メタデータ候補の採用、案件割り当て、画像削除、管理者操作などを記録する。

## Decision

`model` ロールユーザーの回答活動に対してポイントを付与する。

ポイントの現在値は `users.points` にキャッシュとして保存する。

ポイントの正確な増減履歴は `PointTransaction` として保存する。

ユーザーや管理者の主要操作は `ActivityLog` として保存する。

`ActivityLog` は、誰が、何に対して、どのような操作をしたかを記録する。

`PointTransaction` は、誰に、何点が、どの理由で付与または減算されたかを記録する。

`PointTransaction` は、可能な場合は対応する `ActivityLog` に紐づける。

中心構造は以下とする。

```txt
User
  ├─ ActivityLog[]
  └─ PointTransaction[]

ActivityLog
  ├─ actor: User
  └─ subject: polymorphic

PointTransaction
  ├─ user: User
  └─ activity_log: ActivityLog
```

活動ログとポイント履歴は分ける。

理由は、すべての活動がポイント対象になるわけではなく、すべてのポイント増減が通常活動から発生するわけでもないためである。

たとえば、管理者による手動ポイント調整は `PointTransaction` になるが、通常の回答作成とは異なる扱いになる。

## Scope

このADRで決定する範囲は、`model` ロールユーザーへのポイント付与と、活動ログの保存方針である。

具体的には以下を決定する。

- `users.points` をポイント現在値のキャッシュとして使う
- `PointTransaction` でポイント増減履歴を管理する
- `ActivityLog` で主要操作を記録する
- 回答作成をポイント付与対象にする
- 判定不能や対象外への状態変更も軽いポイント付与対象にできる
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

ただし、管理者による減算や不適切回答の取り消しにより一時的に負になる可能性を許容するかどうかは、運用で判断する。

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
answer_slot_marked_unknown
answer_slot_marked_skipped
metadata_candidate_adopted
manual_adjustment
reversal
```

### answer_created

`model` ロールユーザーが `Answer` を作成した場合に使う。

### answer_slot_marked_unknown

`AnswerSlot.status` を `unknown` にした場合に使う。

### answer_slot_marked_skipped

`AnswerSlot.status` を `skipped` にした場合に使う。

### metadata_candidate_adopted

`MetadataCandidate` を採用して `Answer` を作成した場合に使う。

ただし、`answer_created` と二重に付与するかどうかは運用で決める。

MVPでは、候補採用は回答作成の一種として扱い、追加ボーナスは付けない。

### manual_adjustment

Administratorが手動でポイントを調整した場合に使う。

### reversal

誤付与や不適切回答の取り消しで、ポイントを戻す場合に使う。

## MVP Point Rules

MVPでは、ポイントルールを複雑にしすぎない。

初期値は以下とする。

```txt
Answer作成: +10
メタデータ候補を採用して回答した場合: +5
AnswerSlotを判定不能にする: +2
AnswerSlotを対象外にする: +1
管理者による手動調整: 任意
```

メタデータ候補を採用して回答した場合は、MVPでは `Answer作成: +10` のみを付与する。

理由は、メタデータ候補採用に追加ポイントを付けると、候補を機械的に採用する動機が生まれる可能性があるためである。

判定不能や対象外にも少量のポイントを付ける。

理由は、判定不能や対象外の判断にも確認作業が必要であり、回答できない案件を放置させないためである。

ただし、判定不能や対象外のポイントは回答作成より低くする。

理由は、安易な `unknown` や `skipped` によるポイント稼ぎを抑えるためである。

## Point Award Constraints

ポイント付与は、同じ操作に対して重複して発生しないようにする。

たとえば、同じ `Answer` に対して `answer_created` のポイントを複数回付与しない。

MVPでは、`PointTransaction.metadata` に対象IDを保存し、重複付与を避ける。

例:

```json
{
  "answer_id": 123,
  "answer_slot_id": 45,
  "submission_id": 9
}
```

実装上は、必要に応じてユニーク制約を追加してよい。

例:

```txt
reason + metadata->answer_id
```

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

理由は、`Answer`、`AnswerSlot`、`Submission`、`MetadataCandidate`、`User` など、さまざまな対象を記録する必要があるためである。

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

例:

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
    answer_slot_marked_unknown: 2,
    answer_slot_marked_skipped: 1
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

ポイントは通常の `Answer` 作成と同じ扱いにする。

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
    reason: :answer_created,
    activity_log: activity_log,
    metadata: {
      answer_id: answer.id,
      answer_slot_id: candidate.answer_slot_id,
      metadata_candidate_id: candidate.id
    }
  ).call
end
```

メタデータ候補採用に追加ボーナスは付けない。

理由は、候補を無批判に採用する動機を作らないためである。

## Manual Point Adjustment

Administratorは、必要に応じてポイントを手動調整できる。

手動調整では、必ず理由を記録する。

手動調整の例は以下である。

- イベントボーナス
- 誤付与の修正
- 不適切回答による取り消し
- 管理者判断による補填

手動調整も `PointTransaction` と `ActivityLog` に記録する。

`metadata` には、管理者が入力した理由を保存する。

## Public Display

公開画面では、原則としてポイントや活動ログを表示しない。

公開案件ページに表示するのは、公開可能な回答結果と状態である。

ただし、回答結果に回答者表示名を出す方針にする場合、表示名と簡単なポイント情報を出してもよい。

MVPでは、公開案件ページにポイントを表示しない。

理由は、回答結果の信頼性をポイント数で誤解させないためである。

## Admin Display

管理画面では、以下を表示できるようにする。

- Userごとのポイント
- Userごとのポイント履歴
- Userごとの活動ログ
- 案件ごとの活動ログ
- AnswerSlotごとの状態変更履歴
- Answerごとの作成・編集・削除履歴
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

これにより、回答作業、状態変更、候補採用、管理操作を後から確認できる。

## Consequences

### Positive

- Modelの回答意欲を高められる
- 回答活動をポイントとして可視化できる
- ポイント増減の根拠を追跡できる
- 回答作成や状態変更の履歴を確認できる
- メタデータ候補採用の履歴を残せる
- 管理者操作の説明責任を高められる
- 将来的なランキングやイベント施策に拡張しやすい
- 不適切回答や誤付与の取り消しに対応しやすい

### Negative

- `activity_logs` と `point_transactions` のテーブルが増える
- 回答作成や状態変更時の処理が複雑になる
- ポイント重複付与を防ぐ必要がある
- ポイント目当ての雑な回答や安易な `unknown` が発生する可能性がある
- ポイント値の調整が運用課題になる
- ログ量が増えるため、将来的に保存期間や検索性を考える必要がある

### Neutral

- MVPではポイントを金銭価値に結びつけない
- MVPではランキング画面を必須にしない
- MVPでは回答承認フローを必須にしない
- 将来的にレビュー承認後にポイント確定する方式へ変更してもよい
- 将来的にイベント期間中のボーナスポイントを導入してもよい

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

不適切回答によるポイント稼ぎを防ぐため、Administratorはポイントを手動で減算できる。

状態変更や回答削除も活動ログに残し、後から確認できるようにする。

## Future Considerations

将来的に以下を検討できる。

- Modelランキング
- 月間ランキング
- 案件カテゴリごとのポイント倍率
- 難易度に応じたポイント
- 回答承認後のポイント確定
- 不適切回答時の自動ポイント取り消し
- 重複回答の統合時のポイント調整
- イベント期間中のボーナスポイント
- バッジや実績
- 活動ログ検索画面
- 活動ログの保存期間
- 活動ログのCSVエクスポート
- ポイント再集計タスク
- ポイント不整合検出
- 監査ログとしての追記専用化
- IPアドレスやUser-Agentの記録
- 操作差分の詳細保存

ただし、MVPでは以下を採用する。

- `users.points` を現在値キャッシュとして使う
- `PointTransaction` でポイント履歴を保存する
- `ActivityLog` で主要操作を記録する
- Answer作成にポイントを付与する
- 判定不能・対象外への状態変更にも少量ポイントを付与できる
- メタデータ候補採用は活動ログに記録する
- 管理者はポイントを手動調整できる
- ポイントは金銭価値を持たせない
