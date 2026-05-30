# System Design

## 1. Document Purpose

このドキュメントは、`avatar_detective` のMVP実装設計書である。

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、画像に写っているアバター、被写体、撮影者、ワールド、衣装などを、人間の回答者が推定するRailsアプリケーションである。

このドキュメントでは、MVPで実装するモデル構造、投稿フロー、画像処理、メタデータ抽出、回答管理、管理画面、ポイント、活動ログ、プライバシー対策をまとめる。

将来構想は最小限に留め、MVP実装時に迷わないことを優先する。

## 2. Related ADRs

この設計書は、以下のADRを統合した実装向けドキュメントである。

* `adr-0001-application-concept-and-human-powered-identification.md`
* `adr-0002-user-roles-and-permissions.md`
* `adr-0003-public-submission-flow.md`
* `adr-0004-answer-model-and-categories.md`
* `adr-0005-processing-status-lifecycle.md`
* `adr-0006-image-storage-compression-and-retention.md`
* `adr-0007-vrchat-image-metadata-extraction.md`
* `adr-0008-model-points-and-activity-logs.md`
* `adr-0009-ai-disclosure-and-detective-model-terminology.md`
* `adr-0010-admin-interface-and-review-workflow.md`
* `adr-0011-privacy-and-abuse-prevention.md`
* `adr-0012-background-jobs.md`

MVP実装では、ADR間で差分がある箇所について、このドキュメントの内容を優先する。

特に、以下をMVPの前提とする。

* 投稿可能な画像形式は JPEG / PNG のみとする
* WebP はMVPでは受け付けない
* `model` ロールユーザーも不適切案件を削除済み扱いにできる
* `Submission` を作成してから、圧縮済み画像をActive Storageにattachする
* `docs/system-design.md` はMVPの実装設計書とし、将来計画は控えめに扱う

## 3. Application Overview

`avatar_detective` は、AI風の体験を持つ人力推定サービスである。

ユーザーはVRChatのスクリーンショットを投稿する。投稿された画像は、公開画面では「案件 / Case」として扱われる。内部実装では `Submission` として管理する。

画像内容の判定は、AI・機械学習モデルではなく、人間の回答者が行う。回答者はサービス上のロールとして `model` と呼ぶ。ただし、RailsのActive Record modelと混同しないように、`Model` というクラスやテーブルは作らない。

ユーザー向けの説明では、回答主体を「探偵モデル」と呼んでよい。ここでの探偵モデルは、機械学習モデルではなく、人間の回答者をサービス世界観上の推定ユニットとして表現したものである。

画像ファイルから抽出できるVRChatメタデータは、回答候補として利用する。ただし、メタデータは最終回答ではない。メタデータ候補を公開するには、`model` または `administrator` が確認し、`Answer` として採用する必要がある。

## 4. MVP Goals

MVPでは、以下を実現する。

* 未ログイン利用者がJPEGまたはPNG画像を1枚投稿できる
* 投稿後、UUID付き公開案件ページ `/cases/:uuid` を表示できる
* 公開案件ページでは、案件状態と公開可能な回答結果を確認できる
* 公開案件一覧、公開検索、ランダム案件表示は作らない
* 投稿画像は圧縮前にメタデータ抽出する
* 圧縮前の元画像は永続保存しない
* 圧縮済み画像だけをActive Storageに保存する
* 案件にはカテゴリごとの `AnswerSlot` を作成する
* `model` または `administrator` が管理画面で案件を確認できる
* `model` または `administrator` がカテゴリごとに回答できる
* `MetadataCandidate` は候補として管理し、手動採用で `Answer` にする
* `AnswerSlot.status` をカテゴリ別判定状態の正とする
* `Submission.status` は `AnswerSlot.status` から集約する
* `model` の回答活動にはポイントを付与する
* `administrator` の回答活動には原則としてポイントを付与しない
* 主要操作は `ActivityLog` に記録する
* 案件完了後1週間で圧縮済み画像を削除する
* 画像削除後の公開案件ページは `410 Gone` とする
* 不適切案件は `model` または `administrator` が削除済み扱いにできる

## 5. MVP Non-Goals

MVPでは、以下を実装しない。

* 一般利用者向けアカウント登録
* 投稿者マイページ
* 投稿者ごとの投稿履歴
* 公開案件一覧
* 公開検索
* 複数画像投稿
* WebP、GIF、HEIC、AVIF、SVG、動画の投稿対応
* AI・機械学習モデルによる画像内容判定
* AIによるNSFW自動検出
* 外部画像認識AIサービスへの投稿画像送信
* 公開前承認フロー
* 複雑な回答レビュー状態
* ポイント交換や金銭報酬
* 高度なランキング機能
* 通知連携の本格実装
* 投稿者本人確認
* クリエイター本人アカウント

## 6. Core Terminology

### 6.1 Case and Submission

ユーザー向けには「案件 / Case」と呼ぶ。

内部実装では `Submission` モデルで表現する。

```txt
User-facing concept: Case / 案件
Internal model: Submission
Public URL: /cases/:uuid
```

`Case` というRailsモデルは作らない。理由は、Rubyの `case` 構文と紛らわしいためである。

`AvatarCase` というモデルも作らない。理由は、このサービスがアバターだけではなく、被写体、撮影者、ワールド、衣装なども扱うためである。

### 6.2 Detective Model and User Role

ユーザー向けには、回答主体を「探偵モデル」と呼ぶ。

内部実装では、回答者を `User.role = model` として扱う。

ここでの `model` は機械学習モデルではなく、人間の回答者を表すロールである。

`Model` というRailsクラスは作らない。

### 6.3 Answer Category and Answer Slot

`AnswerCategory` は、回答カテゴリを表す。

初期カテゴリは以下とする。

* アバター
* 被写体
* 撮影者
* ワールド
* 衣装

`AnswerSlot` は、1つの `Submission` における1つの `AnswerCategory` の回答枠を表す。

例:

```txt
Submission A / アバター
Submission A / 被写体
Submission A / 撮影者
Submission A / ワールド
Submission A / 衣装
```

`AnswerSlot.status` がカテゴリ別判定状態の正である。

### 6.4 Answer and Metadata Candidate

`Answer` は、人間の回答者が作成した最終的な回答である。

1つの `AnswerSlot` は複数の `Answer` を持てる。

理由は、1枚のスクリーンショットに複数のアバター、複数の被写体、複数の衣装やアクセサリが含まれる可能性があるためである。

`MetadataCandidate` は、画像メタデータから作られた回答候補である。

`MetadataCandidate` は最終回答ではない。公開画面にも表示しない。

### 6.5 Activity Log and Point Transaction

`ActivityLog` は、誰が、何に対して、どのような操作を行ったかを記録する。

`PointTransaction` は、誰に、何点が、どの理由で付与または減算されたかを記録する。

`users.points` は現在ポイントのキャッシュであり、正確な履歴は `point_transactions` を正とする。

## 7. System Architecture

MVPは、Railsアプリケーションとして実装する。

主要な構成要素は以下である。

```txt
Public UI
  - CasesController
  - 未ログイン投稿
  - UUID付き案件ページ

Admin UI
  - Admin::*Controller
  - model / administrator ログイン
  - 案件処理、回答、管理操作

Domain Models
  - Submission
  - SubmissionMetadata
  - AnswerCategory
  - AnswerSlot
  - Answer
  - MetadataCandidate
  - User
  - ActivityLog
  - PointTransaction
  - Agreement

Storage
  - Active Storage
  - 圧縮済み画像のみ永続保存

Background Jobs
  - 完了済み案件画像の期限削除
```

## 8. Public Routes

公開側のルートは最小限にする。

```rb
Rails.application.routes.draw do
  root "cases#new"

  resources :cases, only: %i[new create show], param: :uuid
end
```

主なURLは以下である。

```txt
GET  /              -> CasesController#new
GET  /cases/new     -> CasesController#new
POST /cases         -> CasesController#create
GET  /cases/:uuid   -> CasesController#show
```

公開側には以下を作らない。

* `/cases`
* 公開案件一覧
* 公開検索
* ランダム案件表示

`Submission#to_param` は `uuid` を返す。

```rb
class Submission < ApplicationRecord
  def to_param
    uuid
  end
end
```

## 9. Admin Routes

管理画面用Controllerは `Admin::` namespace に置く。

ただし、URL pathには原則として `/admin` prefixを付けない。

Rails routesでは、`scope module: :admin, as: :admin` を使い、URL path、Controller namespace、route helper名を分離する。

```rb
Rails.application.routes.draw do
  root "cases#new"

  resources :cases, only: %i[new create show], param: :uuid

  scope module: :admin, as: :admin do
    get "login", to: "sessions#new", as: :login
    resource :session, only: %i[create destroy]

    get "dashboard", to: "dashboard#show", as: :dashboard

    resources :submissions, only: %i[index show] do
      member do
        patch :mark_inappropriate
        delete :purge_image
      end
    end

    resources :answer_slots, only: %i[update] do
      member do
        patch :mark_processing
        patch :mark_unknown
        patch :mark_skipped
        patch :requeue
      end
    end

    resources :answers, only: %i[create edit update destroy]

    resources :metadata_candidates, only: [] do
      member do
        post :adopt
        post :ignore
      end
    end

    resources :agreements, only: %i[create destroy]

    resources :users
    resources :answer_categories
    resources :activity_logs, only: %i[index show]
    resources :point_transactions, only: %i[index show create]
  end
end
```

この構成では、URLは以下のようになる。

```txt
/login
/session
/dashboard
/submissions
/submissions/:id
/answer_slots/:id
/answers/:id/edit
/metadata_candidates/:id/adopt
/agreements
/users
/answer_categories
/activity_logs
/point_transactions
/cases/:uuid
```

Controllerは以下のように分離する。

```txt
CasesController
Admin::SessionsController
Admin::DashboardController
Admin::SubmissionsController
Admin::AnswerSlotsController
Admin::AnswersController
Admin::MetadataCandidatesController
Admin::AgreementsController
Admin::UsersController
Admin::AnswerCategoriesController
Admin::ActivityLogsController
Admin::PointTransactionsController
```

route helperには `admin_` prefixが付く。

例:

```txt
admin_login_path
admin_dashboard_path
admin_submissions_path
admin_submission_path(submission)
admin_users_path
admin_answer_categories_path
```

URLの `/admin` prefixは認可境界ではない。認可は必ずログイン状態と `User.role` で判定する。

## 10. Authentication and Authorization

### 10.1 User Authentication

ログイン可能な利用者は `User` モデルで管理する。

MVPでは、一般利用者向けのアカウント登録は作らない。

ログインできるのは、運営側が作成した `model` または `administrator` のみとする。

`User` は `has_secure_password` を使う。

```rb
class User < ApplicationRecord
  has_secure_password

  enum :role, {
    model: 0,
    administrator: 1
  }
end
```

MVPでは、メールアドレスではなく `login_id` でログインする。

### 10.2 Role Permissions

未ログイン利用者ができることは以下である。

* トップページを見る
* 画像を投稿して案件を作成する
* UUIDを知っている案件ページを見る
* 通報または削除依頼を送る

未ログイン利用者ができないことは以下である。

* 案件一覧を見る
* 他人の案件を検索する
* 回答する
* メタデータ候補を見る
* 生メタデータを見る
* 管理画面を見る
* ユーザーを管理する

`model` ロールユーザーができることは以下である。

* 管理画面にログインする
* ダッシュボードを見る
* 案件一覧を見る
* 案件詳細を見る
* 投稿画像を確認する
* 生メタデータを見る
* メタデータ候補を見る
* メタデータ候補を採用する
* メタデータ候補を無視する
* `AnswerSlot` の状態を変更する
* `Answer` を作成する
* `Answer` を編集する
* `Answer` を削除する
* 既存回答に同意する
* `unknown` 判断に同意する
* `skipped` 判断に同意する
* 不適切画像を削除する
* 不適切案件を削除済み扱いにする
* 自分のポイントを見る
* 自分の活動ログを見る

`model` ロールユーザーができないことは以下である。

* Userを作成する
* Userを編集する
* Userを停止する
* Userを削除する
* 他ユーザーのロールを変更する
* AnswerCategoryを管理する
* ポイントを手動調整する
* システム設定を変更する

`administrator` ロールユーザーは、`model` ができることをすべて実行できる。

さらに、以下を実行できる。

* Userを作成する
* Userを編集する
* Userを停止する
* Userを削除する
* Userのロールを変更する
* AnswerCategoryを管理する
* ポイントを手動調整する
* 他ユーザーのポイント履歴を見る
* 他ユーザーの活動ログを見る
* 不適切な回答や同意を削除または無効化する
* 管理上必要な内部情報を確認する

`administrator` が回答作業を行った場合、`ActivityLog` には記録するが、原則としてポイントは付与しない。

### 10.3 Controller Authorization

MVPでは、Controller helperで認可してよい。

```rb
class Admin::BaseController < ApplicationController
  layout "admin"

  before_action :require_login
  before_action :require_model_or_administrator

  private

  def require_login
    redirect_to admin_login_path unless current_user
  end

  def require_model_or_administrator
    return if current_user&.model? || current_user&.administrator?

    redirect_to admin_login_path
  end

  def require_administrator
    return if current_user&.administrator?

    redirect_to admin_submissions_path
  end
end
```

Administrator専用Controllerでは `require_administrator` を使う。

```rb
class Admin::UsersController < Admin::BaseController
  before_action :require_administrator
end
```

将来的に権限が複雑になった場合は、PunditなどのPolicy層を導入してよい。

## 11. Data Model Summary

MVPの中心モデルは以下である。

```mermaid
erDiagram
  User ||--o{ Answer : creates
  User ||--o{ ActivityLog : acts
  User ||--o{ PointTransaction : earns
  User ||--o{ Agreement : agrees
  User ||--o{ AnswerSlot : assigned

  Submission ||--|| SubmissionMetadata : has_one
  Submission ||--o{ AnswerSlot : has_many

  AnswerCategory ||--o{ AnswerSlot : has_many

  AnswerSlot ||--o{ Answer : has_many
  AnswerSlot ||--o{ MetadataCandidate : has_many
  AnswerSlot ||--o{ Agreement : receives

  Answer ||--o{ Agreement : receives

  ActivityLog ||--o{ PointTransaction : supports
  PointTransaction ||--o| Agreement : supports
```

## 12. Submission Model

`Submission` は案件全体を表す。

主なカラムは以下である。

```txt
submissions
- id
- uuid
- status
- submitted_at
- processing_started_at
- completed_at
- image_purged_at
- image_purge_reason
- image_purged_by_id
- note
- created_at
- updated_at
```

`uuid` は公開URLに使う。

`id` は内部管理用に使う。

`status` は案件全体の大まかな状態である。ただし、カテゴリ別状態の正ではない。カテゴリ別状態の正は `AnswerSlot.status` である。

`completed_at` は、すべての `AnswerSlot` が終端状態になったときに設定する。

`image_purged_at` は、圧縮済み画像が削除された時刻である。

画像はActive Storageで管理する。

```rb
class Submission < ApplicationRecord
  has_one_attached :image

  has_one :submission_metadata, dependent: :destroy
  has_many :answer_slots, dependent: :destroy
  has_many :answers, through: :answer_slots
end
```

## 13. Public Submission Creation Flow

投稿処理は、MVPでは基本的に同期処理とする。

ただし、期限切れ画像削除などは非同期ジョブで行う。

投稿可能な画像は以下のみである。

* JPEG
* PNG

以下は受け付けない。

* WebP
* GIF
* BMP
* HEIC
* AVIF
* SVG
* 動画ファイル
* その他の形式

MVPでは1案件につき画像は1枚のみとする。

ファイルサイズ上限は10MBを目安とする。

### 13.1 Submission Creation Order

MVPでは、`Submission` を作成してから圧縮済み画像をattachする。

概念的な処理順序は以下である。

```txt
未ログイン利用者
  ↓
画像投稿フォーム
  ↓
CasesController#create
  ↓
アップロード画像を一時ファイル化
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
元画像の一時ファイルを即削除
  ↓
/cases/:uuid へリダイレクト
```

`Submission` 作成後に画像attachやメタデータ処理で失敗した場合は、MVPでは作成済み `Submission` を削除するか、失敗状態として公開しない。

公開可能な中途半端な案件を残さないことを優先する。

### 13.2 Submission Creator Service

投稿処理はControllerに直接書きすぎない。

MVPでは、以下のようなサービスオブジェクトに分離する。

```txt
PublicSubmissionCreator
ImageValidator
ImageMetadataExtractor
MetadataCandidateBuilder
ImageCompressor
```

`CasesController#create` は、入力を受け取り、サービスを呼び出し、成功時に `/cases/:uuid` へリダイレクトする責務に留める。

```rb
class CasesController < ApplicationController
  def create
    submission = PublicSubmissionCreator.new(
      uploaded_file: params[:image],
      note: params[:note],
      request: request
    ).call

    redirect_to case_path(submission)
  rescue PublicSubmissionCreator::ValidationError => e
    @submission = Submission.new
    flash.now[:alert] = e.message
    render :new, status: :unprocessable_entity
  end
end
```

## 14. Image Validation and Compression

画像検証では、拡張子だけに依存しない。

以下を確認する。

* content type
* ファイルヘッダ
* 実際に画像として読み込めること
* ファイルサイズ
* 対応形式がJPEGまたはPNGであること

SVGは受け付けない。理由は、画像のように見えてもスクリプトや外部参照を含む可能性があるためである。

圧縮は保存前に行う。

MVPの方針は以下である。

```txt
PNG  -> pngquantで圧縮
JPEG -> そのまま保存、または軽量な再圧縮
```

WebPやAVIFへの変換はMVPでは行わない。

圧縮済み画像には不要なメタデータを残さない方針とする。

圧縮前の元画像は永続保存しない。

## 15. Image Retention and Purge

永続保存する画像は、Active Storage上の圧縮済み画像のみである。

圧縮前の元画像は一時ファイルとしてのみ扱い、処理完了後に即削除する。

画像ファイルは、案件完了後1週間で削除する。

削除条件は以下である。

```txt
completed_at <= 1.week.ago
image_purged_at IS NULL
image attached
```

削除後、`image_purged_at` に現在時刻を保存する。

必要に応じて、`image_purge_reason` と `image_purged_by_id` も保存する。

画像削除理由は以下を想定する。

```txt
expired
nsfw
abuse
privacy
manual
```

画像削除後も、DBレコードは内部的に残してよい。

残してよい主なレコードは以下である。

* `Submission`
* `AnswerSlot`
* `Answer`
* `SubmissionMetadata`
* `MetadataCandidate`
* `ActivityLog`
* `PointTransaction`
* `Agreement`

ただし、画像削除後の公開案件ページでは回答結果を表示しない。

`/cases/:uuid` へアクセスされた場合は、HTTP `410 Gone` を返す。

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

## 16. Metadata Extraction

画像メタデータは、画像圧縮より前に抽出する。

理由は、画像圧縮や最適化によってメタデータが失われる可能性があるためである。

メタデータ抽出は、画像内容をAIで判定する処理ではない。

このサービスでは、画像に写っているアバター、衣装、被写体などをAI・機械学習モデルで判定しない。

メタデータ抽出は、画像ファイルに既に含まれている情報を読み取る非AIの補助処理である。

### 16.1 SubmissionMetadata

`SubmissionMetadata` は、1つの `Submission` に対して1件作成する。

主なカラムは以下である。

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

`raw_metadata` はJSONとして保存する。PostgreSQLでは `jsonb` を使う。

`raw_metadata` は公開画面には表示しない。

### 16.2 MetadataCandidate

`MetadataCandidate` は、メタデータから生成された回答候補を表す。

主なカラムは以下である。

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

`MetadataCandidate.source` は enum とする。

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

メタデータ由来の候補は、主に以下のカテゴリに紐づける。

* 撮影者
* ワールド

アバター、被写体、衣装については、メタデータから直接回答できる前提にしない。

### 16.3 Metadata Failure Handling

メタデータ抽出に失敗しても、画像投稿自体は失敗させない。

メタデータがない画像や、VRChat外で加工された画像も投稿される可能性があるためである。

メタデータ抽出に失敗した場合は、以下のように扱う。

* `SubmissionMetadata` は作成してよい
* `raw_metadata` は空オブジェクトにする
* `has_vrchat_metadata` は `false` にする
* `MetadataCandidate` は作成しない
* 管理画面では「メタデータ候補なし」と表示する

抽出ツールが異常終了した場合はログに記録する。

未ログイン利用者向けには詳細なエラーを表示しない。

## 17. Answer Model

回答カテゴリは `AnswerCategory` として管理する。

案件ごとのカテゴリ別回答枠は `AnswerSlot` として管理する。

実際の回答内容は `Answer` として保存する。

中心構造は以下である。

```txt
Submission
  └─ AnswerSlot
       ├─ AnswerCategory
       ├─ MetadataCandidate[]
       └─ Answer[]
```

### 17.1 AnswerCategory Columns

`answer_categories` の主なカラムは以下である。

```txt
answer_categories
- id
- name
- icon
- position
- created_at
- updated_at
```

カテゴリは固定値としてコードに埋め込みすぎず、テーブルで管理する。

MVPでは初期カテゴリ5種類に限定する。

### 17.2 AnswerSlot Columns

`answer_slots` の主なカラムは以下である。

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

`assigned_to_id` は任意である。

MVPでは担当者固定を必須にしない。

### 17.3 Answer Columns

`answers` の主なカラムは以下である。

```txt
answers
- id
- answer_slot_id
- answered_by_id
- name
- url
- note
- confidence
- position
- target_label
- created_at
- updated_at
```

`name` は必須とする。

`url` は任意とする。

`note` は内部メモとして扱い、公開画面にそのまま表示しない。

`target_label` は、画像内のどの対象への回答かを区別するための任意ラベルである。

例:

* 左の人物
* 右の人物
* 中央のアバター
* 背景の人物
* 上着
* 靴
* アクセサリ
* 手持ち小物

### 17.4 Multiple Answers

1つの `AnswerSlot` は複数の `Answer` を持てる。

例:

```txt
AnswerSlot: アバター
  - Answer: 左の人物 / Avatar A
  - Answer: 右の人物 / Avatar B

AnswerSlot: 衣装
  - Answer: 上着 / Outfit A
  - Answer: 靴 / Shoes B
  - Answer: アクセサリ / Accessory C
```

複数の `model` ロールユーザーが同じ `AnswerSlot` に回答することも許可する。

MVPでは、作成された回答を原則として公開対象にしてよい。

将来的に回答の競合やレビューが必要になった場合は、`answers.visible`、`answers.primary`、`answers.review_status`、`answers.superseded_at` などを検討する。

## 18. Status Lifecycle

処理状態は以下の5つに統一する。

```txt
queued     -> 判定キュー待ち
processing -> 判定中
unknown    -> 判定不能
answered   -> 回答済み
skipped    -> 対象外
```

これらの状態は、主に `AnswerSlot.status` で使う。

`Submission.status` も同じ5状態を持つが、カテゴリ別状態の正ではない。

### 18.1 AnswerSlot Status Enum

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

状態の意味は以下である。

| status       | 表示名     | 意味                 |
| ------------ | ------- | ------------------ |
| `queued`     | 判定キュー待ち | Modelによる判定作業を待っている |
| `processing` | 判定中     | Modelが調査している       |
| `unknown`    | 判定不能    | 情報不足などで回答できない      |
| `answered`   | 回答済み    | 1件以上のAnswerが作成された  |
| `skipped`    | 対象外     | そのカテゴリはこの案件では対象外   |

### 18.2 Submission Status Aggregation

`Submission.status` は、紐づく `AnswerSlot.status` から集約する。

集約ルールは以下とする。

1. 1つ以上の `AnswerSlot` が `processing` の場合、`Submission.status` は `processing`
2. 1つ以上の `AnswerSlot` が `queued` の場合、`Submission.status` は `queued`
3. すべての `AnswerSlot` が `skipped` の場合、`Submission.status` は `skipped`
4. 1つ以上の `AnswerSlot` が `answered` の場合、`Submission.status` は `answered`
5. それ以外で、すべての未対象外枠が `unknown` の場合、`Submission.status` は `unknown`

終端状態は以下である。

```txt
unknown
answered
skipped
```

すべての `AnswerSlot` が終端状態になった場合、`Submission.completed_at` を設定する。

終端状態から `queued` または `processing` に戻った場合、必要に応じて `Submission.completed_at` を解除する。

### 18.3 Status Recompute Method

概念実装は以下である。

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

実装時には、トランザクションとロックを考慮する。

## 19. Public Case Page

公開案件ページは `/cases/:uuid` とする。

表示してよい情報は以下である。

* 圧縮済み画像
* 案件全体の大まかな状態
* 回答カテゴリごとの公開状態
* 公開可能な回答結果
* 回答が推定であることの注意書き
* 通報または削除依頼への導線

表示しない情報は以下である。

* 生メタデータ
* メタデータ候補
* 内部メモ
* 活動ログ
* ポイント履歴
* 投稿者IPアドレス
* User-Agent
* 回答者向け調査情報
* 管理者向け操作情報
* 公開に慎重であるべき外部ID

公開案件ページでは、内部ステータス名をそのまま出さない。

表示用文言に変換する。

```txt
queued     -> 判定キュー待ち
processing -> 判定中
unknown    -> 判定不能
answered   -> 回答済み
skipped    -> 対象外
```

回答結果には、必要に応じて探偵モデルの表示名を出してよい。

例:

```txt
この回答は探偵モデル「表示名」による推定です。
正確性を保証するものではありません。
```

## 20. Admin Interface

管理画面は、ログイン済みの `model` または `administrator` が案件処理や運用管理を行う画面群である。

管理画面はURL pathに `/admin` が付いているかどうかではなく、Controller namespaceと認可によって公開画面と分離する。

### 20.1 Admin Base Controller

管理画面用Controllerは `Admin::BaseController` を継承する。

```rb
class Admin::BaseController < ApplicationController
  layout "admin"

  before_action :require_login
  before_action :require_model_or_administrator
end
```

公開画面と管理画面ではViewとLayoutを分ける。

```txt
app/views/cases/
app/views/admin/submissions/
app/views/admin/answers/
app/views/admin/users/

app/views/layouts/application.html.erb
app/views/layouts/admin.html.erb
```

### 20.2 Main Admin Screens

MVPで用意する主な管理画面は以下である。

```txt
/login
/dashboard
/submissions
/submissions/:id
/users
/users/:id
/answer_categories
/answer_categories/:id
/point_transactions
/activity_logs
```

### 20.3 Submission Index Screen

案件一覧画面では、以下を表示する。

* 内部ID
* UUID
* サムネイルまたは画像有無
* `Submission.status`
* 投稿日時
* 完了日時
* 画像削除日時
* 回答枠ごとの状態概要
* メタデータ候補の有無
* 担当中のModel

MVPで用意してよい絞り込みは以下である。

* `Submission.status`
* `AnswerSlot.status`
* 回答カテゴリ
* メタデータ候補あり
* 画像あり
* 画像削除済み
* 不適切案件として削除済み
* 担当者
* 投稿日時

### 20.4 Submission Detail Screen

案件詳細画面は、管理画面における中心画面である。

表示する情報は以下である。

* 投稿画像
* 公開URL
* `Submission.status`
* 投稿日時
* 完了日時
* 画像削除日時
* 回答カテゴリごとの `AnswerSlot`
* 既存回答
* メタデータ候補
* 生メタデータまたは折りたたみ表示されたメタデータ
* 内部メモ
* 活動ログ
* ポイント履歴への導線
* 不適切案件の削除済み化ボタン

`AnswerSlot` ごとに提供する操作は以下である。

* `processing` にする
* `queued` に戻す
* `unknown` にする
* `skipped` にする
* `Answer` を作成する
* 既存 `Answer` を編集する
* 既存 `Answer` を削除する
* 既存判断に同意する
* `MetadataCandidate` を採用して `Answer` を作成する
* `MetadataCandidate` を無視する

MVPでは、公開前承認フローは導入しない。

`model` または `administrator` が作成した `Answer` は、原則として公開可能な回答結果として扱う。

問題のある回答は、事後的に編集、削除、ポイント調整、活動ログ確認で対応する。

## 21. Points and Agreements

`model` ロールユーザーの回答活動にはポイントを付与する。

`administrator` には、回答作業、状態変更、メタデータ候補採用、同意によるポイントを付与しない。

### 21.1 User Points

`users.points` は現在ポイントのキャッシュ値である。

正確な履歴は `point_transactions` を正とする。

```txt
users
- points
```

`points` は整数とし、初期値は `0` とする。

### 21.2 PointTransaction Reasons

MVPで使う `PointTransaction.reason` は以下である。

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

MVPのポイントルールは以下である。

```txt
Answer作成: +10
メタデータ候補を採用して回答した場合: +4
AnswerSlotを判定不能にする: +2
AnswerSlotを対象外にする: +2
Answer作成への同意: +5
メタデータ候補採用回答への同意: +2
判定不能への同意: +1
対象外への同意: +1
```

同意ポイントは、元の操作ポイントの半分とする。

半分にした結果が小数になる場合は、小数点以下を切り捨てる。

### 21.3 Agreement Rules

`Agreement` は、他の `model` ロールユーザーによる既存判断への同意を表す。

同意対象は以下である。

* 通常の `Answer`
* メタデータ候補採用によって作られた `Answer`
* `unknown` の状態判断
* `skipped` の状態判断

`queued` や `processing` は同意対象にしない。

同じユーザーは、同じ対象に対して1回だけ同意できる。

自分自身の回答や状態変更には同意できない。

MVPでは、`unknown` や `skipped` の判断者は `ActivityLog` を根拠に判定する。

必要になった場合は、将来的に `answer_slots.last_status_changed_by_id` を追加する。

## 22. Activity Logging

管理画面上の主要操作は `ActivityLog` に記録する。

`activity_logs` の主なカラムは以下である。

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

`actor_id` は操作した `User` を表す。

`subject_type` と `subject_id` は操作対象を表す。

`metadata` はJSONとして保存する。PostgreSQLでは `jsonb` を使う。

MVPで記録する主な `ActivityLog.action` は以下である。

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
submission.marked_inappropriate
submission.deleted
user.created
user.updated
user.role_changed
user.disabled
point_transaction.created
```

`ActivityLog.metadata` には、操作の理解に必要な情報を保存する。

保存してはならない情報は以下である。

* パスワード
* セッションID
* 認証トークン
* 秘密情報
* 生画像そのもの
* 不要な個人情報

MVPでは、完全な監査ログとして厳密に実装しなくてもよい。

ただし、重要操作の追跡に使える程度の情報は必ず残す。

## 23. Privacy and Abuse Prevention

未ログイン投稿を許可するため、悪用対策を最初から入れる。

投稿フォームでは、以下の投稿を禁止する。

* 晒し、嫌がらせ、攻撃、追跡を目的とした投稿
* 個人情報や機密情報が写っている画像の投稿
* NSFW画像、または性的・暴力的・差別的・攻撃的な画像の投稿
* 他人を不当に特定、評価、糾弾する目的の投稿
* スパム、宣伝、無関係な画像の大量投稿
* ファイル形式やアップロード処理の脆弱性を突く目的の投稿
* サービス運営が不適切と判断する投稿

VRChatユーザー名、チャット欄、通知、外部サービス名などが写っているだけでは、直ちに禁止対象とはしない。

ただし、それらが個人情報、機密情報、晒し、嫌がらせ、追跡、攻撃につながると判断される場合は、削除対象にできる。

### 23.1 Submission Form Notice

投稿フォームには、以下のような注意文を表示する。

```txt
投稿前に確認してください。

- 個人情報や機密情報が写っている画像は投稿しないでください。
- 晒し、嫌がらせ、追跡、攻撃を目的とした投稿は禁止です。
- NSFW画像や不適切な画像は投稿しないでください。
- 問題があると判断された画像は、運営判断で削除される場合があります。
- 回答は探偵モデルによる推定であり、正確性を保証するものではありません。
```

投稿画像の利用範囲については、以下も表示してよい。

```txt
投稿画像は、案件の調査、画像圧縮、メタデータ抽出、荒らし対策、運用上必要な確認のために利用します。
投稿画像を機械学習モデルの学習・訓練に使用することはありません。
投稿画像を外部の画像認識AI・生成AIサービスへ送信して判定することはありません。
```

投稿フォームでは、世界観よりも誤解防止と安全性を優先する。

### 23.2 Inappropriate Case Handling

`model` または `administrator` は、不適切案件を削除済み扱いにできる。

対象例は以下である。

* NSFW画像
* 嫌がらせ目的の投稿
* 晒し目的の投稿
* 個人情報や機密情報が写っている画像
* VRChat外の無関係な画像
* スパム投稿
* 法的または規約上問題になりうる画像

削除済み扱いでは、MVPでは以下を行う。

* 公開案件ページを利用不能にする
* 画像が残っている場合は削除する
* `image_purged_at` を設定する
* 必要に応じて `image_purge_reason` を設定する
* 必要に応じて `image_purged_by_id` を設定する
* `ActivityLog` に記録する

MVPでは、`Submission` レコードを物理削除しない。

公開側では `410 Gone` として扱う。

### 23.3 Abuse Reports

公開案件ページには、通報または削除依頼への導線を置く。

MVPでは、`AbuseReport` テーブルは必須にしない。

最初は、通報内容をメールまたは管理者通知へ送るだけでよい。

MVPで受け付ける内容は以下とする。

* 通報理由
* 任意の補足説明
* 任意の連絡先

将来的に必要になった場合は、`AbuseReport` テーブルを追加する。

## 24. Rate Limiting and Request Safety

未ログイン投稿を許可するため、投稿頻度制限を行う。

MVPで行う対策は以下である。

* ファイルサイズ上限を設ける
* JPEGとPNGのみを受け付ける
* 拡張子だけに依存しない
* content typeを検証する
* ファイルヘッダを検証する
* 画像として読み込めることを検証する
* SVG、動画、実行可能ファイル、その他の非対応形式を拒否する
* IPベースの投稿頻度制限を行う
* 同一IPからの短時間連続投稿を制限する
* honeypotフィールドを検討する

MVPではCAPTCHAを必須にしない。

ただし、スパムが増えた場合は導入してよい。

レート制限には、Rack::AttackやRedisなどを使ってよい。

投稿時のIPアドレスとUser-Agentは、レート制限、荒らし対策、不正投稿調査のために利用してよい。

ただし、公開画面には表示しない。

DBに保存する場合は、生IPアドレスの長期保存を避ける。

MVPでは、以下のどちらかを優先する。

```txt
submitter_ip_hash
submitter_user_agent_hash
```

生IPアドレスを保存する場合は、保存期間を限定し、管理者以外には表示しない。

## 25. Background Jobs

MVPでは、バックグラウンドジョブ基盤としてRails標準のActive Jobを使う。

ジョブ実行バックエンドにはSolid Queueを使う。

MVPでは、RedisやSidekiqなどの追加インフラを必須にしない。

バックグラウンドジョブは、リクエスト・レスポンス内で完了する必要がない保守処理、削除処理、将来的な通知処理、整合性修復処理に使う。

MVPで必須のバックグラウンドジョブは以下である。

```txt
PurgeCompletedSubmissionImagesJob
```

投稿時の画像処理は、MVPではバックグラウンドジョブにしない。

同期処理として残す対象は以下である。

```txt
画像検証
メタデータ抽出
SubmissionMetadata作成
AnswerSlot作成
MetadataCandidate作成
画像圧縮
Active Storageへのattach
```

理由は、圧縮前の元画像を永続保存しない設計であり、投稿完了時点で `/cases/:uuid` を表示可能な状態にするためである。

### 25.1 Job Backend

Active JobのバックエンドにはSolid Queueを使う。

Solid Queueを採用する理由は以下である。

* Rails標準のActive Jobと自然に統合できる
* Redisなどの追加ミドルウェアを必須にしなくてよい
* Railsアプリケーションと同じDB基盤でジョブを扱える
* MVPのジョブ量では十分に単純である
* 定期実行、遅延実行、キュー分離に対応しやすい
* 将来的にSidekiqなどへ移行する余地を残せる

MVPでは、ジョブ基盤を複雑にしすぎない。

大量のリアルタイム処理、厳密な低遅延処理、非常に高いジョブスループットはMVPの前提にしない。

### 25.2 Queue Policy

MVPでは、キューを少数に絞る。

初期キューは以下とする。

```txt
default
maintenance
```

`default` キューは、通常のアプリケーション用ジョブに使う。

MVPでは `default` キューに多くのジョブを置かない。

将来的に通知送信や軽い非同期処理を追加する場合に使う。

`maintenance` キューは、保守処理、削除処理、整合性修復処理に使う。

MVPでは、`PurgeCompletedSubmissionImagesJob` を `maintenance` キューで実行する。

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

### 25.3 Synchronous Submission Processing

投稿時の処理は、MVPでは同期的に行う。

対象は以下である。

```txt
画像アップロード
一時ファイル化
画像検証
圧縮前画像からメタデータ抽出
Submission作成
SubmissionMetadata作成
AnswerSlot作成
MetadataCandidate作成
画像圧縮
Active Storageへのattach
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

### 25.4 Why Not Async Image Upload Processing in MVP

投稿直後の画像処理をバックグラウンドジョブにする案はMVPでは採用しない。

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

### 25.5 PurgeCompletedSubmissionImagesJob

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
        SubmissionImagePurger.new(
          submission: submission,
          actor: nil,
          reason: "expired",
          triggered_by: "PurgeCompletedSubmissionImagesJob"
        ).call
      end
  end
end
```

実際の削除処理は、可能であれば `SubmissionImagePurger` に分離する。

ジョブは削除対象を探し、サービスオブジェクトを呼ぶ責務に寄せる。

### 25.6 Purge Timing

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

### 25.7 Idempotency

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

### 25.8 Retry and Failure Handling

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

### 25.9 Activity Logging from Jobs

バックグラウンドジョブが重要な状態変更を行う場合は、`ActivityLog` に記録する。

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

### 25.10 Interaction with Submission Status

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

### 25.11 Manual Image Deletion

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

```txt
SubmissionImagePurger
```

`SubmissionImagePurger` は、期限切れ削除、NSFW削除、プライバシー削除、手動削除の共通処理を持つ。

ジョブやControllerは、このサービスを呼び出すだけにしてよい。

### 25.12 Future Background Jobs

MVPでは必須にしないが、将来的に以下の保守ジョブを検討する。

```txt
ResetStaleProcessingAnswerSlotsJob
RecomputeSubmissionStatusesJob
CleanupTemporaryFilesJob
RetryFailedImagePurgeJob
RecalculateUserPointsJob
```

`ResetStaleProcessingAnswerSlotsJob` は、一定時間 `processing` のまま放置された `AnswerSlot` を `queued` に戻すジョブである。

MVPでは必須にしない。

人間のModelが回答するサービスであり、生活リズムや作業中断があるため、`processing` の自動解除は慎重に扱う。

`RecomputeSubmissionStatusesJob` は、`AnswerSlot.status` 群から `Submission.status` と `completed_at` を再集約する保守ジョブである。

通常フローでは、状態変更時に即時再集約するため、MVPでは必須にしない。

`CleanupTemporaryFilesJob` は、一時ファイルの残骸を削除するジョブである。

MVPでは、投稿処理内で `ensure` などを使い、元画像の一時ファイルを処理完了後に即削除する。

そのため、定期ジョブとしては必須にしない。

`RetryFailedImagePurgeJob` は、ストレージ障害などで画像削除に失敗した案件を再処理するジョブである。

MVPでは、通常のジョブ再試行とログ監視で対応する。

`RecalculateUserPointsJob` は、`PointTransaction` から `users.points` を再集計するジョブである。

ポイント不整合が発生した場合の修復用として将来的に追加してよい。

## 26. Service Objects

ControllerとJobを薄く保つため、以下のサービスオブジェクトを用意する。

```txt
PublicSubmissionCreator
ImageValidator
ImageMetadataExtractor
SubmissionMetadataBuilder
MetadataCandidateBuilder
ImageCompressor
SubmissionStatusRefresher
ActivityLogger
PointAwarder
AgreementCreator
InappropriateSubmissionMarker
SubmissionImagePurger
CompletedSubmissionImagePurger
```

MVPでは、すべてを最初から過度に抽象化する必要はない。

ただし、画像処理、メタデータ抽出、ポイント付与、活動ログ作成、画像削除処理はControllerやJobに直接書かない。

理由は、失敗処理、トランザクション、ログ記録、再利用性が重要になるためである。

特に画像削除処理は、期限切れ削除と手動削除で共通化する。

`PurgeCompletedSubmissionImagesJob` と管理画面の手動削除操作は、どちらも `SubmissionImagePurger` を呼び出す構成にする。

## 27. Database Implementation Notes

MVPではPostgreSQLを前提とする。

JSONデータには `jsonb` を使う。

`jsonb` を使う主なカラムは以下である。

```txt
submission_metadata.raw_metadata
activity_logs.metadata
point_transactions.metadata
```

主な一意制約は以下である。

```txt
submissions.uuid
users.login_id
agreements(user_id, subject_type, subject_id, kind)
```

主なindexは以下を検討する。

```txt
submissions.uuid
submissions.status
submissions.completed_at
submissions.image_purged_at
answer_slots.submission_id
answer_slots.answer_category_id
answer_slots.status
answers.answer_slot_id
answers.answered_by_id
metadata_candidates.answer_slot_id
metadata_candidates.source
metadata_candidates.external_id
activity_logs.actor_id
activity_logs.subject_type, activity_logs.subject_id
activity_logs.action
activity_logs.created_at
point_transactions.user_id
point_transactions.reason
point_transactions.created_at
users.role
users.points
```

User停止は、MVPでは `users.disabled_at` で表現する。

```txt
users
- disabled_at
```

`disabled_at` があるUserはログインできない。

Userの物理削除は慎重に扱う。

回答、活動ログ、ポイント履歴との整合性を保つため、MVPでは停止を優先する。

## 28. Public and Admin Display Separation

公開画面と管理画面では、同じ `Submission` を扱っていても表示可能な情報が異なる。

公開画面に表示してよい情報は以下である。

* 圧縮済み画像
* 案件の大まかな状態
* カテゴリごとの公開状態
* 公開可能な回答結果
* 推定であることの注意書き

管理画面で表示してよい情報は以下である。

* 圧縮済み画像
* 生メタデータ
* メタデータ候補
* 内部メモ
* 活動ログ
* ポイント履歴
* 回答者向け調査情報
* 削除操作
* User管理情報

公開画面に出してはいけない情報は以下である。

* 生メタデータ
* `MetadataCandidate.external_id`
* `raw_key`
* `raw_value`
* 内部メモ
* 活動ログ
* ポイント履歴
* 投稿者IPアドレス
* User-Agent
* パスワード関連情報
* セッション情報
* 管理者向け操作情報

## 29. Machine Learning and AI Boundaries

このサービスでは、画像内容の判定にAI・機械学習モデルを使わない。

以下を行わない。

* 投稿画像をAI画像認識で判定する
* 投稿画像からアバター候補をAIで推定する
* 投稿画像から衣装候補をAIで推定する
* 投稿画像を外部の画像認識AIサービスへ送信する
* 投稿画像を外部の生成AIサービスへ送信して判定する
* 投稿画像を機械学習モデルの学習・訓練に使う
* 投稿画像を学習用データセットとして扱う
* AIによるNSFW自動検出を行う

以下は行ってよい。

* 画像ファイルに含まれるメタデータを読み取る
* メタデータから候補を作る
* 画像を圧縮する
* ファイル形式を検証する
* 人間が画像を確認して推定する
* 人間が公開情報や既知情報を調査する

サービス全体について「AIを一切使っていない」とは表現しない。

開発、コーディング、ドキュメント作成、運用補助などでAI支援を使う可能性があるためである。

ただし、投稿画像の判定、画像内容解析、画像安全性判定、画像からの候補推定にはAI・機械学習モデルを使わない。

## 30. MVP Implementation Order

MVP実装は、以下の順序で進めるとよい。

1. Railsアプリの基本セットアップ
2. `User` 認証と `has_secure_password`
3. `Submission` と公開 `/cases/:uuid`
4. Active Storage設定
5. JPEG / PNG 検証
6. `AnswerCategory` 初期データ
7. `AnswerSlot` 自動作成
8. `Answer` 作成と公開表示
9. `Admin::` namespace とログイン画面
10. 案件一覧と案件詳細
11. `AnswerSlot.status` 遷移
12. `Submission.status` 集約
13. メタデータ抽出
14. `SubmissionMetadata` 保存
15. `MetadataCandidate` 作成
16. メタデータ候補採用
17. `ActivityLog`
18. `PointTransaction`
19. `Agreement`
20. 不適切案件の削除済み化
21. 期限切れ画像削除ジョブ
22. 通報導線
23. レート制限

画像処理やメタデータ抽出は外部コマンドに依存する可能性があるため、ローカル開発環境と本番環境の差に注意する。

## 31. Future Considerations

MVP後に検討する項目は以下である。

* `AbuseReport` テーブルによる通報管理
* 投稿者アカウント
* クリエイター本人アカウント
* メール通知またはDiscord通知
* 回答の公開前承認フロー
* `answers.visible`
* `answers.primary`
* `answers.review_status`
* `answers.superseded_at`
* `answer_slots.last_status_changed_by_id`
* ポイントランキング
* ポイント再集計ジョブ
* Solid QueueからSidekiqなどへの移行
* 失敗ジョブの管理画面
* PunditなどのPolicy層
* 外部URLの安全性チェック
* 複数画像投稿
* より高度な画像圧縮
* CDNまたはS3互換ストレージ最適化

ただし、これらはMVPの必須要件ではない。

MVPでは、未ログイン単一画像投稿、人間による回答、メタデータ候補、管理画面、活動ログ、ポイント、画像期限削除を優先する。
