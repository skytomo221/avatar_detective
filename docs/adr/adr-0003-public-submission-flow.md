# ADR-0003: Public Submission Flow

## Status

Accepted

## Context

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、人間が画像を確認して推定結果を回答するRailsアプリケーションである。

このサービスでは、一般利用者が気軽に画像を投稿できることを重視する。

そのため、画像を投稿するためにユーザー登録やログインを必須にしない。

一方で、投稿された画像には他人のアバター、ユーザー名、チャット欄、ワールド情報、撮影者情報などが含まれる可能性がある。

また、投稿された画像は管理画面で `model` または `administrator` ロールを持つ人間が確認する。

そのため、公開画面では必要以上の情報を表示せず、案件一覧や検索機能は公開しない。

ユーザー向けのURLは `/cases/:uuid` とする。

内部実装上の中心モデルは `Submission` とするが、ユーザー向けには「案件 / Case」として扱う。

## Decision

未ログイン利用者は、公開画面から画像を投稿して案件を作成できる。

作成された案件にはUUIDを割り振る。

公開案件ページのURLは以下とする。

```txt
/cases/:uuid
```

内部モデルは `Submission` とし、`submissions.uuid` で案件を特定する。

公開側のControllerは `CasesController` とし、内部では `Submission` を扱う。

案件作成時には、以下を行う。

1. 画像を受け取る
2. 画像形式とファイルサイズを検証する
3. `Submission` を作成する
4. UUIDを発行する
5. 回答カテゴリごとの回答枠を作成する
6. 圧縮前の画像からメタデータを抽出する
7. メタデータ由来の回答候補を作成する
8. 画像を圧縮する
9. 圧縮済み画像をActive Storageにattachする
10. 元画像の一時ファイルを削除する
11. `/cases/:uuid` にリダイレクトする

ただし、画像保存、画像圧縮、メタデータ抽出、回答枠の詳細設計は別ADRで扱う。

公開案件ページでは、以下を表示する。

* 圧縮済み画像
* 案件の現在状態
* 公開可能な回答結果
* 回答が推定であることの注意書き

公開案件ページでは、以下を表示しない。

* 生の画像メタデータ
* メタデータ由来の内部候補
* 回答者向け調査メモ
* 活動ログ
* 管理者向け情報
* 非公開にすべきユーザー情報

## Public Routes

公開ルートは以下とする。

```rb
Rails.application.routes.draw do
  root "cases#new"

  resources :cases, only: %i[new create show], param: :uuid
end
```

内部モデルは `Submission` のままにする。

例:

```rb
class CasesController < ApplicationController
  def new
    @submission = Submission.new
  end

  def create
    # 画像検証、メタデータ抽出、圧縮、保存、回答枠作成を行う。
  end

  def show
    @submission = Submission.find_by!(uuid: params[:uuid])
  end
end
```

`Submission#to_param` は `uuid` を返す。

```rb
class Submission < ApplicationRecord
  def to_param
    uuid
  end
end
```

これにより、`case_path(@submission)` が `/cases/:uuid` を生成する。

## Submission Model

`submissions` テーブルは以下のカラムを持つ。

* `id`
* `uuid`
* `submitted_at`
* `completed_at`
* `image_purged_at`
* `image_purge_reason`
* `image_purged_by_id`
* `removed_at`
* `removed_reason`
* `removed_by_id`
* `note`
* `created_at`
* `updated_at`

`uuid` は公開URLに使う。

`id` は内部管理用に使う。

`uuid` は必須かつ一意とする。

MVPでは `submissions.status` は持たない。

カテゴリごとの回答状態は `AnswerSlot.status` 側で管理し、案件全体の表示用状態は `AnswerSlot` 群から算出する。

## UUID

案件URLには連番IDではなくUUIDを使う。

例:

```txt
/cases/550e8400-e29b-41d4-a716-446655440000
```

UUIDを使う理由は、連番IDによる案件URLの推測を避けるためである。

ただし、UUID付きURLは認証ではない。

URLを知っている人は案件ページを閲覧できる。

そのため、公開案件ページに表示する情報は、共有されても問題が起きにくい範囲に制限する。

## Public Submission Form

トップページまたは `/cases/new` には、画像投稿フォームを表示する。

フォームでは、最低限以下を受け付ける。

* 画像ファイル
* 任意の補足メモ

投稿者のログインは不要とする。

投稿者名、メールアドレス、VRChatユーザー名などはMVPでは必須にしない。

理由は、投稿の心理的ハードルを下げるためである。

ただし、将来的に通知機能や投稿者管理が必要になった場合は、投稿者アカウントや連絡先入力を別ADRで検討する。

## Image Validation

投稿できる画像には制限を設ける。

MVPでは以下を許可する。

* PNG
* JPEG

WebP、GIF、BMP、HEIC、AVIF、SVG、動画ファイル、その他の形式はMVPでは受け付けない。

ファイルサイズには上限を設ける。

MVPでは、上限の目安を10MBとする。

画像は1案件につき1枚とする。

複数画像投稿はMVPでは扱わない。

理由は、回答フローと管理画面を単純に保つためである。

## Submission Creation Flow

案件作成時の概念的な流れは以下とする。

```txt
利用者
  ↓
画像投稿フォーム
  ↓
CasesController#create
  ↓
画像検証
  ↓
Submission作成
  ↓
AnswerSlot作成
  ↓
メタデータ抽出
  ↓
メタデータ候補作成
  ↓
画像圧縮
  ↓
Active Storageへattach
  ↓
/cases/:uuid へリダイレクト
```

画像メタデータは圧縮前に抽出する。

理由は、画像圧縮時にメタデータが失われる可能性があるためである。

ただし、メタデータ抽出の詳細は `adr-0007-vrchat-image-metadata-extraction.md` で扱う。

画像圧縮と保存期間の詳細は `adr-0006-image-storage-compression-and-retention.md` で扱う。

回答枠とカテゴリ別ステータスの詳細は別ADRで扱う。

## Public Case Page

公開案件ページは `/cases/:uuid` とする。

このページでは、投稿者やURLを知っている人が案件の状態を確認できる。

表示する内容は以下とする。

* 投稿画像
* 案件ステータス
* 回答カテゴリごとの公開状態
* 回答済みの回答結果
* 推定結果に関する注意書き

回答がまだない場合は、判定待ちであることを表示する。

例:

```txt
この案件は現在、判定待ちです。
探偵が確認するまでお待ちください。
```

一部カテゴリだけ回答済みの場合は、カテゴリごとに状態を表示する。

例:

```txt
アバター: 調査中
被写体: 未回答
撮影者: 回答済み
ワールド: 回答済み
衣装: わからない
```

公開画面では、内部的な `AnswerSlot` や `MetadataCandidate` の詳細はそのまま表示しない。

表示用に整形された状態だけを出す。

## Public Status Display

案件全体の状態は、`Submission#computed_status` のような表示用算出メソッドをもとに表示する。

カテゴリごとの状態は、回答枠の状態をもとに表示する。

公開表示では、内部ステータス名をそのまま出さず、ユーザー向け文言に変換する。

例:

```txt
removed → 削除済み
gone → 画像削除済み
queued → 判定キュー待ち
processing → 判定中
unknown → 判定不能
answered → 回答済み
skipped → 対象外
```

回答枠の状態は以下のように表示する。

```txt
queued → 判定キュー待ち
processing → 判定中
unknown → わからない
answered → 回答済み
skipped → 対象外
```

## Privacy Position

公開案件ページはUUIDを知っている人だけが到達しやすいURLにする。

ただし、URL共有により第三者が閲覧する可能性がある。

そのため、公開案件ページには以下を表示しない。

* VRChatユーザーID
* 生の画像メタデータ
* 管理画面用メモ
* 回答者名
* 活動ログ
* 内部候補
* 管理者向け操作情報

回答結果にURLを含める場合は、公開して問題ないURLに限定する。

不適切なURLや晒しにつながるURLは、管理者が削除できるようにする。

## Abuse Prevention

未ログイン投稿を許可するため、スパムや不適切投稿への対策が必要である。

MVPでは最低限以下を検討する。

* ファイルサイズ制限
* content type検証
* 拡張子だけに依存しない画像検証
* 投稿頻度制限
* IPベースのレート制限
* 不適切投稿を削除する管理機能
* 投稿画面での注意事項表示

投稿画面には、以下の注意を表示する。

* 自分が撮影した画像、または投稿許可のある画像のみ投稿する
* ユーザー名、チャット欄、個人情報が写っている場合は隠す
* 晒し目的や嫌がらせ目的で投稿しない
* NSFW画像を投稿しない
* 回答は推定であり、正確性を保証しない

## Rationale

このサービスでは、画像投稿のハードルを下げることが重要である。

投稿時にユーザー登録を求めると、ネタサービスとしての気軽さが失われる。

そのため、未ログインでも案件作成できる設計にする。

一方で、投稿一覧を公開すると、他人の画像を探索できてしまう。

VRChatのスクリーンショットには、他人のアバターやユーザー名、ワールド情報などが含まれる可能性がある。

そのため、公開側には案件一覧や検索を用意しない。

結果確認にはUUID付きURLを使う。

これにより、投稿者は結果ページを保存・共有できる。

連番IDではなくUUIDを使うことで、第三者が案件URLを機械的に推測しにくくなる。

内部モデル名は `Submission` とする。

理由は、Railsモデルとして `Case` を使うとRubyの `case` 構文と紛らわしく、`AvatarCase` ではアバター以外も推定するサービス方針と合わないためである。

## Consequences

### Positive

* 未ログインで気軽に案件を作成できる
* 連番IDによる案件推測を避けられる
* ユーザー向けには探偵サービスらしい `/cases/:uuid` を使える
* 内部実装では汎用的な `Submission` を維持できる
* アバター以外の推定対象にも対応しやすい
* 公開案件一覧を持たないため、他人の投稿を探索されにくい
* メタデータ抽出や回答枠作成を案件作成フローに組み込める

### Negative

* URLを失うと投稿者が案件ページを再訪しにくい
* UUID付きURLを共有された場合、第三者が閲覧できる
* 未ログイン投稿を許すため、スパムや不適切投稿への対策が必要になる
* 投稿者本人確認はできない
* 投稿者ごとの履歴や通知はMVPでは提供できない

### Neutral

* 将来的に投稿者アカウントを追加してもよい
* 将来的にメール通知やDiscord通知を追加してもよい
* 将来的に複数画像投稿を追加してもよい
* ただし、MVPでは未ログイン単一画像投稿に限定する

## Alternatives Considered

### Use `/submissions/:uuid`

内部モデル名とURLが一致するため実装はわかりやすい。

しかし、ユーザー向けの体験としては「投稿」より「案件 / Case」のほうが探偵サービスの世界観に合っている。

そのため採用しない。

### Use sequential IDs in URLs

例:

```txt
/cases/123
```

URLが短く、実装も簡単である。

しかし、他人の案件URLを推測しやすい。

VRChat画像の性質を考えると、連番IDを公開URLに使うのは避けるべきである。

そのため採用しない。

### Require login before submission

投稿者を識別でき、投稿履歴や通知を提供しやすくなる。

しかし、投稿のハードルが上がる。

MVPでは気軽に使えることを優先するため、採用しない。

### Make all submissions publicly listed

案件を一覧化すれば、他の人が回答しやすくなる可能性がある。

しかし、他人の画像を探索・閲覧できてしまうリスクが高い。

このサービスでは画像の扱いを慎重にする必要があるため、公開一覧は採用しない。

## Future Considerations

将来的に以下を検討できる。

* 投稿者アカウント
* 投稿者向けマイページ
* 結果通知
* 案件URL再発行
* 複数画像投稿
* 投稿削除リクエスト
* 投稿者による補足情報追加
* クリエイター本人による情報提供
* 公開範囲の選択
* レート制限の強化
* CAPTCHA導入
* 通報機能

ただし、MVPでは以下を採用する。

* 未ログイン投稿
* 1案件1画像
* UUID付き限定公開URL
* 公開案件一覧なし
* 内部モデルは `Submission`
* 公開URLは `/cases/:uuid`
