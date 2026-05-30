# ADR-0012: Background Jobs

## Status

Proposed

## Context

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、人間が画像を確認して推定結果を回答するRailsアプリケーションである。

公開URLは `/cases/:uuid` とし、内部実装上の中心モデルは `Submission` とする。

このサービスでは、未ログイン利用者が画像を投稿し、ログイン済みの `model` または `administrator` ロールユーザーが管理画面で案件を確認して回答する。

投稿時には、画像検証、メタデータ抽出、メタデータ候補作成、画像圧縮、Active Storageへの保存、`Submission` 作成、`AnswerSlot` 作成など複数の処理が発生する。

また、案件完了後には、一定期間が経過した画像を削除する必要がある。

既存設計では、圧縮前の元画像は永続保存しない。

元画像は一時ファイルとしてのみ扱い、画像検証、メタデータ抽出、メタデータ候補生成、画像圧縮、圧縮済み画像の保存が完了したら即削除する。

永続保存する画像は、圧縮済み画像のみである。

画像ファイルは、案件完了後1週間で削除する。

案件全体の完了は、`Submission.completed_at` を基準にする。

`Submission.completed_at` は、すべての `AnswerSlot` が終端状態になったときに設定される。

終端状態は以下である。

```txt
unknown
answered
skipped
```

したがって、画像削除はリクエスト・レスポンス内で即時に行う処理ではなく、定期的に実行される保守処理として扱う必要がある。

一方で、投稿時の画像処理を安易にバックグラウンドジョブへ移すと、元画像の一時保存期間、失敗時の復旧、投稿者に見せる中間状態、`Submission.status` の責務が複雑になる。

このADRでは、`avatar_detective` におけるバックグラウンドジョブ基盤、MVPでバックグラウンドジョブ化する処理、同期処理として残す処理、ジョブの失敗時の扱い、定期実行方針を定義する。

## Decision

MVPでは、バックグラウンドジョブ基盤として Rails標準の Active Job を使う。

ジョブ実行バックエンドには Solid Queue を使う。

MVPでは、RedisやSidekiqなどの追加インフラを必須にしない。

バックグラウンドジョブは、リクエスト・レスポンス内で完了する必要がない保守処理、削除処理、将来的な通知処理、整合性修復処理に使う。

MVPで必須のバックグラウンドジョブは以下とする。

```txt
PurgeCompletedSubmissionImagesJob
```

`PurgeCompletedSubmissionImagesJob` は、案件完了後1週間を経過した圧縮済み画像を削除する。

ジョブは、以下の条件を満たす `Submission` を対象にする。

```txt
completed_at <= 1.week.ago
image_purged_at IS NULL
image attached
```

画像削除後は、`image_purged_at` に削除時刻を記録する。

必要に応じて、`image_purge_reason` に `expired` を記録する。

画像削除操作は、可能であれば `ActivityLog` に記録する。

MVPでは、投稿時の以下の処理はバックグラウンドジョブにしない。

```txt
画像検証
メタデータ抽出
SubmissionMetadata作成
AnswerSlot作成
MetadataCandidate作成
画像圧縮
Active Storageへのattach
```

これらは、`CasesController#create` から呼ばれるサービスオブジェクト内で同期的に実行する。

理由は、圧縮前の元画像を永続保存しない設計であり、投稿完了時点で `/cases/:uuid` を表示可能な状態にするためである。

## Scope

このADRで決定する範囲は、バックグラウンドジョブの基本方針とMVPで実行する定期ジョブである。

具体的には以下を決定する。

* Active Job を使う
* Solid Queue をジョブ実行バックエンドとして使う
* MVPではSidekiqやRedisを必須にしない
* `PurgeCompletedSubmissionImagesJob` を定期実行する
* 投稿時の画像検証、メタデータ抽出、画像圧縮、保存はMVPでは同期処理にする
* ジョブは冪等に実装する
* ジョブの多重実行、再試行、削除済みレコード、ストレージ削除失敗を考慮する
* 保守用キューと通常キューを分ける

このADRでは、以下の詳細は決定しない。

* 具体的なインフラ構成
* 本番環境のプロセス管理方法
* 外部オブジェクトストレージの詳細
* 通知連携の詳細
* 投稿者向け通知の仕様
* 画像処理の詳細アルゴリズム
* ジョブ監視UIの詳細
* 失敗ジョブの管理画面設計

これらは必要に応じて別ADRまたは実装時に扱う。

## Job Backend

MVPでは、Active Jobのバックエンドとして Solid Queue を使う。

Solid Queueを採用する理由は以下である。

* Rails標準のActive Jobと自然に統合できる
* Redisなどの追加ミドルウェアを必須にしなくてよい
* Railsアプリケーションと同じDB基盤でジョブを扱える
* MVPのジョブ量では十分に単純である
* 定期実行、遅延実行、キュー分離に対応しやすい
* 将来的にSidekiqなどへ移行する余地を残せる

MVPでは、ジョブ基盤を複雑にしすぎない。

大量のリアルタイム処理、厳密な低遅延処理、非常に高いジョブスループットはMVPの前提にしない。

## Queue Policy

MVPでは、キューを少数に絞る。

初期キューは以下とする。

```txt
default
maintenance
```

### default queue

通常のアプリケーション用ジョブに使う。

MVPでは、`default` キューに多くのジョブを置かない。

将来的に通知送信や軽い非同期処理を追加する場合に使う。

### maintenance queue

保守処理、削除処理、整合性修復処理に使う。

MVPでは、`PurgeCompletedSubmissionImagesJob` を `maintenance` キューで実行する。

例:

```rb
class PurgeCompletedSubmissionImagesJob < ApplicationJob
  queue_as :maintenance
end
```

画像削除は、投稿者やModelの即時操作に直接関係しない。

そのため、通常操作用のジョブと分ける。

将来的にジョブが増えた場合は、以下のようなキューを追加してよい。

```txt
notifications
images
low_priority
```

ただし、MVPでは過剰にキューを分けない。

## Synchronous Submission Processing

投稿時の処理は、MVPでは同期的に行う。

対象は以下である。

```txt
画像アップロード
一時ファイル化
画像検証
圧縮前画像からメタデータ抽出
SubmissionMetadata作成
AnswerSlot作成
MetadataCandidate作成
画像圧縮
Active Storageへの保存
一時ファイルの元画像削除
/cases/:uuid へのリダイレクト
```

この方針により、投稿完了後の公開案件ページでは、少なくとも以下を表示できる。

* 圧縮済み画像
* 案件の状態
* 回答カテゴリごとの初期状態

投稿時処理を同期にする理由は以下である。

* 元画像を永続保存しない設計と整合する
* 投稿完了時点で案件ページを表示可能にできる
* `Submission.status` にアップロード処理状態を混ぜずに済む
* 失敗時に投稿を完了させない判断ができる
* ジョブ失敗によって画像がない案件が残ることを避けやすい
* MVPの実装を小さく保てる

投稿時処理に時間がかかりすぎる場合は、まず画像サイズ制限、圧縮設定、メタデータ抽出処理のタイムアウトを調整する。

それでも問題が大きい場合に、投稿時処理の非同期化を再検討する。

## Why Not Async Image Upload Processing in MVP

投稿直後の画像処理をバックグラウンドジョブにする案は採用しない。

非同期化すると、以下のような追加設計が必要になる。

* 元画像の一時保存期間
* 一時ファイルの安全な保存場所
* 非同期処理失敗時の復旧
* 投稿者に表示する処理中ページ
* 画像処理失敗時の公開表示
* `Submission` 作成済みだが画像未保存の状態
* `AnswerSlot` 作成済みだが画像未確認の状態
* `Submission.status` とは別のアップロード処理状態
* 失敗したジョブの再実行可否
* 元画像削除タイミング

既存設計では、`Submission.status` は `AnswerSlot.status` から集約される判定状態である。

画像アップロード処理中、画像処理失敗、圧縮失敗などの状態を `Submission.status` に混ぜると、判定状態とアップロード状態の責務が混ざる。

そのため、MVPでは投稿時処理を同期処理として扱う。

将来的に非同期化が必要になった場合は、`Submission.status` とは別に以下のようなカラムを検討する。

```txt
upload_status
image_processing_status
image_processing_failed_at
image_processing_error_code
```

ただし、これはMVPでは採用しない。

## PurgeCompletedSubmissionImagesJob

`PurgeCompletedSubmissionImagesJob` は、案件完了後1週間を経過した圧縮済み画像を削除するジョブである。

このジョブは、以下の責務を持つ。

* 画像削除対象の `Submission` を検索する
* Active Storage上の圧縮済み画像を削除する
* `image_purged_at` を設定する
* 必要に応じて `image_purge_reason` を設定する
* 必要に応じて `ActivityLog` を作成する

対象条件は以下である。

```txt
completed_at <= 1.week.ago
image_purged_at IS NULL
image attached
```

概念例は以下である。

```rb
class PurgeCompletedSubmissionImagesJob < ApplicationJob
  queue_as :maintenance

  discard_on ActiveJob::DeserializationError

  def perform
    Submission
      .where.not(completed_at: nil)
      .where(image_purged_at: nil)
      .where(completed_at: ..1.week.ago)
      .find_each do |submission|
        purge_submission_image(submission)
      end
  end

  private

  def purge_submission_image(submission)
    return if submission.image_purged_at.present?

    unless submission.image.attached?
      submission.update!(
        image_purged_at: Time.current,
        image_purge_reason: "expired"
      )
      return
    end

    submission.image.purge

    submission.update!(
      image_purged_at: Time.current,
      image_purge_reason: "expired"
    )

    ActivityLogger.new(
      actor: nil,
      subject: submission,
      action: "submission.image_purged",
      metadata: {
        submission_id: submission.id,
        reason: "expired",
        triggered_by: "PurgeCompletedSubmissionImagesJob"
      }
    ).call
  end
end
```

この実装例は方針を示すものである。

実際の実装では、ストレージ削除とDB更新の順序、削除失敗時の再試行、多重実行時の競合を考慮する。

## Purge Timing

`PurgeCompletedSubmissionImagesJob` は定期実行する。

MVPでは、1日1回実行する。

実行時間は、アクセスが少ない時間帯を想定する。

例:

```yaml
production:
  purge_completed_submission_images:
    class: PurgeCompletedSubmissionImagesJob
    schedule: every day at 4am
```

実行時刻は、サービス世界観上の「夜間メンテナンス」と対応させてもよい。

ただし、世界観上の表現と実際の運用説明は分ける。

ユーザー向けには、必要に応じて以下のように説明する。

```txt
案件完了後、一定期間が経過した画像は削除されます。
```

管理画面では、画像削除日時と削除理由を表示する。

## Idempotency

すべてのバックグラウンドジョブは、冪等に実装する。

同じジョブが複数回実行されても、データが壊れないようにする。

`PurgeCompletedSubmissionImagesJob` では、少なくとも以下を守る。

* `image_purged_at` が設定済みなら何もしない
* 画像が添付されていない場合でも異常終了しない
* 削除済み画像に対して再度削除処理を行っても壊れない
* 同じ `Submission` に対する活動ログが過剰に増えないようにする
* ジョブ再試行時に `image_purge_reason` が不必要に上書きされないようにする

MVPでは、完全な分散ロックを必須にしない。

ただし、実装時には対象レコードの再取得や `image_purged_at` の再確認を行い、多重実行に備える。

将来的にジョブの多重実行が問題になる場合は、以下を検討する。

* DBロック
* 楽観ロック
* 一意制約
* Solid Queueの並行制御
* ジョブ対象を1件ずつenqueueする方式

## Retry and Failure Handling

ジョブ失敗時は、原因に応じて再試行または破棄する。

一時的なストレージ障害、DB接続障害、外部ストレージのタイムアウトは再試行対象にする。

対象レコードが削除済み、またはActive Jobの引数復元に失敗した場合は、破棄してよい。

MVPでは、`PurgeCompletedSubmissionImagesJob` は対象IDを引数に取らず、条件に合う `Submission` を自分で検索する形でもよい。

この場合、個別レコードのデシリアライズ失敗は起きにくい。

ただし、将来的に1件単位のジョブへ分割する場合は、以下を検討する。

```rb
class PurgeSubmissionImageJob < ApplicationJob
  queue_as :maintenance

  retry_on StandardError, wait: :polynomially_longer, attempts: 5
  discard_on ActiveJob::DeserializationError

  def perform(submission)
    # 1件の画像削除処理
  end
end
```

再試行回数を超えた場合は、エラーをログに残す。

MVPでは失敗ジョブ専用の管理画面は必須にしない。

ただし、本番運用では失敗に気づけるよう、ログやホスティング環境の監視を設定する。

## Activity Logging from Jobs

バックグラウンドジョブが重要な状態変更を行う場合は、`ActivityLog` に記録する。

対象例は以下である。

```txt
submission.image_purged
submission.status_recomputed
answer_slot.requeued_by_job
```

MVPで必須なのは、期限切れによる画像削除である。

期限切れ削除では、操作主体となる人間の `User` は存在しない。

そのため、`ActivityLog.actor` は `nil` にしてよい。

`metadata` には、ジョブ名と理由を記録する。

例:

```json
{
  "submission_id": 123,
  "reason": "expired",
  "triggered_by": "PurgeCompletedSubmissionImagesJob"
}
```

`ActivityLog.metadata` には、秘密情報、生画像、不要な個人情報を保存しない。

## Interaction with Submission Status

`PurgeCompletedSubmissionImagesJob` は、`Submission.completed_at` を画像削除条件として使う。

`Submission.completed_at` は、`AnswerSlot.status` の集約によって設定される。

ジョブは、`AnswerSlot.status` を直接変更しない。

ジョブは、`Submission.status` を直接再集約しない。

MVPでは、状態変更時にアプリケーション側で `Submission.status` と `completed_at` を更新する。

バックグラウンドジョブは、その結果を前提に画像削除を行う。

ただし、将来的に不整合修復用ジョブを追加してもよい。

例:

```txt
RecomputeSubmissionStatusesJob
```

このジョブは、`AnswerSlot.status` 群から `Submission.status` と `completed_at` を再計算する保守ジョブである。

MVPでは必須にしない。

## Manual Image Deletion

不適切画像、NSFW画像、プライバシー上問題のある画像は、定期ジョブを待たずに手動削除できる。

手動削除は、管理画面上の操作として実行する。

手動削除では、以下を行う。

* Active Storage上の画像を削除する
* `image_purged_at` を設定する
* `image_purge_reason` を設定する
* `image_purged_by_id` を設定する
* `ActivityLog` に記録する

手動削除は、`PurgeCompletedSubmissionImagesJob` とは別の処理として扱う。

ただし、内部的には共通のサービスオブジェクトを使ってよい。

例:

```txt
SubmissionImagePurger
```

`SubmissionImagePurger` は、期限切れ削除、NSFW削除、プライバシー削除、手動削除の共通処理を持つ。

ジョブやControllerは、このサービスを呼び出すだけにしてよい。

## Service Object Boundary

ジョブには、複雑なビジネスロジックを直接書きすぎない。

削除処理や状態更新処理は、可能であればサービスオブジェクトに分離する。

例:

```txt
SubmissionImagePurger
SubmissionStatusRefresher
```

`PurgeCompletedSubmissionImagesJob` は、削除対象を探し、サービスオブジェクトを呼ぶ責務に寄せる。

この方針により、手動削除と自動削除で処理を共通化しやすくなる。

概念例は以下である。

```rb
class SubmissionImagePurger
  def initialize(submission:, actor: nil, reason:, triggered_by:)
    @submission = submission
    @actor = actor
    @reason = reason
    @triggered_by = triggered_by
  end

  def call
    return if @submission.image_purged_at.present?

    ApplicationRecord.transaction do
      @submission.image.purge if @submission.image.attached?

      @submission.update!(
        image_purged_at: Time.current,
        image_purge_reason: @reason,
        image_purged_by: @actor
      )

      ActivityLogger.new(
        actor: @actor,
        subject: @submission,
        action: "submission.image_purged",
        metadata: {
          submission_id: @submission.id,
          reason: @reason,
          triggered_by: @triggered_by
        }
      ).call
    end
  end
end
```

この実装例は方針を示すものである。

実際には、Active Storageの削除とDBトランザクションの関係に注意する。

## Periodic Maintenance Jobs

MVPで必須の定期保守ジョブは以下である。

```txt
PurgeCompletedSubmissionImagesJob
```

将来的には、以下の保守ジョブを追加してよい。

```txt
ResetStaleProcessingAnswerSlotsJob
RecomputeSubmissionStatusesJob
CleanupTemporaryFilesJob
RetryFailedImagePurgeJob
RecalculateUserPointsJob
```

### ResetStaleProcessingAnswerSlotsJob

一定時間 `processing` のまま放置された `AnswerSlot` を `queued` に戻すジョブである。

MVPでは必須にしない。

人間のModelが回答するサービスであり、生活リズムや作業中断があるため、`processing` の自動解除は慎重に扱う。

導入する場合は、何時間で戻すか、担当者を解除するか、ポイントや活動ログをどう扱うかを別途検討する。

### RecomputeSubmissionStatusesJob

`AnswerSlot.status` 群から `Submission.status` と `completed_at` を再集約する保守ジョブである。

通常フローでは、状態変更時に即時再集約する。

そのため、MVPでは必須にしない。

データ不整合が発生した場合の修復用として将来的に追加してよい。

### CleanupTemporaryFilesJob

一時ファイルの残骸を削除するジョブである。

MVPでは、投稿処理内でensureなどを使い、元画像の一時ファイルを処理完了後に即削除する。

そのため、定期ジョブとしては必須にしない。

ただし、異常終了などで一時ファイルが残る可能性がある場合は、将来的に追加してよい。

### RetryFailedImagePurgeJob

画像削除に失敗した案件を再試行するジョブである。

MVPでは、通常のジョブ再試行とログで対応する。

削除失敗をDB上で明示的に管理したくなった場合は、`image_purge_failed_at` や `image_purge_error` の追加を検討する。

### RecalculateUserPointsJob

`PointTransaction` から `users.points` を再計算するジョブである。

MVPでは必須にしない。

ポイント不整合の修復や定期検査が必要になった場合に追加する。

## Notification Jobs

将来的にメール、Discord、Web Pushなどの通知を追加する場合、通知送信はバックグラウンドジョブで行ってよい。

候補は以下である。

```txt
SendCaseCompletedNotificationJob
SendAbuseReportNotificationJob
SendModelAssignmentNotificationJob
```

ただし、MVPでは通知連携を必須にしない。

通知の送信先、通知タイミング、投稿者アカウント、連絡先の扱いは別ADRで検討する。

このADRでは、通知ジョブを将来候補として扱うに留める。

## Image Processing Jobs in the Future

将来的に、管理画面用サムネイル生成、プレビュー生成、画像形式変換などをバックグラウンドジョブにする余地はある。

候補は以下である。

```txt
GenerateSubmissionThumbnailJob
GenerateAdminPreviewImageJob
```

ただし、画像内容の判定にAI・機械学習モデルを使わない方針は維持する。

画像処理ジョブを追加する場合でも、画像内容からアバター、衣装、被写体、NSFW性などをAIで判定する処理は追加しない。

また、投稿時に元画像を永続保存しない方針とも整合させる必要がある。

## Database and Migration Notes

Solid Queueを使う場合、アプリケーションDBとは別にキュー用テーブルが作成される場合がある。

MVPでは、Rails標準のセットアップに従って必要なテーブルを用意する。

アプリケーション側では、画像削除管理のために以下のカラムを使う。

```txt
submissions.image_purged_at
submissions.image_purge_reason
submissions.image_purged_by_id
submissions.completed_at
```

`image_purged_at` と `completed_at` は既存設計で必要である。

`image_purge_reason` と `image_purged_by_id` は、画像削除理由と手動削除者を記録するために使う。

期限切れによる自動削除では、`image_purged_by_id` は空でよい。

## Rationale

バックグラウンドジョブは便利だが、すべての重い処理を非同期化すればよいわけではない。

このサービスでは、投稿画像の元ファイルを永続保存しない。

そのため、投稿直後の画像検証、メタデータ抽出、画像圧縮、圧縮済み画像保存は、一連の処理として確実に完了させる必要がある。

これらをMVPで非同期化すると、元画像の保持、処理失敗時の状態、投稿者への表示、再試行、削除タイミングが複雑になる。

一方で、案件完了後1週間を経過した画像の削除は、ユーザー操作の即時応答に含める必要がない。

また、画像削除は定期的に対象を探して実行すればよい。

そのため、画像削除はバックグラウンドジョブに適している。

Active JobとSolid Queueを使うことで、Rails標準の仕組みに乗りつつ、追加インフラを増やさずにMVPを進められる。

将来的にジョブ量が増えたり、通知、サムネイル生成、整合性修復、ポイント再計算などが必要になった場合でも、Active Jobのインターフェースを維持しながら拡張できる。

## Positive Consequences

* Rails標準のActive Jobに処理を寄せられる
* MVPでRedisやSidekiqを必須にしなくてよい
* 画像削除を定期ジョブとして安全に扱える
* 投稿時処理を同期に保つことで、元画像の一時扱いを単純にできる
* `Submission.status` にアップロード処理状態を混ぜずに済む
* 案件完了後1週間の画像削除方針を実装しやすい
* ジョブを冪等にする方針を明確にできる
* 将来的な通知、整合性修復、ポイント再計算に拡張しやすい
* 管理画面の即時操作と保守処理を分離できる

## Negative Consequences

* 投稿時の画像検証、メタデータ抽出、圧縮はリクエスト中に実行されるため、投稿処理が重くなる可能性がある
* Solid Queue用のテーブルやプロセス管理が必要になる
* 定期ジョブが停止していると、期限切れ画像が削除されない
* ジョブ失敗時のログ確認や運用監視が必要になる
* ストレージ削除とDB更新の整合性に注意が必要になる
* 将来的にジョブが増えると、キュー設計や監視が必要になる

## Neutral Consequences

* MVPではバックグラウンドジョブを最小限にする
* MVPでは画像削除ジョブを中心にする
* 投稿時処理の非同期化は将来再検討してよい
* 将来的にSidekiqなどへ移行してもよい
* 将来的に通知送信をジョブ化してもよい
* 将来的にサムネイル生成や整合性修復をジョブ化してもよい

## Alternatives Considered

### Use Sidekiq from the Beginning

Sidekiqを最初から使う案。

実績があり、高スループットのジョブ処理に強い。

しかし、Redisが必要になり、MVPのインフラ構成が増える。

`avatar_detective` のMVPでは、必須ジョブは主に画像削除の定期処理であり、最初からSidekiqを必要とするほどのジョブ量を前提にしない。

そのため採用しない。

将来的にジョブ量が増えた場合は再検討してよい。

### Use Inline or Async Adapter Only

Active Jobのinline adapterやasync adapterだけで済ませる案。

開発環境では単純である。

しかし、本番環境で定期ジョブや確実な再試行を扱うには弱い。

画像削除はプライバシーと保存期間に関わるため、本番では永続的なジョブ基盤で扱うべきである。

そのため、本番ではSolid Queueを使う。

### Make Image Upload Processing Asynchronous

投稿時の画像処理をすべてバックグラウンドジョブにする案。

リクエストの応答は速くなる。

しかし、元画像を一時保存する必要があり、処理中状態、失敗状態、再試行、投稿者への表示が複雑になる。

また、既存設計では元画像を永続保存せず、処理完了後に即削除する方針である。

MVPでは複雑さが大きいため採用しない。

### Store Original Images and Process Later

元画像を保存し、後からメタデータ抽出や圧縮を行う案。

非同期化しやすく、再処理もしやすい。

しかし、元画像にはメタデータや意図しない情報が含まれる可能性がある。

このサービスでは、元画像を永続保存しないことでプライバシーリスクを下げる方針である。

そのため採用しない。

### Delete Images Synchronously on Page Access

公開案件ページや管理画面アクセス時に、期限切れ画像をその場で削除する案。

定期ジョブが不要になる。

しかし、ページ表示時に削除処理が混ざり、レスポンスが遅くなったり、表示操作と保守処理の責務が混ざったりする。

また、アクセスされない案件の画像が削除されない可能性がある。

そのため採用しない。

### Do Not Use Background Jobs in MVP

MVPではバックグラウンドジョブを一切使わない案。

実装は単純になる。

しかし、案件完了後1週間で画像削除する方針を安定して実行しにくくなる。

画像削除はプライバシーと保存容量に関わるため、定期ジョブとして実行する。

そのため採用しない。

## Security and Privacy Considerations

画像削除ジョブは、プライバシー保護に関わる重要な保守処理である。

定期ジョブが停止していると、削除期限を過ぎた画像が残り続ける可能性がある。

そのため、本番運用ではジョブプロセスが動いていることを確認できるようにする。

削除対象は、圧縮済み画像のみである。

圧縮前の元画像は、投稿処理中の一時ファイルとしてのみ扱い、処理完了後に即削除する。

ジョブの `ActivityLog.metadata` には、秘密情報、生画像、不要な個人情報を保存しない。

期限切れ削除では、`ActivityLog.actor` は `nil` でよい。

手動削除では、操作した `User` を `actor` として記録する。

公開案件ページでは、画像削除後に回答結果も表示せず、HTTP `410 Gone` として扱う。

ジョブは、削除済み画像や削除済みレコードに対して安全に再実行できるようにする。

## Operational Considerations

本番環境では、Webプロセスとは別にジョブ実行プロセスを動かす必要がある。

ジョブ実行プロセスが停止していると、`PurgeCompletedSubmissionImagesJob` が実行されない。

MVPでは、少なくとも以下を運用上確認できるようにする。

* ジョブプロセスが起動していること
* 期限切れ画像削除ジョブが定期実行されていること
* ジョブ失敗時にログで確認できること
* 画像削除済み件数を管理画面またはログで確認できること

将来的には、以下を検討してよい。

* 失敗ジョブの管理画面
* ジョブ実行履歴の管理画面
* 画像削除予定件数の表示
* ストレージ使用量ダッシュボード
* ジョブ停止時の通知
* 定期ジョブの最終実行時刻表示

## Future Considerations

将来的に以下を検討できる。

* `ResetStaleProcessingAnswerSlotsJob`
* `RecomputeSubmissionStatusesJob`
* `CleanupTemporaryFilesJob`
* `RetryFailedImagePurgeJob`
* `RecalculateUserPointsJob`
* `SendCaseCompletedNotificationJob`
* `SendAbuseReportNotificationJob`
* `GenerateSubmissionThumbnailJob`
* `GenerateAdminPreviewImageJob`
* 失敗ジョブの管理画面
* ジョブ実行履歴の管理画面
* ジョブ監視とアラート
* Solid QueueからSidekiqへの移行
* キューごとの優先度調整
* ジョブごとの並行数制限
* 画像削除予定日時の明示的な保存
* 投稿時画像処理の非同期化

ただし、MVPでは以下を採用する。

* Active Jobを使う
* Solid Queueを使う
* `default` と `maintenance` キューを使う
* `PurgeCompletedSubmissionImagesJob` を定期実行する
* 案件完了後1週間を経過した圧縮済み画像を削除する
* 投稿時の画像検証、メタデータ抽出、画像圧縮、保存は同期処理にする
* 元画像は永続保存しない
* ジョブは冪等に実装する
* 重要なジョブによる状態変更は活動ログに記録する
