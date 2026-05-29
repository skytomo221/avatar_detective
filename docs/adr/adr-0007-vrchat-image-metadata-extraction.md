# ADR-0007: VRChat Image Metadata Extraction

## Status

Accepted

## Context

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、人間が画像を確認して推定結果を回答するRailsアプリケーションである。

公開URLは `/cases/:uuid` とし、内部実装上の中心モデルは `Submission` とする。

投稿できる画像形式は、JPEGとPNGのみに限定する。

案件には画像が1枚紐づく。

画像は保存前に検証し、圧縮前にメタデータを抽出し、その後に圧縮済み画像としてActive Storageへ保存する。

VRChatで撮影された画像には、撮影者やワールドなどのメタデータが含まれている場合がある。

このメタデータは、判定作業における有用な手がかりになる。

一方で、メタデータにはVRChatユーザーID、ワールドID、撮影者情報など、公開画面にそのまま表示すべきではない情報が含まれる可能性がある。

また、メタデータはあくまで画像に付属する情報であり、画像内に写っているアバター、衣装、被写体を直接保証するものではない。

特に、アバター、衣装、被写体は、VRChat画像メタデータだけでは判定できない場合が多い。

このサービスでは画像内容の判定にAI・機械学習モデルを使わない。

したがって、メタデータ抽出はAI画像判定ではなく、画像ファイルに含まれる既存情報を読み取る非AIの補助処理として扱う。

## Decision

画像メタデータは、画像圧縮前に抽出する。

抽出したメタデータは、最終回答ではなく回答候補として扱う。

メタデータから得られた情報だけで、自動的に `Answer` を作成しない。

メタデータから得られた情報だけで、自動的に `AnswerSlot.status` を `answered` にしない。

`model` ロールのユーザーがメタデータ候補を確認し、必要に応じて採用、修正、または無視する。

メタデータ抽出結果は `SubmissionMetadata` に保存する。

メタデータから作成した回答候補は `MetadataCandidate` に保存する。

`MetadataCandidate` は `AnswerSlot` に紐づける。

中心構造は以下とする。

```txt
Submission
  ├─ SubmissionMetadata
  └─ AnswerSlot
       ├─ MetadataCandidate[]
       └─ Answer[]
```

メタデータ由来の候補は、主に以下の回答カテゴリに紐づける。

- 撮影者
- ワールド

アバター、被写体、衣装については、メタデータから直接回答できる前提にしない。

これらは原則として、人間の `model` ロールユーザーが画像や既知情報をもとに推定する。

## Extraction Timing

メタデータ抽出は、画像圧縮より前に行う。

投稿時の処理順序は以下とする。

```txt
画像アップロード
  ↓
一時ファイルに保存
  ↓
画像検証
  ↓
圧縮前画像からメタデータ抽出
  ↓
SubmissionMetadata作成
  ↓
AnswerSlot作成
  ↓
MetadataCandidate作成
  ↓
画像圧縮
  ↓
圧縮済み画像をActive Storageへ保存
  ↓
一時ファイルの元画像を即削除
```

この順序にする理由は、画像圧縮や最適化処理によってメタデータが失われる可能性があるためである。

圧縮前の元画像は、永続保存しない。

元画像は一時ファイルとしてのみ扱い、メタデータ抽出、圧縮、圧縮済み画像の保存が完了したら即削除する。

## SubmissionMetadata

`SubmissionMetadata` は、1つの `Submission` に対して1件作成する。

`submission_metadata` テーブルは以下のカラムを持つ。

- `id`
- `submission_id`
- `extractor_name`
- `extractor_version`
- `raw_metadata`
- `has_vrchat_metadata`
- `vrchat_author_name`
- `vrchat_author_id`
- `vrchat_world_name`
- `vrchat_world_id`
- `captured_at`
- `extracted_at`
- `created_at`
- `updated_at`

`raw_metadata` はJSONとして保存する。

PostgreSQLでは `jsonb` を使う。

`raw_metadata` には、抽出ツールが返した生メタデータを保存する。

ただし、生メタデータは公開画面には表示しない。

`has_vrchat_metadata` は、VRChat由来と判断できるメタデータが見つかったかどうかを表す。

`vrchat_author_name` は、撮影者名または作者名として抽出できた値を保存する。

`vrchat_author_id` は、撮影者または作者を識別するIDとして抽出できた値を保存する。

`vrchat_world_name` は、ワールド名として抽出できた値を保存する。

`vrchat_world_id` は、ワールドIDとして抽出できた値を保存する。

`captured_at` は、撮影日時として抽出できた値を保存する。

`extracted_at` は、アプリケーションがメタデータ抽出を実行した時刻を保存する。

## SubmissionMetadata Model

モデル関連は以下とする。

```rb
class Submission < ApplicationRecord
  has_one :submission_metadata, dependent: :destroy
end
```

```rb
class SubmissionMetadata < ApplicationRecord
  belongs_to :submission

  validates :extractor_name, presence: true
  validates :raw_metadata, presence: true
  validates :extracted_at, presence: true
end
```

## SubmissionMetadata Migration

migrationの概念例は以下とする。

```rb
class CreateSubmissionMetadata < ActiveRecord::Migration[8.0]
  def change
    create_table :submission_metadata do |t|
      t.references :submission, null: false, foreign_key: true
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

    add_index :submission_metadata, :vrchat_author_id
    add_index :submission_metadata, :vrchat_world_id
  end
end
```

## MetadataCandidate

`MetadataCandidate` は、メタデータから生成された回答候補を表す。

`MetadataCandidate` は最終回答ではない。

`MetadataCandidate` は `AnswerSlot` に紐づける。

`metadata_candidates` テーブルは以下のカラムを持つ。

- `id`
- `answer_slot_id`
- `source`
- `name`
- `url`
- `external_id`
- `confidence`
- `raw_key`
- `raw_value`
- `note`
- `created_at`
- `updated_at`

`answer_slot_id` は、候補が属する回答枠を表す。

`source` は候補の出所を表す。

`name` は候補名である。

`url` は候補に関連するURLである。

`external_id` はVRChatユーザーIDやワールドIDなど、外部サービス上の識別子を保存する。

`confidence` は候補としての確度を表す任意の数値である。

`raw_key` は候補生成に使ったメタデータのキーを保存する。

`raw_value` は候補生成に使ったメタデータの値を保存する。

`note` は内部メモである。

## MetadataCandidate Source

`MetadataCandidate.source` はRails enumで管理する。

MVPでは以下を定義する。

```rb
class MetadataCandidate < ApplicationRecord
  enum :source, {
    vrchat_metadata: 0,
    filename: 1,
    manual: 2,
    other: 3
  }
end
```

MVPでは、主に `vrchat_metadata` を使う。

`filename` は、将来的にファイル名から日時やワールド名らしき情報を拾う場合に使う。

`manual` は、管理画面で手動追加された候補に使う。

`other` は、その他の非AI補助情報に使う。

## MetadataCandidate Model

モデル関連は以下とする。

```rb
class AnswerSlot < ApplicationRecord
  has_many :metadata_candidates, dependent: :destroy
end
```

```rb
class MetadataCandidate < ApplicationRecord
  belongs_to :answer_slot

  enum :source, {
    vrchat_metadata: 0,
    filename: 1,
    manual: 2,
    other: 3
  }

  validates :source, presence: true
end
```

## MetadataCandidate Migration

migrationの概念例は以下とする。

```rb
class CreateMetadataCandidates < ActiveRecord::Migration[8.0]
  def change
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
  end
end
```

## Candidate Generation

メタデータから候補を作成できる場合は、対応する `AnswerSlot` に `MetadataCandidate` を作成する。

MVPでは、主に以下の候補を生成する。

```txt
VRChat撮影者情報 → 撮影者カテゴリのMetadataCandidate
VRChatワールド情報 → ワールドカテゴリのMetadataCandidate
```

候補生成では、カテゴリ名を直接文字列で決め打ちしすぎない。

実装上は、`AnswerCategory` の初期データから対応するカテゴリを探し、そのカテゴリに対応する `AnswerSlot` を使う。

概念例は以下とする。

```rb
class MetadataCandidateBuilder
  def initialize(submission)
    @submission = submission
    @metadata = submission.submission_metadata
  end

  def call
    return unless @metadata

    create_author_candidate
    create_world_candidate
  end

  private

  def create_author_candidate
    return if @metadata.vrchat_author_name.blank? && @metadata.vrchat_author_id.blank?

    slot = answer_slot_for("撮影者")

    slot.metadata_candidates.create!(
      source: :vrchat_metadata,
      name: @metadata.vrchat_author_name,
      external_id: @metadata.vrchat_author_id,
      confidence: 95,
      raw_key: "vrchat_author_name / vrchat_author_id",
      raw_value: {
        name: @metadata.vrchat_author_name,
        id: @metadata.vrchat_author_id
      }.to_json
    )
  end

  def create_world_candidate
    return if @metadata.vrchat_world_name.blank? && @metadata.vrchat_world_id.blank?

    slot = answer_slot_for("ワールド")

    slot.metadata_candidates.create!(
      source: :vrchat_metadata,
      name: @metadata.vrchat_world_name,
      external_id: @metadata.vrchat_world_id,
      confidence: 95,
      raw_key: "vrchat_world_name / vrchat_world_id",
      raw_value: {
        name: @metadata.vrchat_world_name,
        id: @metadata.vrchat_world_id
      }.to_json
    )
  end

  def answer_slot_for(category_name)
    @submission.answer_slots.joins(:answer_category).find_by!(
      answer_category: { name: category_name }
    )
  end
end
```

この実装例は方針を示すものであり、実際の実装ではカテゴリの識別子を安定化させてもよい。

## Candidate Adoption

`MetadataCandidate` は、`model` ロールのユーザーが確認してから `Answer` に採用する。

候補を採用する場合は、候補の値をもとに `Answer` を作成する。

候補採用後、対象の `AnswerSlot.status` を `answered` にする。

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

  ActivityLog.create!(
    actor: current_user,
    subject: answer,
    action: "metadata_candidate.adopted",
    metadata: {
      metadata_candidate_id: candidate.id,
      answer_slot_id: candidate.answer_slot_id
    }
  )
end
```

活動ログの詳細なテーブル設計は別ADRで扱う。

このADRでは、候補採用が活動ログの対象であることだけを決定する。

## Extractor

メタデータ抽出処理は、Controllerに直接書かず、サービスオブジェクトに分離する。

サービス名は以下を想定する。

```txt
ImageMetadataExtractor
```

抽出ツールとしては、MVPではExifToolなどの外部コマンドを使ってよい。

ただし、アプリケーション側では特定ツールに依存しすぎないように、抽出結果を `SubmissionMetadata` の正規化済みカラムへ詰め替える。

概念例は以下とする。

```rb
class ImageMetadataExtractor
  def initialize(file_path:)
    @file_path = file_path
  end

  def call
    raw = read_metadata

    {
      raw_metadata: raw,
      has_vrchat_metadata: vrchat_metadata?(raw),
      vrchat_author_name: find_value(raw, "Author", "Artist", "Creator"),
      vrchat_author_id: find_value(raw, "AuthorID", "VrcAuthorID", "vrc:AuthorID"),
      vrchat_world_name: find_value(raw, "WorldDisplayName", "VrcWorldDisplayName", "vrc:WorldDisplayName"),
      vrchat_world_id: find_value(raw, "WorldID", "VrcWorldID", "vrc:WorldID"),
      captured_at: parse_time(find_value(raw, "DateTimeOriginal", "CreateDate"))
    }
  end

  private

  def read_metadata
    # ExifToolなどを使ってJSONとして読み取る。
  end

  def vrchat_metadata?(raw)
    find_value(raw, "AuthorID", "VrcAuthorID", "vrc:AuthorID").present? ||
      find_value(raw, "WorldID", "VrcWorldID", "vrc:WorldID").present?
  end

  def find_value(raw, *keys)
    keys.lazy.map { |key| raw[key] }.find(&:present?)
  end

  def parse_time(value)
    return nil if value.blank?

    Time.zone.parse(value)
  rescue ArgumentError
    nil
  end
end
```

キー名は、実際に取得できるメタデータに合わせて調整する。

MVPでは、抽出できないフィールドがあっても投稿を失敗させない。

## Failure Handling

メタデータ抽出に失敗しても、画像投稿自体は失敗させない。

理由は、メタデータがない画像や、VRChat外で加工された画像も投稿される可能性があるためである。

メタデータ抽出に失敗した場合は、以下のように扱う。

- `SubmissionMetadata` は作成してよい
- `raw_metadata` は空オブジェクトにする
- `has_vrchat_metadata` は `false` にする
- `MetadataCandidate` は作成しない
- 管理画面では「メタデータ候補なし」と表示する

抽出ツールが異常終了した場合は、ログに記録する。

ただし、未ログイン利用者向けには詳細なエラーを表示しない。

## Public Display

公開画面では、生メタデータを表示しない。

公開画面では、`MetadataCandidate` も表示しない。

公開画面に表示するのは、`model` ロールユーザーが作成した公開可能な `Answer` のみとする。

理由は、メタデータにはVRChatユーザーIDやワールドIDなど、公開に慎重であるべき情報が含まれる可能性があるためである。

また、メタデータ候補は最終回答ではないため、公開すると誤解を招く可能性がある。

## Admin Display

管理画面では、`SubmissionMetadata` と `MetadataCandidate` を確認できる。

管理画面では、回答枠ごとに以下を表示する。

- メタデータ候補名
- 外部ID
- 候補の出所
- 確信度
- 候補生成に使ったキー
- 候補生成に使った値
- 候補を回答に採用するボタン
- 候補を無視する操作

管理画面では、生メタデータを確認できてもよい。

ただし、生メタデータは内部情報として扱い、公開画面には表示しない。

## Privacy and Safety

メタデータには、公開画面に出すべきではない情報が含まれる可能性がある。

そのため、`raw_metadata` は管理画面限定で扱う。

`vrchat_author_id` や `vrchat_world_id` も、公開画面にそのまま出さない。

撮影者やワールド情報を公開回答として表示する場合は、`model` ロールユーザーが確認し、`Answer` として作成したものだけを表示する。

NSFW画像や不適切画像については、メタデータ抽出結果にかかわらず、`model` または `administrator` が削除できるようにする。

## Non-AI Position

メタデータ抽出は、画像内容をAIで判定する処理ではない。

このサービスでは、画像に写っているアバター、衣装、被写体などをAI・機械学習モデルで判定しない。

メタデータ抽出は、画像ファイルに既に含まれている情報を読み取る非AIの補助処理である。

そのため、メタデータ抽出から候補を作成しても、画像AI判定を行ったことにはしない。

## Rationale

VRChat画像メタデータは、撮影者やワールドなどを推定するうえで強い手がかりになる場合がある。

一方で、メタデータは万能ではない。

アバター、衣装、被写体を直接特定できるとは限らない。

また、画像が加工されていたり、再保存されていたり、SNSやチャットアプリを経由していたりすると、メタデータが失われている場合がある。

そのため、メタデータは回答ではなく候補として扱う。

候補を最終回答にするかどうかは、人間の `model` ロールユーザーが判断する。

この方針により、メタデータの有用性を活かしつつ、誤回答やプライバシー上の問題を避けやすくなる。

## Consequences

### Positive

- VRChat画像に含まれる手がかりを判定補助に使える
- 撮影者やワールドの候補を自動で提示できる
- 画像圧縮前に抽出するため、メタデータ消失前に情報を保存できる
- メタデータを最終回答ではなく候補として扱える
- 公開画面に生メタデータを出さずに済む
- アバターや衣装の判定を人間の判断として維持できる
- AI画像判定を使わない方針と両立できる

### Negative

- `SubmissionMetadata` と `MetadataCandidate` のテーブルが増える
- メタデータ抽出ツールへの依存が発生する
- 抽出結果のキー名揺れに対応する必要がある
- メタデータがない画像では候補を作れない
- 候補を採用するための管理画面UIが必要になる

### Neutral

- MVPでは撮影者とワールドの候補生成を中心にする
- アバター、被写体、衣装は人力推定を基本とする
- メタデータ抽出に失敗しても投稿自体は継続する
- 将来的に候補生成ロジックを拡張してもよい
- ただし、画像内容のAI判定は追加しない

## Alternatives Considered

### Do Not Extract Metadata

メタデータを一切抽出しない案。

実装は単純である。

しかし、VRChat画像に含まれる撮影者やワールド情報を判定補助に使えなくなる。

有用な情報を捨てることになるため採用しない。

### Store Metadata Only in Raw JSON

抽出結果を `raw_metadata` だけに保存する案。

実装は比較的簡単である。

しかし、撮影者IDやワールドIDで検索したり、候補を作成したりしにくい。

そのため、`raw_metadata` に加えて正規化済みカラムも持たせる。

### Automatically Create Answers from Metadata

メタデータから直接 `Answer` を作成する案。

ワールドや撮影者については自動化しやすい場合がある。

しかし、メタデータは最終回答ではなく、公開してよいかどうかも人間が確認すべきである。

また、メタデータ由来の候補を自動回答にすると、ユーザーに「機械が判定した」と誤解されやすい。

そのため採用しない。

### Display Metadata Candidates Publicly

メタデータ候補を公開案件ページに表示する案。

ユーザーに早く情報を見せられる利点がある。

しかし、候補は未確認情報であり、VRChatユーザーIDなどの内部情報を含む可能性がある。

そのため採用しない。

### Use AI Image Recognition for Metadata-Like Candidates

画像内容からAIでアバターや衣装候補を出す案。

候補提示の自動化には有利かもしれない。

しかし、このサービスでは画像内容の判定にAI・機械学習モデルを使わない方針である。

また、VRChatクリエイターの中にはAI利用に強い抵抗感を持つ人もいる。

そのため採用しない。

## Security and Privacy Considerations

`raw_metadata` には、公開に慎重であるべき情報が含まれる可能性がある。

そのため、公開画面では `raw_metadata` を表示しない。

`MetadataCandidate` も公開画面には表示しない。

`vrchat_author_id` や `vrchat_world_id` は、管理画面限定の情報として扱う。

管理画面にアクセスできるのは、信頼できる `model` ロールユーザーと `administrator` ロールユーザーに限定する。

メタデータ抽出エラーの詳細は、未ログイン利用者に表示しない。

抽出処理に外部コマンドを使う場合は、アップロードファイルのパスや引数の扱いに注意し、シェルインジェクションを避ける。

## Future Considerations

将来的に以下を検討できる。

- メタデータキーの対応表管理
- メタデータ候補の採用ログ
- メタデータ候補の無視ログ
- 手動候補追加
- ファイル名由来の候補生成
- 撮影日時の候補表示
- ワールドIDから公開URLを組み立てる補助
- 撮影者候補の公開可否制御
- クリエイター本人による補足情報提供
- メタデータ抽出失敗率の監視
- 抽出ツールの差し替え
- 管理画面でのraw metadata折りたたみ表示

ただし、MVPでは以下を採用する。

- 圧縮前にメタデータ抽出する
- `SubmissionMetadata` に抽出結果を保存する
- `MetadataCandidate` に回答候補を保存する
- 候補は `AnswerSlot` に紐づける
- 候補から自動回答しない
- 公開画面に生メタデータや候補を表示しない
- 撮影者とワールドの候補生成を中心にする
- アバター、被写体、衣装は人力推定を基本とする
