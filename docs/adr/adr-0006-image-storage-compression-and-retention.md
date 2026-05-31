# ADR-0006: Image Storage, Compression, and Retention

## Status

Accepted

## Context

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、人間が画像を確認して推定結果を回答するRailsアプリケーションである。

公開URLは `/cases/:uuid` とし、内部実装上の中心モデルは `Submission` とする。

案件には画像が1枚紐づく。

画像は、未ログイン利用者によって公開画面から投稿される。

投稿された画像は、管理画面で `model` または `administrator` ロールのユーザーが確認し、カテゴリごとに回答する。

投稿画像には、以下のような情報が含まれる可能性がある。

- 他人のアバター
- 他人のユーザー名
- チャット欄
- ワールド情報
- 撮影者情報
- VRChat画像メタデータ
- 個人情報に近い情報
- 意図せず写り込んだ情報
- NSFW画像

そのため、画像の保存期間、保存方法、圧縮、削除方針を明確にする必要がある。

また、VRChatで撮影された画像には、撮影者やワールドなどのメタデータが含まれている場合がある。

画像圧縮やメタデータ削除の前に、必要なメタデータを抽出して回答候補として保存する必要がある。

## Decision

画像はRailsのActive Storageで管理する。

`Submission` は1枚の画像を持つ。

```rb
class Submission < ApplicationRecord
  has_one_attached :image
end
```

投稿できる画像形式は、JPEGとPNGのみに限定する。

WebP、GIF、BMP、HEIC、AVIF、SVG、動画ファイル、その他の形式は受け付けない。

投稿時には、以下の順序で処理する。

```txt
画像アップロード
  ↓
一時ファイルに保存
  ↓
画像検証
  ↓
圧縮前画像からメタデータ抽出
  ↓
メタデータ候補作成
  ↓
画像圧縮
  ↓
必要に応じてメタデータを除去
  ↓
Active Storageへ保存
  ↓
Submissionに添付
  ↓
一時ファイルの元画像を即削除
```

圧縮前の元画像は、永続保存しない。

元画像は一時ファイルとしてのみ扱い、メタデータ抽出、画像圧縮、圧縮済み画像の保存が完了したら即削除する。

永続保存するのは、圧縮済み画像のみとする。

画像メタデータは、圧縮前に抽出し、必要な情報だけをDBに保存する。

画像ファイル本体は、案件完了後1週間で削除する。

案件完了後1週間の保存対象は、元画像ではなく圧縮済み画像である。

案件が再調査に戻った場合、完了時刻をリセットし、画像削除予定を延長する。

画像削除後に `/cases/:uuid` へアクセスされた場合は、HTTP `410 Gone` を返す。

HTTP `401 Unauthorized` ではなく、削除済みリソースを表す `410 Gone` を使う。

`401` は認証失敗を表す `Unauthorized` であり、削除済みリソースには使わない。

`Submission`、`AnswerSlot`、`Answer`、`SubmissionMetadata`、`MetadataCandidate`、`ActivityLog`、`PointTransaction` などのDBレコードは、画像削除後も内部的には残してよい。

ただし、公開案件ページは画像削除後に回答結果を表示せず、`410 Gone` として扱う。

## Storage

画像保存にはActive Storageを使う。

MVPでは、保存先は環境に応じて切り替える。

開発環境ではローカルディスクを使う。

本番環境では、S3互換ストレージなどの外部オブジェクトストレージを使えるようにする。

Active Storageを使う理由は以下である。

- Rails標準の添付ファイル管理を使える
- 開発環境と本番環境で保存先を切り替えやすい
- `purge_later` による非同期削除ができる
- 将来的にCDNや外部ストレージへ移行しやすい
- `Submission` と画像の関連をRails標準の形で表現できる

## Uploaded Image Constraints

MVPでは、1案件につき画像は1枚とする。

複数画像投稿は扱わない。

理由は、回答フロー、メタデータ抽出、管理画面、画像削除処理を単純に保つためである。

投稿できる画像形式は以下のみに限定する。

- JPEG
- PNG

以下は受け付けない。

- WebP
- GIF
- BMP
- HEIC
- AVIF
- SVG
- 動画ファイル
- その他の形式

ファイルサイズには上限を設ける。

MVPでは、上限の目安を10MBとする。

ただし、この値は運用しながら調整してよい。

画像検証では、拡張子だけに依存しない。

content type、ファイルヘッダ、画像として読み込めるかどうかを確認する。

SVGは画像のように見えるが、スクリプトや外部参照を含む可能性があるため受け付けない。

## Compression

投稿画像は、保存前に圧縮する。

圧縮の目的は以下である。

- 保存容量を削減する
- 転送量を削減する
- 公開案件ページの表示を軽くする
- 管理画面での画像表示を軽くする
- 不要なメタデータを公開画像から取り除く

PNG画像は `pngquant` で圧縮する。

JPEG画像は、MVPではそのまま保存してもよい。

ただし、必要に応じて後から `image_processing`、libvips、ImageMagickなどを使ってJPEG圧縮処理を追加する。

MVPでは以下の方針とする。

```txt
PNG  → pngquantで圧縮
JPEG → そのまま保存、または軽量な再圧縮
```

WebPやAVIFへの変換はMVPでは行わない。

理由は、対応形式をJPEGとPNGに絞ることで、画像検証、メタデータ抽出、圧縮、削除処理を単純に保つためである。

## Metadata Extraction Order

画像メタデータは、圧縮前に抽出する。

理由は、圧縮処理によってメタデータが失われる可能性があるためである。

特に、PNG圧縮や最適化処理では、任意チャンクやメタデータが削除される場合がある。

そのため、投稿フローでは必ず以下の順序にする。

```txt
メタデータ抽出
  ↓
メタデータ候補作成
  ↓
画像圧縮
  ↓
Active Storageへ保存
```

メタデータ抽出の詳細は、`adr-0007-vrchat-image-metadata-extraction.md` で扱う。

このADRでは、画像圧縮より前にメタデータ抽出を行うことだけを決定する。

## Original Image Handling

圧縮前の元画像は、永続保存しない。

元画像は一時ファイルとして扱う。

一時ファイルは、以下の処理が終わったら即削除する。

- 画像検証
- メタデータ抽出
- メタデータ候補生成
- 画像圧縮
- 圧縮済み画像の保存

元画像を永続保存しない理由は以下である。

- プライバシーリスクを下げるため
- 保存容量を削減するため
- メタデータを含む画像を不用意に残さないため
- 投稿者が意図しない情報を保持し続けないため
- サービスの運用責任を軽くするため

## Stored Image Handling

永続保存する画像は、圧縮済み画像のみとする。

圧縮済み画像は、Active Storageに保存する。

公開案件ページと管理画面では、この圧縮済み画像を表示する。

圧縮済み画像には、不要なメタデータを残さない方針とする。

画像メタデータは、画像ファイル内に保持するのではなく、抽出済み情報としてDBに保存する。

ただし、生メタデータは公開画面には表示しない。

## Retention Policy

画像ファイルは、案件完了後1週間で削除する。

削除対象は、Active Storage上の圧縮済み画像ファイルである。

`Submission` レコード自体は削除しない。

`Answer` や `AnswerSlot` も削除しない。

理由は以下である。

- 内部的な回答履歴を残すため
- 活動ログやポイント付与の根拠を残すため
- 管理者が運用上の確認を行えるようにするため
- 画像だけを消すことでプライバシーリスクを下げるため

ただし、画像削除後の公開案件ページは回答結果を表示しない。

画像削除後に `/cases/:uuid` へアクセスされた場合は、HTTP `410 Gone` を返す。

## When Retention Starts

画像削除までの1週間は、案件全体が実質的に完了した時点から数える。

案件全体の完了は、`Submission.completed_at` を基準にする。

`Submission.completed_at` は、すべての `AnswerSlot` が終端状態になったときに設定する。

終端状態は以下である。

```txt
unknown
answered
skipped
```

したがって、以下のような状態になったとき、案件は完了扱いになる。

```txt
アバター: 回答済み
被写体: 判定不能
撮影者: 回答済み
ワールド: 回答済み
衣装: 対象外
```

この時点で `Submission.completed_at` を設定し、その1週間後に画像削除対象にする。

## Reopened Cases and Retention Extension

完了済みの案件が再調査に戻る場合がある。

たとえば、`AnswerSlot` が `answered`、`unknown`、`skipped` から `processing` または `queued` に戻る場合である。

画像削除前に案件が再調査へ戻った場合、`Submission.completed_at` を解除する。

これにより、画像削除までの1週間カウントは停止する。

再調査後、すべての `AnswerSlot` が再び終端状態になった時点で、`Submission.completed_at` を再設定する。

つまり、案件完了後1週間の保存期間は、最後に完了状態になった時点から数え直す。

画像削除後に再調査へ戻すことは、MVPでは想定しない。

画像削除後は公開URLが `410 Gone` となり、画像も表示できないためである。

必要であれば、将来的に再投稿や再オープン機能を別ADRで検討する。

## Purge Conditions

画像削除ジョブは、以下の条件を満たす `Submission` を対象にする。

```txt
completed_at <= 1.week.ago
image_purged_at IS NULL
image attached
removed_at IS NULL
```

削除後、`image_purged_at` に現在時刻を保存する。

必要に応じて、削除理由も保存できるようにする。

例:

- `expired`
- `nsfw`
- `abuse`
- `privacy`
- `manual`

## Purge Job

画像削除は定期ジョブで行う。

ジョブ名は以下とする。

```txt
PurgeCompletedSubmissionImagesJob
```

処理内容は以下とする。

```rb
class PurgeCompletedSubmissionImagesJob < ApplicationJob
  queue_as :maintenance

  def perform
    Submission
      .where.not(completed_at: nil)
      .where(image_purged_at: nil)
      .where(removed_at: nil)
      .where(completed_at: ..1.week.ago)
      .find_each do |submission|
        next unless submission.image.attached?

        submission.image.purge_later
        submission.update!(
          image_purged_at: Time.current,
          image_purge_reason: "expired"
        )
      end
  end
end
```

この実装例は方針を示すものである。

実際の実装では、ジョブの多重実行、失敗時の再試行、ストレージ削除失敗時の扱いを考慮する。

## Manual Deletion for NSFW Images

NSFW画像や不適切画像が投稿される可能性がある。

MVPでは、AIによるNSFW検出は行わない。

画像判定にAIを使わない方針と整合させるため、NSFWや不適切画像の判断は人間が行う。

`model` または `administrator` ロールのユーザーは、管理画面から画像を削除できる。

管理画面には、NSFWまたは不適切画像を削除するためのボタンを用意する。

この操作では、Active Storage上の画像を削除し、`image_purged_at` を設定する。

可能であれば、以下も記録する。

- `image_purge_reason`
- `image_purged_by_id`
- 活動ログ

MVPでは、Model側は信頼できる人だけに限定する予定である。

そのため、Modelによる削除ボタンの悪用については大きな前提リスクとして扱わない。

ただし、誤操作や運用確認のため、削除操作は活動ログに記録する。

## Public Access After Purge

画像削除後に `/cases/:uuid` へアクセスされた場合は、HTTP `410 Gone` を返す。

例:

```rb
class CasesController < ApplicationController
  def show
    @submission = Submission.find_by!(uuid: params[:uuid])

    if @submission.image_purged_at.present?
      head :gone
      return
    end

    # 通常の案件表示
  end
end
```

`410 Gone` は、そのリソースが過去には存在したが、現在は利用できなくなったことを表す。

画像削除済みの案件は、公開画面では結果も含めて表示しない。

これは、削除済み案件のUUIDが共有され続けることによる不要な閲覧を避けるためである。

## Admin Display After Purge

管理画面では、画像削除済みであることを表示する。

例:

```txt
画像は削除済みです。
削除日時: 2026-06-30 12:34
削除理由: expired
```

画像削除後も、管理画面では以下を確認できる。

- Submission情報
- AnswerSlot状態
- Answer
- SubmissionMetadata
- MetadataCandidate
- ActivityLog
- PointTransaction

ただし、生画像は確認できない。

## Database Fields

`submissions` テーブルには、画像保存と削除管理のために以下のカラムを持たせる。

- `image_purged_at`
- `completed_at`

MVPで追加を検討するカラムは以下である。

- `image_purge_reason`
- `image_purged_by_id`

`image_purge_reason` は、画像削除理由を表す。

例:

```txt
expired
nsfw
abuse
privacy
manual
```

`image_purged_by_id` は、手動削除した `User` を表す。

期限切れによる自動削除の場合は空でよい。

必要に応じて、将来的に以下のカラムを追加してもよい。

- `image_byte_size`
- `image_content_type`
- `image_original_filename`
- `image_compressed_byte_size`
- `image_compression_format`
- `image_compressed_at`
- `image_purge_scheduled_at`

MVPでは、Active Storage側のメタデータで足りる範囲は重複して保存しない。

ただし、画像削除後にも必要になる情報は、`submissions` 側に保存することを検討する。

## Compression Service

画像圧縮処理は、Controllerに直接書かず、サービスオブジェクトに分離する。

例:

```rb
class ImageCompressor
  def initialize(input_path:, content_type:)
    @input_path = input_path
    @content_type = content_type
  end

  def call
    case @content_type
    when "image/png"
      compress_png
    when "image/jpeg"
      compress_jpeg
    else
      raise UnsupportedImageType
    end
  end

  private

  def compress_png
    # pngquantを実行し、圧縮済みファイルのpathを返す。
  end

  def compress_jpeg
    # MVPではそのまま返してもよい。
    @input_path
  end
end
```

Controllerは、画像検証、メタデータ抽出、圧縮、保存の流れを組み立てるだけにする。

## Submission Creation Flow

案件作成時の概念的な流れは以下とする。

```txt
CasesController#create
  ↓
アップロード画像を一時ファイル化
  ↓
画像検証
  ↓
JPEGまたはPNG以外なら拒否
  ↓
ImageMetadataExtractorでメタデータ抽出
  ↓
Submission作成
  ↓
SubmissionMetadata作成
  ↓
AnswerSlot作成
  ↓
MetadataCandidate作成
  ↓
ImageCompressorで画像圧縮
  ↓
圧縮済み画像をActive Storageにattach
  ↓
一時ファイルの元画像を即削除
  ↓
/cases/:uuidへリダイレクト
```

実装時には、DB作成と画像添付の失敗時に不整合が起きないように注意する。

MVPでは、失敗時に `Submission` を作成しない、または失敗した `Submission` を削除する方針でよい。

## Abuse and Trust Position

未ログイン投稿を受け付けるため、不適切画像が投稿される可能性はある。

ただし、回答側の `model` ロールユーザーは、運営者が知っている信頼できる人だけに限定する予定である。

そのため、MVPではModelによる悪用よりも、一般投稿者による不適切画像投稿に注意する。

MVPで最低限必要な対策は以下とする。

- JPEG/PNG以外を拒否する
- ファイルサイズ上限を設ける
- 拡張子だけでなくファイル内容を検証する
- NSFWや不適切画像をModelまたはAdministratorが手動削除できるようにする
- 削除操作を活動ログに記録する

高度な自動検出やAIによるNSFW判定は行わない。

## Rationale

投稿画像は、このサービスの判定作業に必要である。

一方で、画像には他人のアバター、ユーザー名、チャット欄、ワールド情報、撮影者情報などが含まれる可能性がある。

そのため、画像を無期限に保存するべきではない。

案件完了後1週間で画像を削除することで、回答確認の猶予を残しつつ、プライバシーリスクと保存容量を下げられる。

再調査に戻った場合は、案件がまだ完了していないため、削除期限を延長する。

これにより、調査中の案件画像が途中で削除されることを避けられる。

また、元画像にはVRChatメタデータが含まれる場合がある。

このメタデータは回答候補として有用だが、画像ファイル内に残したまま公開する必要はない。

したがって、圧縮前にメタデータを抽出し、元画像は処理完了後すぐに削除し、圧縮済み画像のみを保存する。

画像削除後は、UUID付きURLへアクセスされても内容を表示せず、`410 Gone` とする。

これにより、削除済み案件が半永久的に閲覧され続けることを避けられる。

## Consequences

### Positive Consequences

- 画像保存容量を削減できる
- 公開画面と管理画面の表示を軽くできる
- 案件完了後に画像を削除することでプライバシーリスクを下げられる
- 再調査時には削除期限が延長されるため、作業中の画像削除を避けられる
- 元画像を永続保存しないため、意図しないメタデータ保持を避けられる
- メタデータ抽出を圧縮前に行うため、VRChat由来の情報を候補として活用できる
- JPEG/PNGのみに絞ることで、画像処理と検証を単純にできる
- 画像削除後は `410 Gone` にすることで、削除済み案件を公開し続けない
- Active Storageを使うためRails標準の添付ファイル管理に乗れる

### Negative Consequences

- 画像削除後は再調査が難しくなる
- 画像削除後は公開URLで回答結果も見られなくなる
- 圧縮処理に失敗する可能性がある
- pngquantなど外部コマンドへの依存が増える
- 画像処理のために一時ファイル管理が必要になる
- 画像削除ジョブの運用が必要になる
- WebPなどの画像を投稿できない

### Neutral Consequences

- MVPではPNGを積極的に圧縮する
- JPEGの再圧縮は将来的に追加できる
- 将来的にWebPやAVIFへの統一変換を検討できるが、MVPでは受け付けない
- 画像削除後もDB上の回答結果は内部的には残す
- 画像を長期保存する運用に変える場合は、別ADRで再検討する

## Alternatives Considered

### Store Original Images Permanently

圧縮前の元画像を永続保存する案。

再調査や再圧縮には便利である。

しかし、元画像にはメタデータや意図しない情報が含まれる可能性がある。

保存容量も増える。

プライバシーリスクが高いため採用しない。

### Store Images Forever

投稿画像を無期限に保存する案。

過去案件の再確認には便利である。

しかし、VRChatスクリーンショットは他者の創作物や個人情報に近い情報を含む可能性がある。

サービスの性質上、画像を無期限に保持する必要はない。

そのため採用しない。

### Delete Images Immediately After Answer

回答作成直後に画像を削除する案。

プライバシーリスクは最も低くなる。

しかし、案件はカテゴリごとに回答状態が分かれており、1つの回答が作成されても案件全体が完了しているとは限らない。

また、再調査や追加回答が必要になる場合がある。

そのため、案件全体が完了してから1週間の猶予を設ける。

### Keep Public Results After Image Purge

画像削除後も公開案件ページで回答結果だけを表示する案。

ユーザーが後から結果を確認しやすい利点がある。

しかし、削除済みUUIDが共有され続けることで、画像はなくても回答結果だけが長期間閲覧され続ける可能性がある。

このサービスでは、削除済み案件は公開側からは利用不能として扱う方針にする。

そのため採用しない。

### Accept WebP

WebPを受け付ける案。

ブラウザ互換性や容量面では有利である。

しかし、MVPでは画像処理とメタデータ抽出の対象形式を絞ったほうが実装と検証が単純になる。

そのため、MVPではJPEGとPNGのみに限定する。

### Convert All Images to WebP

すべての画像をWebPに変換する案。

容量削減やブラウザ表示には有利である。

しかし、MVPでは画像処理の複雑さが増える。

また、元画像形式ごとのメタデータ抽出や失敗時の扱いを慎重に設計する必要がある。

そのため、MVPでは採用しない。

## Security and Privacy Considerations

画像には個人情報に近い情報が含まれる可能性がある。

そのため、画像は無期限に保存しない。

圧縮前の元画像は永続保存しない。

元画像は処理完了後すぐに削除する。

公開画面では、画像削除後に `410 Gone` を返す。

生メタデータは公開しない。

画像削除は定期ジョブで実行する。

削除済みかどうかを `image_purged_at` で管理する。

NSFW画像や不適切画像は、ModelまたはAdministratorが1週間を待たずに削除できるようにする。

削除操作は活動ログに記録する。

## Future Considerations

将来的に以下を検討できる。

- JPEG圧縮
- サムネイル生成
- 管理画面用プレビュー画像
- 画像の手動削除理由の詳細化
- 投稿者による画像削除リクエスト
- 画像再投稿機能
- 画像削除前通知
- ストレージ使用量ダッシュボード
- ウイルススキャン
- NSFW検出ではない非AIの安全検査
- 画像処理失敗時の隔離キュー
- 外部オブジェクトストレージ移行
- CDN配信
- 画像保存期間の管理画面設定
- WebP対応
- AVIF対応

ただし、MVPでは以下を採用する。

- Active Storageで画像保存
- 1案件1画像
- 投稿可能形式はJPEGとPNGのみ
- それ以外の形式は拒否する
- PNGはpngquantで圧縮
- 圧縮前にメタデータ抽出
- 元画像は永続保存しない
- 元画像は処理完了後すぐに削除する
- 圧縮済み画像のみ保存
- 案件完了後1週間で画像削除
- 再調査時は完了時刻をリセットして削除期限を延長する
- NSFW画像はModelまたはAdministratorが手動削除できる
- 画像削除後の `/cases/:uuid` は `410 Gone` を返す
- `image_purged_at` で削除済み状態を管理する
