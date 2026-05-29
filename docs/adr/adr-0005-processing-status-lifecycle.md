# ADR-0005: Processing Status Lifecycle

## Status

Accepted

## Context

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、人間が画像を確認して推定結果を回答するRailsアプリケーションである。

公開URLは `/cases/:uuid` とし、内部実装上の中心モデルは `Submission` とする。

1つの `Submission` には、アバター、被写体、撮影者、ワールド、衣装など、複数の回答カテゴリが存在する。

回答カテゴリごとの状態は `AnswerSlot` で管理する。

1つの `AnswerSlot` は、1つの案件における1つの回答カテゴリの判定状態を表す。

また、1つの `AnswerSlot` には複数の `Answer` を作成できる。

たとえば、1枚の画像に2人以上のアバターが写っている場合、同じ「アバター」カテゴリに複数の回答が必要になる。

同様に、衣装カテゴリでは、上着、靴、アクセサリなど複数の回答が必要になる場合がある。

そのため、処理状態は案件全体だけではなく、カテゴリごとの回答枠単位で管理する必要がある。

また、このサービスの判定作業はAIではなく、人間の `model` ロールユーザーが行う。

そのため、状態名は「AI処理中」ではなく、人間による判定作業の流れを表すものにする。

## Decision

処理状態は、以下の5つに統一する。

```txt
queued     → 判定キュー待ち
processing → 判定中
unknown    → 判定不能
answered   → 回答済み
skipped    → 対象外
```

これらの状態は、主に `AnswerSlot.status` で使う。

`AnswerSlot.status` をカテゴリ別判定状態の正とする。

`Submission.status` は案件全体の大まかな状態を表すが、独立した状態機械としては扱わない。

`Submission.status` は、紐づく `AnswerSlot.status` から集約される派生状態またはキャッシュとして扱う。

つまり、案件全体の進行状態は `AnswerSlot` 群から判断する。

`Submission.status` を直接人間が自由に変更する運用は避ける。

## Status Definitions

### queued

判定キュー待ち。

`model` ロールのユーザーによる判定作業を待っている状態である。

案件作成直後の `AnswerSlot` は、原則として `queued` にする。

メタデータ候補が存在する場合でも、自動的に `answered` にはしない。

理由は、メタデータは回答候補であり、最終回答ではないためである。

### processing

判定中。

`model` ロールのユーザーが、その回答枠を確認・調査している状態である。

この状態では、担当者を `assigned_to_id` に入れてもよい。

ただし、MVPでは担当者固定を必須にしない。

### unknown

判定不能。

画像が不鮮明である、大きく改変されている、情報が不足している、非公開情報であるなどの理由により、回答できない状態である。

この状態では、必ずしも `Answer` を作成しない。

可能であれば、`note` に判定不能理由を記録する。

### answered

回答済み。

1件以上の `Answer` が作成された状態である。

ただし、`answered` になった後も、同じ `AnswerSlot` に追加の `Answer` を作成してよい。

これは、同じカテゴリ内に複数人・複数衣装・複数候補が存在する場合に対応するためである。

### skipped

対象外。

その回答カテゴリが、この案件では判定対象外である状態である。

たとえば、衣装が写っていない画像では、衣装カテゴリを `skipped` にできる。

この状態では、通常 `Answer` は作成しない。

可能であれば、`note` に対象外理由を記録する。

## AnswerSlot Status

`AnswerSlot.status` は、カテゴリ別判定状態の正とする。

Rails enum としては以下のように定義する。

```rb
class AnswerSlot < ApplicationRecord
  enum :status, {
    queued: 0,
    processing: 1,
    unknown: 2,
    answered: 3,
    skipped: 4
  }
end
```

`AnswerSlot` は以下のような状態を表す。

```txt
案件A / アバター: 判定中
案件A / 被写体: 判定キュー待ち
案件A / 撮影者: 回答済み
案件A / ワールド: 回答済み
案件A / 衣装: 判定不能
```

## Submission Status

`Submission.status` は案件全体の大まかな状態を表す。

ただし、`Submission.status` はカテゴリ別状態の正ではない。

カテゴリ別の状態は `AnswerSlot.status` を正とする。

`Submission.status` は、一覧表示や絞り込みのための集約状態として使う。

`Submission.status` も同じ5状態を使う。

```rb
class Submission < ApplicationRecord
  enum :status, {
    queued: 0,
    processing: 1,
    unknown: 2,
    answered: 3,
    skipped: 4
  }
end
```

## Submission Status Aggregation

`Submission.status` は、紐づく `AnswerSlot` の状態から集約する。

集約ルールは以下とする。

1. 1つ以上の `AnswerSlot` が `processing` の場合、`Submission.status` は `processing`
2. 1つ以上の `AnswerSlot` が `queued` の場合、`Submission.status` は `queued`
3. すべての `AnswerSlot` が `skipped` の場合、`Submission.status` は `skipped`
4. 1つ以上の `AnswerSlot` が `answered` の場合、`Submission.status` は `answered`
5. それ以外で、すべての未対象外枠が `unknown` の場合、`Submission.status` は `unknown`

この集約により、未処理の回答枠が残っている案件は `queued` として扱われる。

一部の回答枠が回答済みであっても、まだ判定キュー待ちの枠が残っている場合、案件全体としては `queued` になる。

すべての回答枠が `answered`、`unknown`、`skipped` のいずれかになった場合、その案件は実質的に完了状態である。

完了時刻は `completed_at` に保存してよい。

## Terminal Statuses

`AnswerSlot` における終端状態は以下である。

```txt
unknown
answered
skipped
```

これらは、その回答枠について判定作業が一旦終わった状態を表す。

ただし、終端状態から再調査に戻すことは許可する。

理由は、後から新しい情報が出る場合や、別のModelが追加回答する場合があるためである。

## State Transitions

基本的な状態遷移は以下とする。

```txt
queued -> processing
queued -> answered
queued -> unknown
queued -> skipped

processing -> answered
processing -> unknown
processing -> skipped
processing -> queued

unknown -> processing
unknown -> answered
unknown -> skipped

answered -> processing
answered -> unknown
answered -> skipped

skipped -> processing
skipped -> answered
skipped -> unknown
```

### queued -> processing

Modelが判定作業を開始した状態。

このとき、必要に応じて `assigned_to_id` と `processing_started_at` を設定する。

### queued -> answered

Modelがキュー待ち状態から直接回答した状態。

小さい案件や、メタデータ候補を採用してすぐ回答する場合に使える。

### queued -> unknown

判定前に、明らかに判定不能と判断した状態。

例として、画像が壊れている、不鮮明すぎる、対象が写っていないなどがある。

### queued -> skipped

そのカテゴリが最初から対象外であると判断した状態。

### processing -> answered

調査の結果、回答を作成した状態。

この遷移では、原則として1件以上の `Answer` が存在する必要がある。

### processing -> unknown

調査したが判定不能だった状態。

可能であれば、`note` に理由を記録する。

### processing -> skipped

調査した結果、そのカテゴリが対象外だった状態。

### processing -> queued

作業を中断し、キューに戻す状態。

担当者が作業を継続できない場合や、担当を解除する場合に使う。

この遷移では、必要に応じて `assigned_to_id` を解除してよい。

### unknown -> processing

判定不能だった枠を再調査する状態。

後から情報が追加された場合に使う。

### unknown -> answered

判定不能だった枠に回答できる情報が追加され、回答を作成した状態。

### unknown -> skipped

判定不能ではなく、実際には対象外だったと修正する状態。

### answered -> processing

回答済みの枠を再調査する状態。

誤回答の疑い、追加調査、回答の競合整理などで使う。

既存の `Answer` は原則として削除せず、必要に応じて管理者が編集・削除・非公開化する。

### answered -> unknown

回答済みだったが、回答の根拠が崩れた、または判定不能と判断し直した状態。

MVPでは `model` でも可能としてよいが、将来的にはAdministrator限定にしてもよい。

### answered -> skipped

回答済みだったが、そのカテゴリが対象外と判断し直された状態。

MVPでは `model` でも可能としてよいが、将来的にはAdministrator限定にしてもよい。

### skipped -> processing

対象外だった枠を再調査する状態。

後から対象が写っていることがわかった場合に使う。

### skipped -> answered

対象外だった枠に対して、直接回答を作成する状態。

### skipped -> unknown

対象外ではなく、判定不能と判断し直す状態。

## Side Effects

状態遷移時には、必要に応じて以下の副作用を発生させる。

### When changing to processing

- `processing_started_at` が空なら現在時刻を入れる
- `assigned_to_id` が空なら現在のModelを入れてよい
- 活動ログに状態変更を記録する

### When creating an Answer

- `Answer` を作成する
- `AnswerSlot.status` を `answered` にする
- `AnswerSlot.answered_at` が空なら現在時刻を入れる
- 回答者を `answered_by_id` に記録する
- 活動ログに回答作成を記録する
- ポイント付与対象にしてよい

ポイント付与の詳細は別ADRで扱う。

### When changing to unknown

- 可能であれば `note` に判定不能理由を記録する
- 活動ログに状態変更を記録する

### When changing to skipped

- 可能であれば `note` に対象外理由を記録する
- 活動ログに状態変更を記録する

### After any AnswerSlot status change

- `Submission.status` を再集約する
- すべての `AnswerSlot` が終端状態なら `Submission.completed_at` を設定する
- 終端状態から再調査に戻った場合は、必要に応じて `Submission.completed_at` を解除する

## Recompute Example

`Submission.status` の再集約は、概念的には以下のように実装する。

```rb
class Submission < ApplicationRecord
  TERMINAL_ANSWER_SLOT_STATUSES = %w[unknown answered skipped].freeze

  def refresh_status_from_answer_slots!
    slots = answer_slots.to_a

    next_status =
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

    all_terminal = slots.all? do |slot|
      TERMINAL_ANSWER_SLOT_STATUSES.include?(slot.status)
    end

    update!(
      status: next_status,
      completed_at: all_terminal ? (completed_at || Time.current) : nil
    )
  end
end
```

この実装例は方針を示すものであり、実際の実装ではトランザクションやロックを考慮する。

## Metadata Candidate Interaction

`MetadataCandidate` は回答候補であり、状態遷移の直接原因にはしない。

VRChat画像メタデータからワールド名や撮影者名の候補が得られた場合でも、`AnswerSlot.status` は自動的に `answered` にはしない。

Modelが候補を採用し、`Answer` を作成した時点で `answered` にする。

候補を見ても判断できない場合は `unknown` にできる。

候補がそのカテゴリに関係ない場合は `skipped` にできる。

## Public Display

公開画面では、内部ステータス名をそのまま表示しない。

以下の表示名に変換する。

```txt
queued     → 判定キュー待ち
processing → 判定中
unknown    → 判定不能
answered   → 回答済み
skipped    → 対象外
```

公開案件ページでは、案件全体の状態とカテゴリ別の状態を表示してよい。

例:

```txt
案件全体: 判定キュー待ち

アバター: 判定中
被写体: 判定キュー待ち
撮影者: 回答済み
ワールド: 回答済み
衣装: 判定不能
```

ただし、公開画面では以下を表示しない。

- 内部メモ
- 生メタデータ
- メタデータ候補の生データ
- 活動ログ
- 回答者向け調査メモ
- 管理者向け状態変更履歴

## Admin Display

管理画面では、`AnswerSlot` ごとの状態を表示する。

ModelまたはAdministratorは、回答枠ごとに状態を変更できる。

管理画面では、以下の情報を表示する。

- カテゴリ名
- 現在の状態
- 担当者
- 判定開始時刻
- 回答完了時刻
- 判定不能理由
- 対象外理由
- 既存回答
- メタデータ候補
- 状態変更操作

状態変更操作は、活動ログに記録する。

## Activity Logging

状態変更は活動ログに記録する。

記録対象の例は以下である。

- `answer_slot.status_changed`
- `answer.created`
- `answer.updated`
- `answer.deleted`
- `metadata_candidate.adopted`
- `answer_slot.assigned`
- `answer_slot.unassigned`

活動ログの詳細なテーブル設計は別ADRで扱う。

このADRでは、状態遷移が活動ログの対象であることだけを決定する。

## Rationale

このサービスでは、1つの案件に複数の回答カテゴリが存在する。

カテゴリごとに判定難易度や進行状態が異なるため、案件全体に1つの状態だけを持たせると、実際の作業状態を正確に表現できない。

たとえば、ワールドは回答済み、撮影者も回答済み、アバターは判定中、衣装は判定不能、被写体は判定キュー待ちという状態がありうる。

そのため、カテゴリごとの状態を `AnswerSlot.status` として管理する。

一方で、案件一覧では大まかな状態で絞り込みたい。

そのため、`Submission.status` は `AnswerSlot.status` から集約される派生状態として持つ。

また、状態名は人間による判定作業を表す表現にする。

このサービスでは画像判定にAIを使わないため、「AI処理中」のような状態名は使わない。

`queued` は、Modelによる判定作業のキューに入っている状態である。

## Consequences

### Positive

- カテゴリごとの判定状態を正確に表現できる
- 「ワールドだけ回答済み」「衣装だけ判定不能」のような状態を扱える
- 案件一覧では集約された `Submission.status` で絞り込みできる
- 状態表示を5種類に統一できる
- AIではなく人間が判定するサービス方針と状態名が一致する
- 状態変更を活動ログに記録しやすい
- 将来的なポイント付与や回答品質レビューに接続しやすい

### Negative

- `AnswerSlot.status` と `Submission.status` の整合性を保つ必要がある
- 状態変更時に再集約処理が必要になる
- 状態遷移が単純な1カラム管理より複雑になる
- 複数のModelが同時に状態変更する場合は競合対策が必要になる

### Neutral

- MVPでは状態を5つに固定する
- 将来的に承認待ちや差し戻しなどの状態を追加してもよい
- ただし、状態追加が必要になるまではenumで管理する
- `Submission.status` は派生状態として扱い、カテゴリごとの正確な状態は `AnswerSlot.status` を見る

## Alternatives Considered

### Use only Submission.status

案件全体に1つだけ `status` を持たせる案。

実装は簡単である。

しかし、カテゴリごとの進行状態を表現できない。

VRChat画像では、ワールドだけ回答済み、アバターだけ判定中、衣装だけ判定不能という状態が自然に発生する。

そのため採用しない。

### Store status directly on Answer

`Answer.status` として状態を管理する案。

しかし、回答がまだ存在しないカテゴリの状態を表現できない。

たとえば、衣装カテゴリが判定中だが、まだ `Answer` は存在しないという状態を扱いにくい。

そのため採用しない。

### Use a ProcessingStatus table

状態を `processing_statuses` テーブルで管理する案。

将来的に状態を自由に追加できる利点がある。

しかし、MVPでは状態が以下の5つに固定されている。

- 判定キュー待ち
- 判定中
- 判定不能
- 回答済み
- 対象外

そのため、テーブル化せず enum として扱う。

### Use separate workflow libraries

AASMなどの状態遷移ライブラリを使う案。

状態遷移を厳密に管理しやすくなる。

しかし、MVPでは状態数が少なく、遷移も単純である。

過剰な依存を避けるため、最初はRails enumとサービスオブジェクトで実装する。

将来的に状態遷移が複雑になった場合は再検討する。

## Security and Privacy Considerations

状態変更は、案件の公開表示や回答表示に影響する。

そのため、未ログイン利用者は状態変更できない。

状態変更できるのは `model` または `administrator` ロールのユーザーに限定する。

状態変更履歴は活動ログに記録する。

公開画面では、状態名は表示してよいが、内部メモや判定不能理由の詳細をそのまま出さない。

判定不能理由や対象外理由には、他人のユーザー名、非公開情報、個人情報に近い内容が含まれる可能性があるためである。

## Future Considerations

将来的に以下を検討できる。

- 状態変更の承認フロー
- 回答差し戻し状態
- レビュー待ち状態
- 担当者ロック
- 一定時間 `processing` のままの回答枠を自動で `queued` に戻す処理
- 状態変更理由の必須化
- 状態変更ごとのポイント付与
- 状態変更履歴の管理画面表示
- 回答品質レビューとの連携
- Punditなどによる細かい権限制御
- 状態遷移ライブラリの導入

ただし、MVPでは以下を採用する。

- `AnswerSlot.status` を状態の正とする
- `Submission.status` は集約状態として扱う
- 状態は5種類に固定する
- 状態はRails enumで管理する
- 状態変更は活動ログに記録する
