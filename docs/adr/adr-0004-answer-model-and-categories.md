# ADR-0004: Answer Model and Categories

## Status

Accepted

## Context

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、人間が画像を確認して推定結果を回答するRailsアプリケーションである。

1つの案件には、複数の推定対象が含まれる。

主な推定対象は以下である。

- アバター
- 被写体
- 撮影者
- ワールド
- 衣装

これらは、同じ画像に写っていても判定難易度や進行状態が異なる。

たとえば、VRChat画像メタデータからワールドや撮影者の候補は得られているが、アバターや衣装はまだ調査中である、という状態がありうる。

また、アバターは回答済みだが、衣装は判定不能である、という状態もありうる。

さらに、1枚のスクリーンショットに複数人が写っている場合がある。

この場合、同じ「アバター」カテゴリであっても、左の人物、右の人物、背景の人物など、それぞれに異なる回答が必要になる。

同様に、同じ「被写体」カテゴリで複数人の被写体を回答する場合がある。

衣装カテゴリでは、上着、靴、アクセサリ、小物など、同じカテゴリ内に複数の回答が必要になる場合がある。

また、同じカテゴリに対して複数の `model` ロールユーザーが回答する場合もある。

そのため、`avatar_detective` では、1カテゴリにつき1回答ではなく、1カテゴリに複数回答を持てる設計にする必要がある。

## Decision

回答カテゴリは `AnswerCategory` として管理する。

1つの案件に対して、回答カテゴリごとの回答枠を `AnswerSlot` として作成する。

実際の回答内容は `Answer` として保存し、`AnswerSlot` に紐づける。

1つの `AnswerSlot` は、複数の `Answer` を持てる。

中心構造は以下とする。

```txt
Submission
  └─ AnswerSlot
       ├─ AnswerCategory
       └─ Answer[]
```

`Submission` は案件全体を表す。

`AnswerCategory` は回答の種類を表す。

`AnswerSlot` は、1つの案件における1つの回答カテゴリの状態を表す。

`Answer` は、回答者が入力した個別の回答内容を表す。

`AnswerSlot` は「この案件のアバター回答枠」「この案件の衣装回答枠」のようなカテゴリ別の入れ物である。

`Answer` は「左の人物のアバター」「右の人物のアバター」「上着」「靴」「アクセサリ」のような個別回答である。

## Answer Categories

回答カテゴリは `answer_categories` テーブルで管理する。

初期カテゴリは以下とする。

- アバター
- 被写体
- 撮影者
- ワールド
- 衣装

`answer_categories` は以下のカラムを持つ。

- `id`
- `key`
- `icon`
- `position`
- `active`
- `created_at`
- `updated_at`

`key` は実装上の安定識別子である。

表示名は `AnswerCategoryName` で言語別に管理する。

`icon` は表示用のアイコン識別子である。

`position` は表示順である。

`active` は有効カテゴリかどうかを表す。

カテゴリは固定値としてコードに埋め込まず、テーブルで管理する。

理由は、将来的に以下のようなカテゴリを追加する可能性があるためである。

- 髪型
- アクセサリ
- 小物
- シェーダー
- 撮影場所
- 使用ギミック

ただし、MVPでは初期カテゴリ5種類に限定する。

初期カテゴリの `key` は以下とする。

```txt
avatar
subject
photographer
world
outfit
```

初期表示名は `answer_category_names` に `ja`, `en`, `ko`, `zh` で保存する。

## Answer Slots

`AnswerSlot` は、案件ごとの回答枠を表す。

たとえば、1つの案件に対して以下のような回答枠を作成する。

```txt
案件A / アバター
案件A / 被写体
案件A / 撮影者
案件A / ワールド
案件A / 衣装
```

`answer_slots` は以下のカラムを持つ。

- `id`
- `submission_id`
- `answer_category_id`
- `status`
- `assigned_to_id`
- `processing_started_at`
- `answered_at`
- `note`
- `created_at`
- `updated_at`

`submission_id` は案件を表す。

`answer_category_id` は回答カテゴリを表す。

`status` はカテゴリごとの判定状態を表す。

`assigned_to_id` は、その回答枠を担当している `User` を表す。

`processing_started_at` は判定開始時刻である。

`answered_at` は回答完了時刻である。

`note` は内部メモである。

`assigned_to_id` は任意とする。

理由は、MVPでは担当者を固定せずに回答できるようにするためである。

## Answer Slot Statuses

回答枠の状態は以下の5つとする。

```txt
queued     → 判定キュー待ち
processing → 判定中
unknown    → 判定不能
answered   → 回答済み
skipped    → 対象外
```

Rails enum としては以下のように定義する。

```rb
enum :status, {
  queued: 0,
  processing: 1,
  unknown: 2,
  answered: 3,
  skipped: 4
}
```

各状態の意味は以下とする。

### queued

判定キュー待ち。

`model` ロールのユーザーによる判定作業を待っている状態である。

案件作成直後の回答枠は、原則としてこの状態にする。

### processing

判定中。

`model` ロールのユーザーが画像や候補情報を確認し、調査している状態である。

### unknown

判定不能。

画像が不鮮明である、大きく改変されている、情報が不足している、非公開情報であるなどの理由により、回答できない状態である。

この状態では、必ずしも `Answer` を作成しない。

### answered

回答済み。

回答者によって1件以上の `Answer` が作成された状態である。

ただし、同じ `AnswerSlot` に追加の `Answer` を作成してもよい。

たとえば、アバター枠が回答済みであっても、画像内に複数人が写っている場合は、追加で別のアバター回答を登録できる。

### skipped

対象外。

そのカテゴリが、この案件では判定対象外である状態である。

たとえば、衣装が写っていない画像では、衣装カテゴリを `skipped` にできる。

## Answers

`Answer` は、回答者が入力した個別の回答内容を表す。

`Answer` は1つの `AnswerSlot` に複数作成できる。

理由は、1枚のVRChatスクリーンショットに複数の推定対象が含まれる場合があるためである。

たとえば、以下のようなケースがある。

- 2人以上のアバターが写っている
- 2人以上の被写体が写っている
- 1人の被写体が複数の衣装やアクセサリを身につけている
- 同じカテゴリに複数の候補がある
- 複数の `model` ロールユーザーが同じカテゴリに回答する
- 後から別の回答者が追加情報を回答する

`answers` は以下のカラムを持つ。

- `id`
- `answer_slot_id`
- `answered_by_id`
- `metadata_candidate_id`
- `name`
- `url`
- `confidence`
- `position`
- `target_label`
- `created_at`
- `updated_at`

`answer_slot_id` は回答枠を表す。

`answered_by_id` は回答した `User` を表す。

`name` は回答名である。

`url` は回答に関連するURLである。

`confidence` は確信度である。

`position` は同じ回答枠内での表示順である。

`target_label` は、画像内のどの対象に対する回答かを区別するための任意ラベルである。

`target_label` の例は以下である。

- 左の人物
- 右の人物
- 中央のアバター
- 背景の人物
- 上着
- 靴
- アクセサリ
- 手持ち小物

`name` は必須とする。

`url` は任意とする。

`metadata_candidate_id` は任意とし、メタデータ候補を採用して作られた回答の由来を表す。

MVPでは `answers.note` は作らない。

回答ごとの非公開補足は、必要に応じて `AnswerSlot.note` や `ActivityLog.metadata` に寄せる。

`confidence` は任意とする。

`position` は任意とする。

`target_label` は任意とする。

回答カテゴリは `Answer` に直接持たせない。

回答カテゴリは `AnswerSlot` を経由して取得する。

```txt
Answer
  → AnswerSlot
    → AnswerCategory
```

これにより、同じカテゴリ内に複数回答を保存できる。

例は以下である。

```txt
案件A / アバター
  - 左の人物: Avatar A
  - 右の人物: Avatar B
  - 背景の人物: Avatar C

案件A / 被写体
  - 左の人物: User A
  - 右の人物: User B

案件A / 衣装
  - 左の人物の上着: Outfit A
  - 右の人物の靴: Shoes B
  - 中央の人物のアクセサリ: Accessory C
```

## Relationship

モデル間の関連は以下とする。

```rb
class Submission < ApplicationRecord
  has_many :answer_slots, dependent: :destroy
  has_many :answers, through: :answer_slots
end
```

```rb
class AnswerCategory < ApplicationRecord
  has_many :answer_category_names, dependent: :destroy
  has_many :answer_slots, dependent: :destroy
  has_many :answers, through: :answer_slots
end
```

```rb
class AnswerSlot < ApplicationRecord
  belongs_to :submission
  belongs_to :answer_category
  belongs_to :assigned_to, class_name: "User", optional: true

  has_many :answers, dependent: :destroy

  enum :status, {
    queued: 0,
    processing: 1,
    unknown: 2,
    answered: 3,
    skipped: 4
  }
end
```

```rb
class Answer < ApplicationRecord
  belongs_to :answer_slot
  belongs_to :answered_by, class_name: "User"
end
```

```rb
class User < ApplicationRecord
  has_many :assigned_answer_slots,
    class_name: "AnswerSlot",
    foreign_key: :assigned_to_id,
    dependent: :nullify

  has_many :answers,
    foreign_key: :answered_by_id,
    dependent: :restrict_with_exception
end
```

## Default Answer Slot Creation

案件作成時に、初期回答カテゴリごとの `AnswerSlot` を自動作成する。

例:

```rb
class Submission < ApplicationRecord
  after_create :create_default_answer_slots

  private

  def create_default_answer_slots
    AnswerCategory.order(:position).find_each do |category|
      next unless category.active?

      answer_slots.create!(
        answer_category: category,
        status: :queued
      )
    end
  end
end
```

これにより、案件作成直後からカテゴリ別の状態を表示できる。

例:

```txt
アバター: 判定キュー待ち
被写体: 判定キュー待ち
撮影者: 判定キュー待ち
ワールド: 判定キュー待ち
衣装: 判定キュー待ち
```

## Answer Creation Flow

回答を作成する場合は、対象の `AnswerSlot` に対して `Answer` を作成する。

回答作成後、`AnswerSlot.status` を `answered` に更新する。

概念的な流れは以下とする。

```txt
Model
  ↓
案件詳細を見る
  ↓
回答カテゴリを選ぶ
  ↓
AnswerSlotを確認する
  ↓
Answerを作成する
  ↓
AnswerSlot.statusをansweredにする
  ↓
answered_atを記録する
```

実装例:

```rb
ApplicationRecord.transaction do
  answer = answer_slot.answers.create!(
    answered_by: current_user,
    name: params[:name],
    url: params[:url],
    confidence: params[:confidence],
    position: params[:position],
    target_label: params[:target_label]
  )

  answer_slot.update!(
    status: :answered,
    answered_at: Time.current
  )
end
```

回答できない場合は、`Answer` を作成せずに `AnswerSlot.status` を `unknown` にする。

```rb
answer_slot.update!(
  status: :unknown,
  note: "画像が不鮮明で判定できない"
)
```

対象外の場合は、`AnswerSlot.status` を `skipped` にする。

```rb
answer_slot.update!(
  status: :skipped,
  note: "衣装が写っていないため対象外"
)
```

すでに `answered` の `AnswerSlot` に対して、追加の `Answer` を作成してもよい。

この場合、`AnswerSlot.status` は `answered` のままとする。

## Multiple Answers in the Same Category

`avatar_detective` では、同じ回答カテゴリに複数の回答が存在することを前提とする。

1枚のVRChatスクリーンショットには、複数人が写っている場合がある。

また、1人のアバターであっても、アバター本体、衣装、髪型、アクセサリなどが複数の販売物や改変要素から構成されている場合がある。

そのため、1つの `AnswerSlot` に対して複数の `Answer` を持てるようにする。

例:

```txt
AnswerSlot: アバター
  - Answer: 左の人物 / Avatar A
  - Answer: 右の人物 / Avatar B

AnswerSlot: 被写体
  - Answer: 左の人物 / User A
  - Answer: 右の人物 / User B

AnswerSlot: 衣装
  - Answer: 上着 / Outfit A
  - Answer: 靴 / Shoes B
  - Answer: アクセサリ / Accessory C
```

複数の `model` ロールユーザーが同じ `AnswerSlot` に回答することも許可する。

これは、以下のような運用を可能にするためである。

- 1人目のModelがアバターを1件回答する
- 2人目のModelが別の人物のアバターを追加回答する
- 別のModelが衣装やアクセサリを追加回答する
- 既存回答に対して別候補や補足情報を追加する

ただし、複数回答がある場合、公開画面でどの回答を表示するかは別途制御する余地を残す。

MVPでは、作成された回答を原則として表示対象にしてよい。

将来的に回答の競合やレビューが必要になった場合は、`answers` に以下のカラムを追加する。

- `visible`
- `primary`
- `superseded_at`
- `review_status`

MVPではこれらのカラムは必須としない。

## Metadata Candidates

VRChat画像メタデータから得られる情報は、最終回答ではなく回答候補として扱う。

メタデータ由来の候補は、`MetadataCandidate` として保存する。

`MetadataCandidate` は、`AnswerSlot` に紐づける。

```txt
AnswerSlot
  ├─ MetadataCandidate
  └─ Answer[]
```

たとえば、画像メタデータからワールド名が取得できた場合、ワールドカテゴリの `AnswerSlot` に候補を作成する。

メタデータ候補は、`model` ロールのユーザーが採用、修正、または無視できる。

メタデータ候補が存在しても、自動的に `AnswerSlot.status` を `answered` にはしない。

理由は、メタデータは強い手がかりではあるが、最終回答ではないためである。

メタデータ抽出と候補生成の詳細は、別ADRで扱う。

## Public Display

公開案件ページでは、回答カテゴリごとに状態と回答結果を表示する。

表示例:

```txt
アバター: 回答済み
被写体: 判定キュー待ち
撮影者: 回答済み
ワールド: 回答済み
衣装: 判定不能
```

回答済みのカテゴリでは、公開可能な `Answer` を表示する。

例:

```txt
アバター
- 左の人物: Avatar A
- 右の人物: Avatar B

衣装
- 上着: Outfit A
- 靴: Shoes B
```

公開画面では、以下を表示しない。

- 内部メモ
- 生メタデータ
- メタデータ候補の生データ
- 回答者向け調査メモ
- 回答者の内部識別情報
- 活動ログ

## Admin Display

管理画面では、案件詳細に回答カテゴリごとの `AnswerSlot` を表示する。

各回答枠には以下を表示する。

- カテゴリ名
- アイコン
- 状態
- 担当者
- メタデータ候補
- 既存回答
- 内部メモ
- 回答フォーム

`model` ロールのユーザーは、回答枠ごとに状態を変更できる。

同じ回答枠に複数の回答を追加できる。

Administratorロールのユーザーは、回答カテゴリの管理もできる。

管理画面では、同じカテゴリ内の複数回答を一覧できるようにする。

例:

```txt
アバター
  状態: 回答済み

  回答1
    対象: 左の人物
    名前: Avatar A
    URL: https://example.com/avatar-a
    回答者: Model A

  回答2
    対象: 右の人物
    名前: Avatar B
    URL: https://example.com/avatar-b
    回答者: Model B
```

## Rationale

1つの案件には、複数の推定対象がある。

それぞれの推定対象は、同じタイミングで回答できるとは限らない。

ワールドや撮影者は画像メタデータから候補が出ることがある。

一方で、アバターや衣装は画像を見て人間が調査する必要がある。

そのため、案件全体に1つだけ `status` を持たせる設計では、カテゴリごとの進捗を表現できない。

`AnswerSlot` を導入することで、「この案件のアバター欄」「この案件のワールド欄」のように、カテゴリごとの状態を管理できる。

また、`AnswerSlot` が複数の `Answer` を持つことで、同じカテゴリ内の複数回答を自然に表現できる。

これは、複数人のアバター、複数人の被写体、複数衣装、複数Modelからの回答に対応するために必要である。

`AnswerCategory` をテーブル化することで、カテゴリの表示名、アイコン、表示順を管理しやすくなる。

将来的にカテゴリを追加する場合も、コード変更を最小限にできる。

## Consequences

### Positive

- カテゴリごとに判定状態を管理できる
- 同じカテゴリ内に複数回答を保存できる
- 2人以上のアバターや被写体に対応できる
- 複数の衣装、靴、アクセサリなどに対応できる
- 複数のModelから同じカテゴリへの回答を受け付けられる
- 「ワールドだけ回答済み」「衣装だけ判定不能」のような状態を表現できる
- 回答カテゴリの表示名、アイコン、表示順を管理できる
- メタデータ由来の候補をカテゴリごとに紐づけられる
- 公開画面でカテゴリ別の進捗を表示しやすい
- 管理画面で回答作業を分担しやすい
- 将来的なカテゴリ追加に対応しやすい

### Negative

- `AnswerSlot` テーブルが増える
- 案件作成時に回答枠を自動生成する処理が必要になる
- `AnswerSlot.status` と `Answer` の整合性を保つ必要がある
- 同じカテゴリ内の複数回答の表示順や公開制御を考える必要がある
- 単純な `Submission has_many Answers` より実装が複雑になる

### Neutral

- MVPでは初期カテゴリ5種類に限定する
- MVPでは同じカテゴリ内の複数回答を許可する
- MVPでは回答の代表指定やレビュー状態は必須にしない
- 将来的にカテゴリ追加や並び替えを管理画面から行えるようにしてよい
- 将来的に回答承認フローを追加してもよい
- 将来的に複数回答の表示制御を追加してもよい

## Alternatives Considered

### Store category directly on Answer

`answers.category` のように、回答ごとにカテゴリ文字列を直接保存する案。

実装は簡単である。

しかし、カテゴリ名の揺れ、表示順、アイコン管理が難しくなる。

また、カテゴリごとの状態を管理しにくい。

そのため採用しない。

### Use AnswerCategory without AnswerSlot

`Answer` を `Submission` と `AnswerCategory` に直接紐づける案。

構造は比較的シンプルである。

しかし、回答がまだ存在しないカテゴリの状態を表現しにくい。

たとえば、衣装カテゴリが「判定中」だが回答はまだない、という状態を自然に持てない。

そのため採用しない。

### Allow only one Answer per category

1つの案件とカテゴリに対して、1つの回答だけを許可する案。

実装は単純である。

しかし、VRChatのスクリーンショットには複数人が写ることがある。

また、1人のアバターにも複数の衣装、髪型、アクセサリ、小物などが含まれることがある。

そのため、1カテゴリ1回答では実際の判定対象を十分に表現できない。

採用しない。

### Use a ProcessingStatus table

回答状態を `processing_statuses` のようなテーブルで管理する案。

将来的に状態を自由に増やせる利点がある。

しかし、MVPでは状態が以下の5つに固定されている。

- 判定キュー待ち
- 判定中
- 判定不能
- 回答済み
- 対象外

固定値で十分なため、テーブル化せず enum とする。

### Use Case as a model name

ユーザー向けの概念に合わせて `Case` モデルを使う案。

しかし、Rubyの `case` 構文と紛らわしい。

また、内部モデルはすでに `Submission` とする方針である。

そのため採用しない。

## Security and Privacy Considerations

回答には、外部URLや人物に関する情報が含まれる可能性がある。

そのため、公開画面に表示する回答は、公開して問題ない情報に限定する。

管理画面の内部メモやメタデータ候補は公開しない。

回答URLには、晒し、個人情報、または不適切なリンクが含まれないようにする。

不適切な回答は、Administratorが削除できるようにする。

複数の `model` ロールユーザーが同じカテゴリに回答できるため、将来的には回答の競合、誤回答、荒らし、重複回答への対策を検討する。

活動ログやポイント付与の詳細は、別ADRで扱う。

## Future Considerations

将来的に以下を検討できる。

- 回答承認フロー
- 回答の公開・非公開制御
- 代表回答の指定
- 回答履歴
- 回答差し戻し
- 回答品質レビュー
- 重複回答の統合
- 回答の表示順管理
- カテゴリ追加・削除の管理画面
- カテゴリごとの担当者割り当て
- カテゴリごとのポイント付与
- クリエイター本人による回答補足
- 外部URLの安全性チェック
- 回答候補から回答への採用フロー

ただし、MVPでは以下を採用する。

- `AnswerCategory`
- `AnswerSlot`
- `Answer`
- 回答枠ごとの5状態
- 初期カテゴリ5種類
- 同じカテゴリ内の複数回答
- 回答は人間が作成する
