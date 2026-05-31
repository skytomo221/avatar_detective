# ADR-0010: Admin Interface and Review Workflow

## Status

Proposed

## Context

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、人間が画像を確認して推定結果を回答するRailsアプリケーションである。

公開画面では、未ログイン利用者が画像を投稿し、UUID付きの案件ページ `/cases/:uuid` で結果を確認できる。

一方で、実際の判定作業、メタデータ候補の確認、回答作成、回答枠の状態変更、不適切案件の削除済み化、ユーザー管理、カテゴリ管理、ポイント調整などは、ログイン済みの `model` または `administrator` ロールユーザーが行う。

このログイン済みユーザー向けの作業領域を、このADRでは「管理画面」と呼ぶ。

ここでいう管理画面は、URL path に `/admin` が付いている画面という意味ではない。

管理画面とは、未ログイン利用者向けの公開画面とは異なり、ログイン済みの `model` または `administrator` が案件処理や運用管理を行うための画面群である。

このサービスでは、画像内容の判定にAI・機械学習モデルを使わない。

回答は、人間の `model` ロールユーザー、または回答作業も行える `administrator` ロールユーザーが行う。

ユーザー向けには回答主体を「探偵モデル」と呼ぶが、内部実装では `User.role = model` または `User.role = administrator` として扱う。

既存設計では、`AnswerSlot` がカテゴリごとの判定状態の正であり、案件全体の表示用状態は `AnswerSlot.status` から算出される。

また、メタデータ由来の情報は最終回答ではなく `MetadataCandidate` として扱い、ModelまたはAdministratorが確認してから `Answer` に採用する。

MVPでは、回答承認フローや公開前レビューを重くしすぎず、信頼済みのModelが回答した内容を原則として公開結果に反映する。

ただし、不適切回答、誤回答、不適切画像、NSFW画像、晒し目的の投稿、ポイント不正などに対応できるよう、Administratorによる事後レビューと操作履歴確認を可能にする必要がある。

管理画面を実装するにあたり、Rails上のController構造とURL設計を分けて考える必要がある。

一般的には `/admin/submissions` のようにURL pathへ `/admin` prefixを付ける構成もある。

しかし、`/admin` というURL prefixは認可境界ではない。

実際のアクセス制御は、URLの見た目ではなく、ログイン状態と `User.role` によって行う。

そのため、このアプリケーションでは、管理画面用Controllerは `Admin::` namespace に置きつつ、URL pathには原則として `/admin` prefixを付けない構成を採用する。

## Decision

管理画面用Controllerは `Admin::` namespace に置く。

ただし、URL pathには原則として `/admin` prefixを付けない。

Rails routesでは、`scope module: :admin, as: :admin` を使い、URL path、Controller namespace、route helper名を分離する。

この方針により、URLは `/submissions` や `/users` のように短く保ちつつ、Controllerは `Admin::SubmissionsController` や `Admin::UsersController` として公開画面用Controllerから分離する。

route helperには `admin_` prefixを付ける。

これにより、URL pathに `/admin` がなくても、Rails内部では管理画面用routeであることを明確にできる。

MVPでは、管理画面を「案件を処理するための作業台」として設計する。

`model` と `administrator` は、管理画面から案件一覧と案件詳細を確認できる。

`model` は、回答作業、不適切案件の削除済み化、自分または担当案件に関連する操作を行える。

`administrator` は、Modelができる作業をすべて行える。

さらに、AdministratorはUser管理、Model管理、AnswerCategory管理、ポイント手動調整、広範な活動ログ確認、不適切な回答や同意の削除などを行える。

ただし、Administratorが回答作業を行ってもポイントは付与しない。

MVPでは、Administratorによる公開前承認フローは導入しない。

ModelまたはAdministratorが `Answer` を作成した場合、その回答は原則として公開可能な回答結果として扱う。

不適切な回答、誤回答、不適切なURL、晒しにつながる情報などが見つかった場合は、Administratorが事後的に編集、削除、ポイント調整、活動ログ確認を行う。

ModelまたはAdministratorは、不適切案件を削除済み扱いにできる。

不適切案件の削除済み化では、MVPでは `Submission` を物理削除しない。

公開案件ページを利用不能にし、画像が残っている場合は削除し、活動ログに記録する。

管理画面上の主要操作は `ActivityLog` に記録する。

ポイント付与対象操作は `PointTransaction` に接続する。

## Scope

このADRで決定する範囲は、管理画面の基本構成と、案件処理・レビュー作業の運用方針である。

具体的には以下を決定する。

* 管理画面用Controllerを `Admin::` namespace に置く
* URL pathには原則として `/admin` prefixを付けない
* route helperには `admin_` prefixを付ける
* 管理画面の主要画面を定義する
* Modelの案件処理フローを定義する
* Administratorの事後レビュー方針を定義する
* MVPでは公開前承認フローを導入しない
* ModelまたはAdministratorによる不適切案件の削除済み化を許可する
* Administratorの回答作業にはポイントを付与しない
* 管理画面上の主要操作を活動ログに記録する

このADRでは、以下の詳細は決定しない。

* 具体的な画面デザイン
* CSSやフロントエンドコンポーネント設計
* 詳細なポイント付与単価
* `ActivityLog` と `PointTransaction` の完全なテーブル設計
* 回答承認フローの詳細
* 通知連携
* 投稿者アカウント
* クリエイター本人アカウント
* 外部URLの安全性チェック実装

これらは必要に応じて別ADRまたは実装時に扱う。

## Routing Policy

管理画面用Controllerは `Admin::` namespace にまとめる。

ただし、URL pathには `/admin` prefixを付けない。

概念的なルーティングは以下とする。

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

この構成では、主なURLは以下のようになる。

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

一方で、Controllerは以下のように分離する。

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

このルーティング例は方針を示すものであり、実装時に分割や命名を調整してよい。

公開側の `/cases/:uuid` は維持する。

管理画面では内部IDを使ってもよいが、案件詳細には公開URL `/cases/:uuid` へのリンクを表示する。

将来的に、公開ユーザー向けの `/users` や公開投稿一覧としての `/submissions` が必要になった場合は、管理画面側のURLを再検討してよい。

ただし、MVPでは一般利用者向けのアカウント登録や公開案件一覧を作らないため、管理画面側で `/users` や `/submissions` を使ってよい。

## Why Use Admin Controller Namespace

管理画面用Controllerを `Admin::` namespace に置く理由は、URLに `/admin` を付けるためではない。

理由は、公開画面と管理画面の責務をRails内部で分離するためである。

公開画面では、未ログイン利用者やURLを知っている人に見せてよい情報だけを扱う。

管理画面では、ModelやAdministratorが、生メタデータ、メタデータ候補、内部メモ、活動ログ、ポイント履歴、削除操作、User管理などを扱う。

同じ `Submission` を扱っていても、公開画面と管理画面では表示してよい情報と操作できる内容が大きく異なる。

そのため、以下のようにControllerを分ける。

```txt
公開画面:
- CasesController

管理画面:
- Admin::SubmissionsController
- Admin::AnswerSlotsController
- Admin::AnswersController
- Admin::MetadataCandidatesController
```

この構成により、`CasesController` に管理画面用の処理が混ざることを避けられる。

また、`Admin::BaseController` を用意することで、管理画面全体に共通する認証、認可、layout、共通メニューなどをまとめられる。

例:

```rb
class Admin::BaseController < ApplicationController
  layout "admin"

  before_action :require_login
  before_action :require_model_or_administrator
end
```

管理画面用Controllerは、この `Admin::BaseController` を継承する。

```rb
class Admin::SubmissionsController < Admin::BaseController
end

class Admin::AnswersController < Admin::BaseController
end
```

これにより、管理画面に必要な共通処理を一箇所に集約できる。

Viewも以下のように分離できる。

```txt
app/views/cases/
app/views/admin/submissions/
app/views/admin/answers/
app/views/admin/users/
```

Layoutも公開画面と管理画面で分けられる。

```txt
app/views/layouts/application.html.erb
app/views/layouts/admin.html.erb
```

以上の理由から、URL pathに `/admin` を付けない場合でも、Controller namespaceとしての `Admin::` は採用する。

## Public and Admin Separation

公開画面と管理画面は、URL prefixではなく、Controllerと認可で分離する。

公開画面は以下を担当する。

* 画像投稿フォームの表示
* 案件作成
* UUID付き案件ページの表示
* 公開可能な回答結果の表示
* 案件状態の表示
* 画像削除後の `410 Gone`

管理画面は以下を担当する。

* ログイン
* ダッシュボード表示
* 案件一覧
* 案件詳細
* 画像確認
* 生メタデータ確認
* メタデータ候補確認
* メタデータ候補採用
* 回答作成
* 回答編集
* 回答削除
* 回答への同意
* 回答枠状態変更
* 不適切画像削除
* 不適切案件の削除済み化
* 活動ログ確認
* ポイント履歴確認
* User管理
* AnswerCategory管理

公開画面では、内部情報を表示しない。

公開画面に表示しない情報は以下である。

* 生メタデータ
* メタデータ候補
* 内部メモ
* 活動ログ
* ポイント履歴
* 回答者向け調査情報
* 管理者向け操作情報

## Authentication

管理画面にアクセスするにはログインが必要である。

MVPでは、一般利用者向けのアカウント登録は作らない。

ログインできるのは、`User` として登録された `model` または `administrator` のみとする。

未ログインで管理画面用URLへアクセスした場合は、ログイン画面へリダイレクトする。

ログイン画面のURLは `/login` とする。

Controllerは `Admin::SessionsController` とする。

```txt
GET    /login   -> Admin::SessionsController#new
POST   /session -> Admin::SessionsController#create
DELETE /session -> Admin::SessionsController#destroy
```

`Admin::SessionsController` は、未ログイン利用者がアクセスするため、`Admin::BaseController` のログイン必須処理からは外す。

例:

```rb
class Admin::SessionsController < ApplicationController
  layout "admin"
end
```

## Authorization

管理画面の認可は、`User.role` によって行う。

MVPでは、シンプルなController helperで実装してよい。

例:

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

Administrator専用Controllerでは、`require_administrator` を追加する。

例:

```rb
class Admin::UsersController < Admin::BaseController
  before_action :require_administrator
end
```

将来的に権限が複雑になった場合は、PunditなどのPolicy層を導入してもよい。

ただし、MVPでは `model` と `administrator` の2ロールを前提にし、過剰な抽象化は避ける。

## Role Behavior

### Model Role

`model` ロールユーザーは、人間の回答者として管理画面を利用する。

Modelができることは以下である。

* 管理画面にログインする
* ダッシュボードを見る
* 案件一覧を見る
* 案件詳細を見る
* 投稿画像を確認する
* 生メタデータを見る
* メタデータ候補を見る
* メタデータ候補を採用する
* メタデータ候補を無視する
* AnswerSlotの状態を変更する
* Answerを作成する
* Answerを編集する
* Answerを削除する
* 既存Answerに同意する
* `unknown` 判断に同意する
* `skipped` 判断に同意する
* 不適切な画像を削除する
* 不適切案件を削除済み扱いにする
* 自分のポイントを確認する
* 自分の活動ログを確認する

Modelができないことは以下である。

* Userを作成する
* Userを編集する
* Userを削除または停止する
* 他ユーザーのロールを変更する
* AnswerCategoryを管理する
* ポイントを手動調整する
* システム設定を変更する

Modelによる回答作成、メタデータ候補採用、`unknown`、`skipped`、同意にはポイントを付与できる。

ポイント付与の詳細は、ポイントと活動ログのADRで扱う。

### Administrator Role

`administrator` ロールユーザーは、サービス運用者として管理画面を利用する。

Administratorは、Modelができる回答作業も実行できる。

Administratorができることは以下である。

* Modelができることすべて
* Userを作成する
* Userを編集する
* Userを停止する
* Userを削除する
* Userのロールを変更する
* Modelユーザーを管理する
* AnswerCategoryを作成する
* AnswerCategoryを編集する
* AnswerCategoryを削除する
* ポイントを手動調整する
* 他ユーザーのポイント履歴を見る
* 他ユーザーの活動ログを見る
* 管理上必要な内部情報を確認する

AdministratorはModelのように回答作業を行える。

ただし、Administrator権限で実行した回答作業には、原則としてポイントを付与しない。

理由は、Administratorは運用権限を持つ立場であり、ポイント競争やランキング上の参加者として扱わないためである。

必要であれば、活動ログには記録する。

```txt
Administratorの回答作業:
- ActivityLogには記録する
- PointTransactionは原則作成しない
- users.pointsは増やさない
```

管理者自身もModelとしてポイント対象にしたい場合は、将来的に別ADRで再検討する。

## Main Admin Screens

MVPで用意する管理画面は以下とする。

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

### Login Screen

ログイン画面である。

MVPでは、`login_id` とパスワードでログインする。

一般利用者向けのユーザー登録導線は作らない。

### Dashboard Screen

管理画面の入口である。

以下を表示する。

* 判定キュー待ち案件数
* 判定中案件数
* 最近投稿された案件
* 最近回答された案件
* メタデータ候補あり案件
* 画像削除済み案件
* 不適切案件として削除済み扱いになった案件

MVPでは、詳細なグラフやランキングは必須にしない。

ただし、Modelがすぐに作業を始められるよう、判定キュー待ち案件への導線を置く。

### Submission Index Screen

案件一覧画面である。

`model` と `administrator` が閲覧できる。

以下の情報を表示する。

* 内部ID
* UUID
* サムネイルまたは画像有無
* 表示用ステータス
* 投稿日時
* 完了日時
* 画像削除日時
* 回答枠ごとの状態概要
* メタデータ候補の有無
* 担当中のModel

以下の絞り込みを用意してよい。

* 表示用ステータス
* `AnswerSlot.status`
* 回答カテゴリ
* メタデータ候補あり
* 画像あり
* 画像削除済み
* 不適切案件として削除済み
* 担当者
* 投稿日時

MVPでは、全文検索や高度なクエリビルダーは必須にしない。

### Submission Detail Screen

案件詳細画面である。

管理画面における中心画面とする。

以下を表示する。

* 投稿画像
* 公開URL
* 表示用ステータス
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

`AnswerSlot` ごとに、以下の操作を提供する。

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

管理画面では、公開画面に表示しない内部情報も確認できる。

ただし、パスワード、セッション情報、秘密情報などを表示してはならない。

### User Management Screen

User管理画面である。

Administratorのみが利用できる。

以下を行える。

* User作成
* User編集
* User停止
* User削除または無効化
* ロール変更
* ポイント確認
* 活動ログ確認
* ポイント履歴確認

MVPでは、Userの物理削除よりも停止を優先する。

理由は、回答、活動ログ、ポイント履歴との整合性を保つためである。

### AnswerCategory Management Screen

回答カテゴリ管理画面である。

Administratorのみが利用できる。

以下を行える。

* カテゴリ名の編集
* アイコンの編集
* 表示順の編集
* カテゴリ追加
* カテゴリ停止または非表示化

MVPでは、既存カテゴリの物理削除は慎重に扱う。

理由は、既存の `AnswerSlot` や `Answer` と紐づいている可能性があるためである。

### ActivityLog Screen

活動ログ確認画面である。

Administratorは全体ログを閲覧できる。

Modelは、MVPでは自分の活動ログ、または自分が閲覧可能な案件に紐づくログだけを閲覧できるようにしてよい。

MVPでは、全Modelに全活動ログを見せる必要はない。

活動ログでは以下を確認できる。

* 操作者
* 操作対象
* 操作種別
* 操作日時
* 補足メタデータ

### PointTransaction Screen

ポイント履歴確認画面である。

Administratorは全体のポイント履歴を閲覧できる。

Modelは自分のポイント履歴を閲覧できるようにしてよい。

ポイント手動調整はAdministratorのみが行える。

Administrator自身が回答作業を行っても、ポイント履歴は作成しない。

ただし、Administratorによる手動ポイント調整は `PointTransaction` として記録する。

## Model Workflow

Modelの基本作業フローは以下とする。

```txt
Model
  ↓
管理画面にログイン
  ↓
判定キュー待ち案件を見る
  ↓
案件詳細を開く
  ↓
必要に応じてAnswerSlotをprocessingにする
  ↓
画像、メタデータ候補、既存回答、内部メモを見る
  ↓
カテゴリごとに回答または状態変更を行う
  ↓
ActivityLogを記録する
  ↓
ポイント対象操作であればPointTransactionを作成する
  ↓
Submission.completed_atを再計算する
```

Modelは、回答できる場合は `Answer` を作成する。

回答できない場合は `AnswerSlot.status` を `unknown` にする。

そのカテゴリが対象外の場合は `AnswerSlot.status` を `skipped` にする。

メタデータ候補が有用な場合は、候補を採用して `Answer` を作成する。

既存回答や状態判断が妥当であると判断した場合は、同意を作成できる。

Modelは、NSFW画像、不適切画像、晒し目的の投稿、嫌がらせ目的の投稿などを見つけた場合、その案件を削除済み扱いにできる。

この操作は活動ログに記録する。

## Administrator Workflow

Administratorは、Modelができる回答作業をすべて行える。

また、Administratorは以下の管理作業を行える。

* User管理
* Model管理
* AnswerCategory管理
* 不適切回答の削除
* 不適切同意の削除または無効化
* ポイント手動調整
* 活動ログ確認
* ポイント履歴確認
* 不適切案件の削除済み化

Administratorが回答作業を行う場合、管理画面上ではModelと同じUIを使ってよい。

ただし、Administratorの回答作業にはポイントを付与しない。

Administratorの操作は活動ログに記録する。

公開画面では、Administratorが回答した場合も、通常の探偵モデルによる推定として扱う。

管理画面では、回答者のロールが `administrator` であることを確認できる。

## Review Model

MVPでは、公開前承認フローを導入しない。

つまり、`Answer` 作成後にAdministratorの承認を待ってから公開する、という状態は作らない。

ModelまたはAdministratorが作成した回答は、原則として公開可能な回答結果として扱う。

MVPでは、信頼済みModelだけが回答できる前提にする。

公開前承認を導入しない理由は以下である。

* MVPの実装を小さく保つため
* 信頼できるModelだけを招待する前提で始めるため
* `Answer` の `review_status` や `visible` を必須にしない既存設計と整合させるため
* 回答作業のテンポを落とさないため
* Administratorのレビュー負荷を増やしすぎないため

ただし、事後レビューは行えるようにする。

Administratorは、問題のある回答、URL、同意、ポイント付与、案件削除操作を後から確認し、必要に応じて修正できる。

将来的に回答品質レビューや承認フローが必要になった場合は、`answers.review_status`、`answers.visible`、`answers.primary`、`answers.superseded_at` などの追加を別ADRで検討する。

## Public Display Policy

公開画面では、管理画面の内部情報を表示しない。

公開案件ページに表示してよい情報は以下とする。

* 圧縮済み画像
* 案件の大まかな状態
* カテゴリごとの公開状態
* 公開可能な回答結果
* 回答が推定であることの注意書き

公開案件ページに表示しない情報は以下とする。

* 生メタデータ
* メタデータ候補
* 内部メモ
* 活動ログ
* ポイント履歴
* 管理者向け操作情報
* 回答者向け調査メモ
* 非公開にすべきユーザー情報

回答結果には、必要に応じて探偵モデルの表示名を出してよい。

ただし、MVPではポイントや同意数を公開画面に表示しない。

理由は、ポイントや同意数が回答の正確性を保証するものではないためである。

不適切案件として削除済み扱いになった案件や、画像削除済みの案件は、公開側では `410 Gone` として扱ってよい。

## Inappropriate Case Handling

ModelまたはAdministratorは、不適切案件を削除済み扱いにできる。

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

理由は、活動ログ、ポイント履歴、回答履歴、管理確認のためである。

物理削除が必要な場合は、Administrator限定の別操作として将来的に検討する。

## Metadata Candidate Handling

管理画面では、`MetadataCandidate` を回答候補として表示する。

メタデータ候補は最終回答ではない。

ModelまたはAdministratorが確認し、必要に応じて採用、修正、無視する。

候補を採用する場合は、候補の値をもとに `Answer` を作成する。

候補採用後、対象の `AnswerSlot.status` を `answered` にする。

候補を採用しても、Administratorにはポイントを付与しない。

候補を採用したModelには、別ADRで定義するポイントを付与してよい。

候補を無視した場合も、必要に応じて活動ログに記録する。

MVPでは、候補無視UIは必須ではない。

ただし、後から候補が不要だった理由を確認したくなる可能性があるため、実装余地を残す。

## Answer Operations

管理画面では、`AnswerSlot` に対して複数の `Answer` を作成できる。

これは、同じカテゴリ内に複数人、複数衣装、複数アクセサリ、複数候補が存在する場合に対応するためである。

`Answer` 作成時には以下を入力できるようにする。

* 名前
* URL
* 対象ラベル
* 確信度
* 表示順

MVPでは `answers.note` は作らない。

回答ごとの非公開補足が必要な場合は、`AnswerSlot.note` や `ActivityLog.metadata` に寄せる。

URLを公開する場合は、晒し、個人情報、不適切リンクにつながらないように注意する。

MVPでは、Modelも既存回答を編集・削除できる。

ただし、回答編集・回答削除は活動ログに記録する。

将来的に回答品質レビューが必要になった場合は、回答削除や回答編集をAdministrator限定にしてもよい。

## AnswerSlot Operations

管理画面では、`AnswerSlot.status` を変更できる。

利用する状態は以下である。

```txt
queued     → 判定キュー待ち
processing → 判定中
unknown    → 判定不能
answered   → 回答済み
skipped    → 対象外
```

`AnswerSlot.status` はカテゴリ別判定状態の正である。

状態変更時には、必要に応じて以下を行う。

* `assigned_to_id` を設定する
* `processing_started_at` を設定する
* `answered_at` を設定する
* `note` に理由を記録する
* 活動ログに記録する
* ポイント対象操作であればポイントを付与する
* `Submission.completed_at` を再計算する

Administratorが状態変更した場合は、活動ログには記録するが、ポイントは付与しない。

## Agreements in Admin

管理画面では、既存の `Answer` または状態判断に同意できる。

同意は、回答品質の補助的な確認として扱う。

MVPでは、同意対象は以下とする。

* 通常の `Answer`
* メタデータ候補採用によって作られた `Answer`
* `unknown` の状態判断
* `skipped` の状態判断

`queued` や `processing` は同意対象にしない。

Modelが同意した場合、別ADRで定義するポイントを付与してよい。

Administratorが同意した場合、ポイントは付与しない。

同じユーザーは、同じ対象に複数回同意できない。

自分自身の回答や状態判断には同意できない。

MVPで状態判断者の判定が難しい場合は、活動ログや `last_status_changed_by_id` の追加を将来的に検討する。

## Activity Logging

管理画面上の主要操作は `ActivityLog` に記録する。

記録対象の例は以下である。

* `answer.created`
* `answer.updated`
* `answer.deleted`
* `answer_slot.status_changed`
* `answer_slot.assigned`
* `answer_slot.unassigned`
* `metadata_candidate.adopted`
* `metadata_candidate.ignored`
* `agreement.created`
* `agreement.deleted`
* `submission.image_purged`
* `submission.marked_inappropriate`
* `submission.deleted`
* `user.created`
* `user.updated`
* `user.role_changed`
* `user.disabled`
* `point_transaction.created`

`ActivityLog.metadata` には、操作の理解に必要な情報を保存する。

ただし、以下は保存しない。

* パスワード
* セッションID
* 認証トークン
* 秘密情報
* 生画像そのもの
* 不要な個人情報

MVPでは、活動ログを完全な監査ログとして厳密に実装しなくてもよい。

ただし、重要操作の追跡に使える程度の情報は必ず残す。

## Point Handling

ポイント付与対象は `model` ロールユーザーに限定する。

Administratorには、回答作業、状態変更、メタデータ候補採用、同意によるポイントを付与しない。

実装上は、ポイント付与処理の入口で対象ユーザーが `model` であることを確認する。

概念例は以下である。

```rb
class PointAwarder
  def initialize(user:, reason:, activity_log: nil, metadata: {})
    @user = user
    @reason = reason
    @activity_log = activity_log
    @metadata = metadata
  end

  def call
    return nil unless @user.model?

    # PointTransactionを作成し、users.pointsを更新する。
  end
end
```

Administratorによるポイント手動調整は例外である。

この場合、ポイントを受け取る対象は通常Modelであり、操作主体はAdministratorである。

ポイント手動調整は `PointTransaction` と `ActivityLog` の両方に記録する。

## Data Consistency

管理画面で回答や状態変更を行う場合は、関連する更新をトランザクションで扱う。

たとえば、回答作成では以下を同一トランザクションに含める。

* `Answer` 作成
* `AnswerSlot.status` の `answered` への更新
* `answered_at` の設定
* `ActivityLog` 作成
* `PointTransaction` 作成
* `users.points` 更新
* `Submission.completed_at` 再計算

ただし、Administratorの回答作業では `PointTransaction` と `users.points` 更新を行わない。

不適切案件の削除済み化では、以下を可能な範囲で一貫させる。

* 画像削除
* `image_purged_at` の設定
* `image_purge_reason` の設定
* `image_purged_by_id` の設定
* 公開停止状態の設定
* `ActivityLog` 作成

画像削除は外部ストレージやActive Storageの非同期処理を含む場合があるため、失敗時の再試行を考慮する。

## Rationale

このサービスでは、人間のModelが案件を確認し、カテゴリごとに回答する。

そのため、管理画面は単なる管理者用設定画面ではなく、回答作業の中心となる作業台である必要がある。

`AnswerSlot` ごとに状態や回答を管理する設計にしているため、管理画面でも `AnswerSlot` を中心に作業できる構成が自然である。

管理画面用Controllerを `Admin::` namespace に置く理由は、公開画面と管理画面で扱う情報と責務が異なるためである。

公開画面では、圧縮済み画像、公開可能な回答、状態表示だけを扱う。

管理画面では、生メタデータ、メタデータ候補、内部メモ、活動ログ、ポイント履歴、削除操作、User管理などを扱う。

これらを同じControllerに混ぜると、公開してはいけない情報を誤って扱う危険が増える。

したがって、Rails内部では `Admin::` namespace によって管理画面用の責務を分離する。

一方で、URL pathに `/admin` prefixを付けることは必須ではない。

`/admin` は認可境界ではなく、アクセス制御はログイン状態と `User.role` によって行うためである。

Railsでは `scope module: :admin, as: :admin` を使うことで、URL pathを短く保ちながら、Controller namespaceとroute helper名では管理画面用であることを明確にできる。

MVPでは、信頼できるModelだけが回答できる前提にする。

そのため、すべての回答をAdministratorが公開前に承認するフローは導入しない。

公開前承認を入れると、`review_status`、`visible`、差し戻し、承認者、承認日時などの設計が必要になり、MVPの範囲を大きく超える。

一方で、不適切回答や誤回答を放置するべきではない。

そのため、事後レビューとして、Administratorが活動ログ、ポイント履歴、回答、同意、案件状態を確認し、必要に応じて修正できるようにする。

また、不適切画像を最初に発見するのは、案件を見ているModelである可能性が高い。

NSFW画像や晒し目的の投稿は、発見した時点で素早く公開停止・画像削除できるほうが安全である。

そのため、不適切案件の削除済み化はModelにも許可する。

ただし、MVPではSubmissionを物理削除せず、内部記録を残す。

これにより、誤削除、荒らし対応、ポイント処理、監査確認に対応しやすくなる。

AdministratorはModelと同じ回答作業を行えるが、ポイントは付与しない。

理由は、Administratorは運用管理者であり、ポイントランキングや回答インセンティブの対象から外したほうが、権限と報酬の境界が明確になるためである。

## Consequences

### Positive

* 管理画面が回答作業の中心として機能する
* 公開画面用Controllerと管理画面用Controllerを分離できる
* `Admin::BaseController` に認証、認可、layout、共通処理を集約できる
* URL pathに `/admin` prefixを付けずに済む
* route helper名に `admin_` prefixを付けられる
* Modelが案件を素早く処理できる
* Administratorも必要に応じて回答作業を行える
* Administratorにはポイントを付与しないため、管理権限と報酬を分離できる
* MVPで公開前承認フローを作らずに済む
* 実装量を抑えられる
* 信頼済みModel前提の軽い運用を始めやすい
* 不適切案件をModelが早期に削除済み扱いにできる
* 活動ログにより、後から操作を確認できる
* ポイント履歴と管理操作を追跡しやすい
* 将来的な回答品質レビューや承認フローに拡張しやすい

### Negative

* URLだけを見ると管理画面か公開画面か分かりにくい場合がある
* `/users` や `/submissions` が将来的な公開URLと衝突する可能性がある
* `scope module: :admin, as: :admin` の意図を知らないとroutesが少し分かりにくい
* Modelによる不適切案件の削除済み化には誤操作リスクがある
* 管理画面の操作範囲が広くなる
* ActivityLogやPointTransactionとの接続により、回答処理が複雑になる
* Administratorの回答活動はポイントとして可視化されない
* 事後レビューを怠ると、不適切回答や不適切URLが残る可能性がある

### Neutral

* MVPではModelを信頼済みユーザーに限定する
* MVPでは公開前承認フローを持たない
* MVPでは詳細なランキングやレビュー画面は必須にしない
* MVPでは同意数を公開画面に表示しない
* 将来的に承認フローを追加してもよい
* 将来的に回答の公開・非公開制御を追加してもよい
* 将来的にModelの権限を細分化してもよい
* 将来的に `/admin` path prefix が必要になった場合はroutesを変更してよい

## Alternatives Considered

### Use `/admin` Path Prefix

`/admin/submissions`、`/admin/users` のように、管理画面URLに `/admin` prefixを付ける案。

管理画面であることがURLから分かりやすい。

また、Railsの `namespace :admin` と対応しやすい。

しかし、`/admin` は認可境界ではない。

実際のアクセス制御はControllerで行う必要がある。

また、URLが長くなり、管理画面のすべてのrouteが `/admin` に依存する。

このサービスでは、Controller namespaceとroute helperで管理画面用実装を分離できれば十分であるため、MVPでは採用しない。

### Use `namespace :admin`

Railsの `namespace :admin` を使う案。

例:

```rb
namespace :admin do
  resources :submissions
  resources :users
end
```

この場合、URL、Controller namespace、route helperがすべて `admin` で統一される。

```txt
URL: /admin/submissions
Controller: Admin::SubmissionsController
Helper: admin_submissions_path
```

分かりやすいが、URL pathにも `/admin` が付く。

今回の方針では、URL pathには `/admin` を付けず、Controller namespaceとhelperだけを `admin` にしたいため採用しない。

### Use No Admin Controller Namespace

管理画面用Controllerも `SubmissionsController`、`UsersController` のようにトップレベルに置く案。

URLとControllerが一致し、単純に見える。

しかし、公開画面のControllerと管理画面のControllerの責務が混ざりやすい。

特に `CasesController` と `SubmissionsController`、公開用と管理用の表示ロジックが増えると、実装上の境界が曖昧になる。

また、管理画面全体に共通する認証、認可、layout、共通メニューをまとめる場所も弱くなる。

そのため採用しない。

### Require Administrator Approval Before Publishing Answers

すべての回答をAdministratorが承認してから公開する案。

品質管理には有利である。

しかし、MVPでは実装が重くなる。

また、回答作業のテンポが悪くなり、Administratorの負荷も高くなる。

信頼済みModelだけが回答できる前提で始めるため、MVPでは採用しない。

### Make Admin Interface Administrator-Only

管理画面をAdministratorだけが使い、Modelには別の回答画面を用意する案。

権限境界は明確になる。

しかし、MVPでは画面が分かれて実装量が増える。

Modelも案件詳細、回答枠、候補、内部メモを確認する必要があるため、管理画面を共通の作業台として使うほうが単純である。

そのため採用しない。

### Allow Public Users to Help Identify Cases

未ログイン利用者や一般ユーザーが回答に参加できるようにする案。

回答数は増える可能性がある。

しかし、荒らし、誤回答、晒し目的の回答、不適切URLの投稿が起きやすい。

このサービスでは人間による回答品質と安全性を重視するため、MVPでは採用しない。

### Let Administrator Earn Points

Administratorも回答作業を行った場合にポイントを得る案。

管理者の回答活動も可視化できる。

しかし、Administratorはポイント手動調整やユーザー管理などの強い権限を持つ。

そのため、ポイントランキングや回答インセンティブの対象にすると、権限と報酬の境界が曖昧になる。

Administratorの回答作業は活動ログには残すが、ポイントは付与しない。

### Physically Delete Inappropriate Submissions

不適切案件を見つけたら `Submission` レコードごと物理削除する案。

公開停止としてはわかりやすい。

しかし、活動ログ、ポイント履歴、回答履歴、管理上の確認履歴が失われる。

誤削除や荒らし対応の確認もしにくくなる。

そのため、MVPでは物理削除せず、削除済み扱いとして内部記録を残す。

## Security and Privacy Considerations

管理画面はログイン必須にする。

管理画面にアクセスできるのは、`model` または `administrator` ロールユーザーに限定する。

User管理、Model管理、AnswerCategory管理、ポイント手動調整はAdministrator限定にする。

公開画面には、生メタデータ、内部メモ、活動ログ、ポイント履歴、管理者向け情報を表示しない。

URL pathに `/admin` がないことを理由に、管理画面のアクセス制御を弱めてはならない。

不適切案件の削除済み化は、ModelまたはAdministratorが行える。

この操作は必ず活動ログに記録する。

削除済み扱いになった案件は、公開画面で内容を表示しない。

画像が残っている場合は削除する。

管理画面では、削除済み案件であること、削除日時、削除理由、操作したユーザーを確認できるようにする。

Administratorの回答作業にはポイントを付与しない。

ポイント手動調整はAdministratorのみが行える。

`ActivityLog.metadata` には、秘密情報や不要な個人情報を保存しない。

外部URLを回答として登録する場合は、不適切リンク、晒し、個人情報につながらないよう注意する。

MVPでは自動URL安全性チェックは必須にしないが、Administratorが不適切回答を削除できるようにする。

## Future Considerations

将来的に以下を検討できる。

* 回答承認フロー
* 回答差し戻し
* `answers.visible`
* `answers.review_status`
* `answers.primary`
* `answers.superseded_at`
* Model権限の細分化
* 不適切案件削除の承認フロー
* 誤削除の復旧フロー
* 画像削除前の確認ステップ
* ActivityLogの検索UI強化
* ActivityLogのCSVエクスポート
* ポイント履歴の再集計画面
* 回答品質レビュー画面
* Agreement数を使った管理画面上の品質指標
* Modelランキング
* 月間活動量ダッシュボード
* 投稿者からの削除依頼受付
* クリエイター本人からの修正依頼受付
* URL安全性チェック
* レート制限やスパム対策の管理画面
* PunditなどのPolicy層導入
* `/admin` path prefixへの変更
* 管理画面用サブドメインの導入
* 公開ユーザーアカウント導入時のURL再設計

ただし、MVPでは以下を採用する。

* 管理画面用Controllerは `Admin::` namespace に置く
* URL pathには `/admin` prefixを付けない
* route helperには `admin_` prefixを付ける
* ModelとAdministratorが案件詳細を確認できる
* ModelとAdministratorが回答作業を行える
* Administratorには回答作業によるポイントを付与しない
* 公開前承認フローは導入しない
* 回答は原則として作成後に公開可能とする
* Administratorは事後レビューで不適切回答やポイントを修正できる
* ModelとAdministratorは不適切案件を削除済み扱いにできる
* 不適切案件の削除済み化ではSubmissionを物理削除しない
* 管理画面上の主要操作はActivityLogに記録する
