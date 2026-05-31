# Screen Design

## 1. Document Purpose

このドキュメントは、`avatar_detective` のMVPにおける画面設計を定義する。

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、画像に写っているアバター、被写体、撮影者、ワールド、衣装などを、人間の回答者が推定するRailsアプリケーションである。

本ドキュメントでは、MVPで実装する画面、画面ごとの目的、URL、権限、表示項目、操作、遷移、非表示情報をまとめる。

詳細なCSS、コンポーネント分割、ビジュアルデザイン、レスポンシブレイアウトの具体値は、このドキュメントでは扱わない。実装時には、本ドキュメントの情報設計と導線を正とする。

## 2. Related Documents

この画面設計は、以下の設計方針を前提とする。

* `docs/system-design.md`
* `docs/data-model.md`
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

ADR間で差分がある場合、MVPの画面設計では `docs/system-design.md` と `docs/data-model.md` の内容を優先する。

特に、MVPでは以下を前提とする。

* ユーザー向け概念は「案件 / Case」とする
* Rails内部の中心モデルは `Submission` とする
* 公開URLは `/cases/:uuid` とする
* 投稿可能な画像形式は JPEG / PNG のみとする
* 1案件につき画像は1枚のみとする
* 画像内容の判定にAI・機械学習モデルを使わない
* 回答主体は人間の `model` または `administrator` ロールユーザーである
* ユーザー向けには回答主体を「探偵モデル」と呼んでよい
* `AnswerSlot.status` をカテゴリ別判定状態の正とする
* MVPでは `submissions.status` は持たない
* 案件全体の状態は `AnswerSlot` 群から算出する
* 圧縮済み画像のみをActive Storageに保存する
* 画像削除後または案件削除済み扱い後の公開案件ページは `410 Gone` とする
* 管理画面用Controllerは `Admin::` namespace に置く
* URL pathには原則として `/admin` prefixを付けない

## 3. Screen Design Principles

MVPの画面設計では、以下を優先する。

1. 未ログイン利用者が迷わず画像を投稿できること
2. 投稿後にUUID付き案件ページで状態と結果を確認できること
3. 公開画面に内部情報を出さないこと
4. Modelが案件詳細画面だけで主要な回答作業を完結できること
5. Administratorが事後レビュー、ユーザー管理、カテゴリ管理、ポイント確認を行えること
6. 状態表示は内部enumをそのまま出さず、ユーザー向け文言に変換すること
7. 多言語化しやすい文言設計にすること
8. MVPでは公開前承認フローや高度な検索画面を作らないこと

## 4. Supported Languages

MVPでは、VRChat利用者が多い言語として以下の4言語に対応する。

| locale | 表示名     |
| ------ | ------- |
| `ja`   | 日本語     |
| `en`   | English |
| `ko`   | 한국어     |
| `zh`   | 中文      |

公開画面では、投稿画面、案件ページ、410 Gone、通報導線、投稿注意文、状態表示、回答カテゴリ名を多言語化する。

管理画面もRails I18nキーを使って多言語化可能な実装にする。ただし、MVPでは日本語表示を主とし、必要な範囲から英語、韓国語、中国語の翻訳を追加する。

回答カテゴリ名は `AnswerCategoryName` で言語別に管理する。

状態表示、ボタン文言、説明文、エラーメッセージ、投稿注意文はRails I18nで管理する。

URL、Controller名、DB上の安定識別子には表示言語を使わない。

### 4.1 Locale Selection

公開画面には、言語切り替え導線を表示する。

```txt
日本語 / English / 한국어 / 中文
```

MVPでは、localeの決定優先順位を以下とする。

```txt
1. params[:locale]
2. cookies[:locale]
3. Accept-Language
4. I18n.default_locale
```

デフォルトlocaleは `ja` とする。

URL例は以下である。

```txt
/cases/new?locale=en
/cases/:uuid?locale=ko
/cases/:uuid?locale=zh
```

言語切り替え時は、現在のページを維持したまま `locale` だけを変更する。

### 4.2 Chinese Locale Policy

MVPでは中国語localeを `zh` の1種類にする。

将来的に必要になった場合は、以下のように分割できる余地を残す。

```txt
zh-Hans  簡体字
zh-Hant  繁体字
```

`AnswerCategoryName.lang` は文字列で保存し、将来的なlocale拡張に対応できるようにする。

### 4.3 Initial Answer Category Names

初期カテゴリの表示名は以下とする。

| key            | ja   | en           | ko  | zh   |
| -------------- | ---- | ------------ | --- | ---- |
| `avatar`       | アバター | Avatar       | 아바타 | 虚拟形象 |
| `subject`      | 被写体  | Subject      | 피사체 | 被摄对象 |
| `photographer` | 撮影者  | Photographer | 촬영자 | 拍摄者  |
| `world`        | ワールド | World        | 월드  | 世界   |
| `outfit`       | 衣装   | Outfit       | 의상  | 服装   |

VRChat文脈では中国語でも `Avatar` と表記する余地があるが、MVPでは中国語UI全体との整合性を優先し、`虚拟形象` を初期値とする。

## 5. Layout Policy

## 5.1 Public Layout

公開画面では、未ログイン利用者に見せてよい情報だけを扱う。

公開画面の共通要素は以下とする。

* サービス名
* 簡潔なサービス説明
* 言語切り替え
* 投稿画面への導線
* 注意事項またはヘルプへの導線
* 通報または削除依頼への導線

公開画面では、管理画面への導線は強く出さない。必要であればフッターにログインリンクを置く。

公開画面では、以下を表示しない。

* 生メタデータ
* メタデータ候補
* 内部メモ
* 活動ログ
* ポイント履歴
* 投稿者IPアドレス
* User-Agent
* 管理者向け操作
* 回答者向け調査情報

## 5.2 Admin Layout

管理画面では、ログイン済みの `model` または `administrator` ロールユーザーが案件処理や管理操作を行う。

管理画面の共通要素は以下とする。

* サービス名
* ログイン中ユーザー名
* ロール表示
* 現在ポイント表示
* ダッシュボードへの導線
* 案件一覧への導線
* 活動ログへの導線
* ポイント履歴への導線
* ログアウト

Administratorには、追加で以下の導線を表示する。

* User管理
* AnswerCategory管理
* ポイント手動調整

管理画面では、`Admin::BaseController` を使って共通の認証、認可、layoutを適用する。

## 6. Route Summary

## 6.1 Public Routes

| Method | Path           | Controller#Action        | 画面      |
| ------ | -------------- | ------------------------ | ------- |
| GET    | `/`            | `CasesController#new`    | 投稿画面    |
| GET    | `/cases/new`   | `CasesController#new`    | 投稿画面    |
| POST   | `/cases`       | `CasesController#create` | 投稿処理    |
| GET    | `/cases/:uuid` | `CasesController#show`   | 公開案件ページ |

公開側には以下を作らない。

* `/cases` の公開一覧
* 公開検索
* ランダム案件表示
* 投稿者マイページ
* 一般利用者向けアカウント登録

## 6.2 Admin Routes

管理画面用Controllerは `Admin::` namespace に置く。

ただし、URL pathには原則として `/admin` prefixを付けない。

| Method | Path                                  | Controller#Action                                 | 画面       |
| ------ | ------------------------------------- | ------------------------------------------------- | -------- |
| GET    | `/login`                              | `Admin::SessionsController#new`                   | ログイン画面   |
| POST   | `/session`                            | `Admin::SessionsController#create`                | ログイン処理   |
| DELETE | `/session`                            | `Admin::SessionsController#destroy`               | ログアウト処理  |
| GET    | `/dashboard`                          | `Admin::DashboardController#show`                 | ダッシュボード  |
| GET    | `/submissions`                        | `Admin::SubmissionsController#index`              | 案件一覧     |
| GET    | `/submissions/:id`                    | `Admin::SubmissionsController#show`               | 案件詳細     |
| PATCH  | `/submissions/:id/mark_inappropriate` | `Admin::SubmissionsController#mark_inappropriate` | 不適切案件化   |
| DELETE | `/submissions/:id/purge_image`        | `Admin::SubmissionsController#purge_image`        | 画像削除     |
| PATCH  | `/answer_slots/:id/mark_processing`   | `Admin::AnswerSlotsController#mark_processing`    | 判定中化     |
| PATCH  | `/answer_slots/:id/mark_unknown`      | `Admin::AnswerSlotsController#mark_unknown`       | 判定不能化    |
| PATCH  | `/answer_slots/:id/mark_skipped`      | `Admin::AnswerSlotsController#mark_skipped`       | 対象外化     |
| PATCH  | `/answer_slots/:id/requeue`           | `Admin::AnswerSlotsController#requeue`            | キュー戻し    |
| POST   | `/answers`                            | `Admin::AnswersController#create`                 | 回答作成     |
| GET    | `/answers/:id/edit`                   | `Admin::AnswersController#edit`                   | 回答編集     |
| PATCH  | `/answers/:id`                        | `Admin::AnswersController#update`                 | 回答更新     |
| DELETE | `/answers/:id`                        | `Admin::AnswersController#destroy`                | 回答削除     |
| POST   | `/metadata_candidates/:id/adopt`      | `Admin::MetadataCandidatesController#adopt`       | 候補採用     |
| POST   | `/metadata_candidates/:id/ignore`     | `Admin::MetadataCandidatesController#ignore`      | 候補無視     |
| POST   | `/agreements`                         | `Admin::AgreementsController#create`              | 同意作成     |
| DELETE | `/agreements/:id`                     | `Admin::AgreementsController#destroy`             | 同意削除     |
| GET    | `/users`                              | `Admin::UsersController#index`                    | User一覧   |
| GET    | `/users/:id`                          | `Admin::UsersController#show`                     | User詳細   |
| GET    | `/answer_categories`                  | `Admin::AnswerCategoriesController#index`         | カテゴリ一覧   |
| GET    | `/activity_logs`                      | `Admin::ActivityLogsController#index`             | 活動ログ一覧   |
| GET    | `/activity_logs/:id`                  | `Admin::ActivityLogsController#show`              | 活動ログ詳細   |
| GET    | `/point_transactions`                 | `Admin::PointTransactionsController#index`        | ポイント履歴一覧 |
| GET    | `/point_transactions/:id`             | `Admin::PointTransactionsController#show`         | ポイント履歴詳細 |
| POST   | `/point_transactions`                 | `Admin::PointTransactionsController#create`       | ポイント手動調整 |

## 7. Public Screens

## 7.1 Public Submission Screen

### URL

```txt
GET /
GET /cases/new
```

### Controller

```txt
CasesController#new
```

### Purpose

未ログイン利用者がVRChatスクリーンショットを投稿し、案件を作成する画面である。

### Access

| Role          | Access |
| ------------- | ------ |
| 未ログイン         | 可      |
| Model         | 可      |
| Administrator | 可      |

ログイン済みユーザーも投稿できてよい。ただし、投稿者として `User` に紐づける設計はMVPでは行わない。

### Display Items

* サービス名
* サービス説明
* 画像アップロード欄
* 補足メモ入力欄
* 投稿前の注意事項
* 対応形式表示
* ファイルサイズ上限表示
* 推定結果に関する注意書き
* 画像利用範囲の説明
* 機械学習モデルの学習・訓練に使用しない説明
* 外部画像認識AI・生成AIサービスへ送信しない説明
* 言語切り替え

### Input Fields

| Field   | Required | Description  |
| ------- | -------- | ------------ |
| `image` | required | JPEGまたはPNG画像 |
| `note`  | optional | 投稿者補足メモ      |

### Actions

* 画像を選択する
* 補足メモを入力する
* 投稿する
* 言語を切り替える

### Validation Messages

以下のエラーを表示する。

* 画像を選択してください
* JPEGまたはPNG画像を投稿してください
* ファイルサイズが上限を超えています
* 画像として読み込めませんでした
* 投稿に失敗しました

エラーの詳細に、内部例外、抽出ツール名、スタックトレース、ストレージ情報を出してはならない。

### Successful Transition

投稿成功時は、作成された案件の公開ページにリダイレクトする。

```txt
/cases/:uuid
```

### Notes

投稿フォームでは、世界観よりも誤解防止と安全性を優先する。

文言例は以下とする。

```txt
投稿前に確認してください。

- 個人情報や機密情報が写っている画像は投稿しないでください。
- 晒し、嫌がらせ、追跡、攻撃を目的とした投稿は禁止です。
- NSFW画像や不適切な画像は投稿しないでください。
- 問題があると判断された画像は、運営判断で削除される場合があります。
- 回答は探偵モデルによる推定であり、正確性を保証するものではありません。
```

```txt
投稿画像は、案件の調査、画像圧縮、メタデータ抽出、荒らし対策、運用上必要な確認のために利用します。
投稿画像を機械学習モデルの学習・訓練に使用することはありません。
投稿画像を外部の画像認識AI・生成AIサービスへ送信して判定することはありません。
```

## 7.2 Public Case Screen

### URL

```txt
GET /cases/:uuid
```

### Controller

```txt
CasesController#show
```

### Purpose

投稿者またはUUID付きURLを知っている利用者が、案件の状態と公開可能な回答結果を確認する画面である。

### Access

| Role          | Access |
| ------------- | ------ |
| 未ログイン         | 可      |
| Model         | 可      |
| Administrator | 可      |

UUID付きURLは認証ではない。URLを知っている第三者も閲覧できる前提で、公開情報を制限する。

### Display Items

* 圧縮済み画像
* 案件の表示用状態
* カテゴリごとの公開状態
* 回答済みカテゴリの回答結果
* 推定結果に関する注意書き
* 通報または削除依頼への導線
* 言語切り替え

### Category Status Display

カテゴリごとに `AnswerSlot.status` を表示用文言に変換して表示する。

```txt
アバター: 判定中
被写体: 判定キュー待ち
撮影者: 回答済み
ワールド: 回答済み
衣装: 判定不能
```

### Answer Display

公開可能な `Answer` を表示する。

表示する項目は以下とする。

* 対象ラベル
* 回答名
* URL
* 確信度

ただし、MVPでは `note` は公開しない。

`url` は公開して問題ないURLだけを表示する。不適切なURLや晒しにつながるURLは管理画面で削除できるようにする。

### Hidden Items

公開案件ページでは、以下を表示しない。

* 生メタデータ
* メタデータ候補
* 内部メモ
* 活動ログ
* ポイント履歴
* 投稿者IPアドレス
* User-Agent
* 回答者名
* 管理者向け操作
* `MetadataCandidate.external_id`
* `SubmissionMetadata.vrchat_author_id`
* `SubmissionMetadata.vrchat_world_id`
* その他、公開に慎重であるべき外部ID

### Actions

* 投稿画面へ戻る
* 通報または削除依頼を送る
* 言語を切り替える

公開案件ページでは、回答作成、状態変更、候補採用などの操作を提供しない。

### Admin Shortcut

ログイン済みのModelまたはAdministratorが閲覧している場合に限り、管理画面の案件詳細への導線を表示してもよい。

```txt
管理画面で開く
```

未ログイン利用者には表示しない。

## 7.3 Public Gone Screen

### URL

```txt
GET /cases/:uuid
```

### Controller

```txt
CasesController#show
```

### Purpose

画像削除済み、または不適切案件として削除済み扱いになった案件について、公開画面で利用不能であることを表示する。

### Conditions

以下のいずれかに該当する場合、この画面を表示する。

```txt
submission.image_purged_at がある
submission.removed_at がある
```

HTTPステータスは `410 Gone` とする。

### Display Items

* 案件が利用できないこと
* 保存期間終了または運営判断により公開終了した可能性
* 投稿画面への導線
* 通報または問い合わせ導線
* 言語切り替え

### Hidden Items

以下は表示しない。

* 投稿画像
* 回答結果
* 削除理由の詳細
* 内部メモ
* 活動ログ
* ポイント履歴
* 生メタデータ
* メタデータ候補

### Message Example

```txt
この案件は利用できません。

画像の保存期間が終了した、または運営判断により公開を終了した可能性があります。
```

## 7.4 Abuse Report Entry

### URL

MVPでは独立画面にしてもよいが、公開案件ページ内の簡易フォームまたは外部問い合わせ導線でもよい。

独立画面にする場合の例は以下である。

```txt
GET /cases/:uuid/abuse_reports/new
POST /cases/:uuid/abuse_reports
```

### Purpose

公開案件ページを見た利用者が、不適切投稿、プライバシー問題、晒し、嫌がらせ、追跡、攻撃などを通報できるようにする。

### MVP Policy

MVPでは、`AbuseReport` テーブルを作る場合と、通知やメールだけで受け付ける場合のどちらでもよい。

ただし、公開案件ページには通報または削除依頼への導線を必ず置く。

### Input Fields

| Field     | Required | Description |
| --------- | -------- | ----------- |
| `reason`  | required | 通報理由        |
| `body`    | optional | 補足説明        |
| `contact` | optional | 任意の連絡先      |

### Notes

通報内容は公開画面に表示しない。

通報対応はModelまたはAdministratorが管理画面で確認する。

## 8. Admin Screens

## 8.1 Login Screen

### URL

```txt
GET /login
POST /session
```

### Controller

```txt
Admin::SessionsController#new
Admin::SessionsController#create
```

### Purpose

`model` または `administrator` ロールユーザーが管理画面へログインする。

### Access

| Role          | Access           |
| ------------- | ---------------- |
| 未ログイン         | 可                |
| Model         | ログイン済みならダッシュボードへ |
| Administrator | ログイン済みならダッシュボードへ |

### Display Items

* ログインID入力欄
* パスワード入力欄
* ログインボタン
* エラーメッセージ

### Hidden Items

* 一般利用者向けユーザー登録導線
* パスワード再発行導線

MVPでは、ログインユーザーは運営側が作成するため、セルフ登録やパスワード再発行は作らない。

## 8.2 Dashboard Screen

### URL

```txt
GET /dashboard
```

### Controller

```txt
Admin::DashboardController#show
```

### Purpose

ModelまたはAdministratorが作業を開始するための入口画面である。

### Access

| Role          | Access |
| ------------- | ------ |
| 未ログイン         | 不可     |
| Model         | 可      |
| Administrator | 可      |

### Display Items

* 判定キュー待ち案件数
* 判定中案件数
* 最近投稿された案件
* 最近回答された案件
* メタデータ候補あり案件
* 画像削除済み案件
* 不適切案件として削除済み扱いになった案件
* 自分のポイント
* 自分の最近の活動ログ

Administratorには追加で以下を表示してよい。

* User数
* Model数
* 停止中User数
* 最近の管理操作
* 手動ポイント調整への導線

### Actions

* キュー待ち案件を見る
* メタデータ候補あり案件を見る
* 自分の担当案件を見る
* 案件一覧へ移動する
* 活動ログへ移動する
* ポイント履歴へ移動する

### MVP Notes

MVPでは、詳細なグラフやランキングは必須にしない。

Modelがすぐに案件詳細へ進める導線を優先する。

## 8.3 Submission Index Screen

### URL

```txt
GET /submissions
```

### Controller

```txt
Admin::SubmissionsController#index
```

### Purpose

ModelまたはAdministratorが案件を一覧し、回答対象や確認対象を探す画面である。

### Access

| Role          | Access |
| ------------- | ------ |
| 未ログイン         | 不可     |
| Model         | 可      |
| Administrator | 可      |

### Display Items

一覧には以下を表示する。

* 内部ID
* UUID
* サムネイルまたは画像有無
* 表示用ステータス
* 投稿日時
* 完了日時
* 画像削除日時
* 削除済み扱い日時
* 回答枠ごとの状態概要
* メタデータ候補の有無
* 担当中のModel
* 通報有無

`submissions.status` は持たないため、画面上の状態は `Submission#computed_status` のような表示用算出結果として扱う。

### Filters

MVPで用意してよい絞り込みは以下である。

* 表示用ステータス
* `AnswerSlot.status`
* 回答カテゴリ
* メタデータ候補あり
* 画像あり
* 画像削除済み
* 不適切案件として削除済み
* 担当者
* 投稿日時
* 通報あり

### Sort

MVPで用意してよい並び替えは以下である。

* 投稿日時の新しい順
* 投稿日時の古い順
* 完了日時の新しい順
* 画像削除日時の新しい順
* 内部IDの新しい順

### Actions

* 案件詳細を開く
* 公開案件ページを開く
* 絞り込みを変更する
* 並び替えを変更する

### MVP Notes

全文検索や高度なクエリビルダーはMVPでは必須にしない。

## 8.4 Submission Detail Screen

### URL

```txt
GET /submissions/:id
```

### Controller

```txt
Admin::SubmissionsController#show
```

### Purpose

管理画面における中心画面である。

ModelまたはAdministratorが投稿画像、カテゴリ別回答枠、既存回答、メタデータ候補、生メタデータ、内部メモを確認し、回答作業を行う。

### Access

| Role          | Access |
| ------------- | ------ |
| 未ログイン         | 不可     |
| Model         | 可      |
| Administrator | 可      |

### Layout

案件詳細画面は、MVPでは以下の構成とする。

```txt
上部:
- 案件概要
- 公開URL
- 表示用ステータス
- 投稿日時
- 完了日時
- 画像削除日時
- 削除済み扱い情報

左カラム:
- 投稿画像
- 画像操作
- 不適切案件操作

右カラム:
- AnswerSlotカード一覧
- 回答作成フォーム
- メタデータ候補
- 状態変更ボタン
- 同意ボタン

下部:
- 生メタデータ折りたたみ
- 内部メモ
- 活動ログ
- ポイント履歴への導線
```

### Display Items

案件概要として以下を表示する。

* 内部ID
* UUID
* 公開URL
* 表示用ステータス
* 投稿日時
* 完了日時
* 画像削除日時
* 画像削除理由
* 画像削除実行者
* 削除済み扱い日時
* 削除済み扱い理由
* 削除済み扱い実行者
* 投稿者補足メモ

画像エリアには以下を表示する。

* 圧縮済み画像
* 画像がない場合の表示
* 公開案件ページへのリンク
* 画像削除ボタン
* 不適切案件として削除済み扱いにするボタン

回答エリアには、`AnswerSlot` ごとに以下を表示する。

* 回答カテゴリ名
* `AnswerSlot.status`
* 担当者
* 判定開始日時
* 回答完了日時
* 内部メモ
* 既存回答
* メタデータ候補
* 状態変更操作
* 回答作成操作
* 同意操作

メタデータエリアには以下を表示する。

* `has_vrchat_metadata`
* `vrchat_author_name`
* `vrchat_author_id`
* `vrchat_world_name`
* `vrchat_world_id`
* `captured_at`
* `raw_metadata`

`raw_metadata` は折りたたみ表示にする。

### AnswerSlot Card

各 `AnswerSlot` はカードとして表示する。

表示例は以下である。

```txt
[アバター] 判定中
担当: skytomo

回答:
- 左の人物: Example Avatar
- 右の人物: Another Avatar

操作:
[判定中にする] [キューに戻す] [判定不能] [対象外] [回答追加]
```

### Metadata Candidate Area

`MetadataCandidate` がある場合は、対象の `AnswerSlot` 内に表示する。

表示例は以下である。

```txt
候補: Example World
source: VRChat metadata
confidence: 95
external_id: wrld_xxxxx

[採用して回答を作成] [無視]
```

メタデータ候補は最終回答ではない。

候補採用時は、ModelまたはAdministratorが確認したうえで `Answer` を作成する。

### Answer Creation Form

回答作成フォームは `AnswerSlot` ごとに表示する。

入力項目は以下である。

| Field          | Required | Description    |
| -------------- | -------- | -------------- |
| `target_label` | optional | 左の人物、右の人物、上着など |
| `name`         | required | 回答名            |
| `url`          | optional | 関連URL          |
| `confidence`   | optional | 確信度            |
| `note`         | optional | 内部メモ           |

### Actions

ModelとAdministratorが実行できる操作は以下である。

* `AnswerSlot` を `processing` にする
* `AnswerSlot` を `queued` に戻す
* `AnswerSlot` を `unknown` にする
* `AnswerSlot` を `skipped` にする
* `Answer` を作成する
* `Answer` を編集する
* `Answer` を削除する
* `MetadataCandidate` を採用する
* `MetadataCandidate` を無視する
* 既存 `Answer` に同意する
* `unknown` 判断に同意する
* `skipped` 判断に同意する
* 画像を削除する
* 不適切案件として削除済み扱いにする

### Administrator Additional Actions

Administratorは追加で以下を実行できる。

* 他ユーザーの活動ログ詳細を見る
* 他ユーザーのポイント履歴を見る
* 不適切な同意を削除または無効化する
* ポイントを手動調整する

### Point Notes

Modelによる以下の操作にはポイントを付与できる。

* 通常の回答作成
* メタデータ候補採用回答
* `unknown` 判断
* `skipped` 判断
* 既存回答または状態判断への同意

Administratorが同じ操作を行った場合、ActivityLogには記録するが、原則としてポイントは付与しない。

### Hidden from Public

この画面に表示される以下の情報は、公開案件ページには表示しない。

* 生メタデータ
* メタデータ候補
* 内部メモ
* 活動ログ
* ポイント履歴
* 画像削除理由の詳細
* 削除済み扱い理由の詳細
* 回答者向け調査情報

## 8.5 Answer Edit Screen

### URL

```txt
GET /answers/:id/edit
PATCH /answers/:id
```

### Controller

```txt
Admin::AnswersController#edit
Admin::AnswersController#update
```

### Purpose

既存の `Answer` を編集する画面である。

MVPでは、案件詳細画面内でインライン編集してもよい。独立画面にする場合は、この画面を使う。

### Access

| Role          | Access |
| ------------- | ------ |
| 未ログイン         | 不可     |
| Model         | 可      |
| Administrator | 可      |

### Display Items

* 対象案件へのリンク
* 対象カテゴリ名
* 現在の回答内容
* 編集フォーム
* 更新ボタン
* 削除ボタン

### Input Fields

| Field          | Required | Description |
| -------------- | -------- | ----------- |
| `target_label` | optional | 対象ラベル       |
| `name`         | required | 回答名         |
| `url`          | optional | 関連URL       |
| `confidence`   | optional | 確信度         |
| `note`         | optional | 内部メモ        |

### Actions

* 回答を更新する
* 回答を削除する
* 案件詳細へ戻る

### Notes

回答編集と削除は `ActivityLog` に記録する。

ポイントの取り消しや減算が必要な場合は、Administratorによる手動調整または将来的なreversal処理で扱う。

## 8.6 User Index Screen

### URL

```txt
GET /users
```

### Controller

```txt
Admin::UsersController#index
```

### Purpose

Administratorが管理画面ログインユーザーを管理する画面である。

### Access

| Role          | Access |
| ------------- | ------ |
| 未ログイン         | 不可     |
| Model         | 不可     |
| Administrator | 可      |

### Display Items

* User ID
* login_id
* display_name
* role
* points
* disabled_at
* 作成日時
* 更新日時

### Actions

* Userを作成する
* User詳細を開く
* Userを編集する
* Userを停止する

### Notes

MVPでは物理削除より停止を優先する。

## 8.7 User Detail / Edit Screen

### URL

```txt
GET /users/:id
GET /users/:id/edit
PATCH /users/:id
```

### Controller

```txt
Admin::UsersController#show
Admin::UsersController#edit
Admin::UsersController#update
```

### Purpose

AdministratorがUserの詳細確認と編集を行う。

### Access

| Role          | Access |
| ------------- | ------ |
| 未ログイン         | 不可     |
| Model         | 不可     |
| Administrator | 可      |

### Display Items

* login_id
* display_name
* role
* points
* disabled_at
* 最近のActivityLog
* 最近のPointTransaction
* 作成日時
* 更新日時

### Editable Fields

* display_name
* role
* password
* disabled_at

### Actions

* Userを更新する
* Userを停止する
* 停止を解除する
* ポイント履歴を見る
* 活動ログを見る

### Notes

Userのロール変更、停止、重要編集は `ActivityLog` に記録する。

## 8.8 Answer Category Index Screen

### URL

```txt
GET /answer_categories
```

### Controller

```txt
Admin::AnswerCategoriesController#index
```

### Purpose

Administratorが回答カテゴリを管理する画面である。

### Access

| Role          | Access |
| ------------- | ------ |
| 未ログイン         | 不可     |
| Model         | 不可     |
| Administrator | 可      |

### Display Items

* key
* 表示名
* icon
* position
* active
* 作成日時
* 更新日時

表示名は、対応localeごとに表示する。

```txt
avatar
- ja: アバター
- en: Avatar
- ko: 아바타
- zh: 虚拟形象
```

### Actions

* カテゴリを作成する
* カテゴリを編集する
* 表示順を変更する
* activeを切り替える
* 言語別表示名を編集する

### MVP Notes

MVPでは初期カテゴリ5種類を基本とする。

カテゴリ削除は、既存の `AnswerSlot` がある場合に制限する。

## 8.9 Activity Log Index Screen

### URL

```txt
GET /activity_logs
```

### Controller

```txt
Admin::ActivityLogsController#index
```

### Purpose

管理画面上の主要操作履歴を確認する画面である。

### Access

| Role          | Access    |
| ------------- | --------- |
| 未ログイン         | 不可        |
| Model         | 自分の活動ログ中心 |
| Administrator | 全体を確認可    |

### Display Items

* ID
* actor
* subject_type
* subject_id
* action
* metadata概要
* 作成日時

### Filters

MVPで用意してよい絞り込みは以下である。

* actor
* action
* subject_type
* 作成日時
* submission_id

### Actions

* 活動ログ詳細を開く
* 関連案件を開く
* 関連Userを開く

### Notes

Modelには自分の活動ログを主に表示する。

Administratorには全体の活動ログを表示できる。

## 8.10 Activity Log Detail Screen

### URL

```txt
GET /activity_logs/:id
```

### Controller

```txt
Admin::ActivityLogsController#show
```

### Purpose

個別の活動ログの詳細を確認する画面である。

### Access

| Role          | Access      |
| ------------- | ----------- |
| 未ログイン         | 不可          |
| Model         | 自分に関係するログのみ |
| Administrator | 可           |

### Display Items

* actor
* subject
* action
* metadata全文
* 作成日時
* 関連PointTransaction
* 関連Submission
* 関連Answer
* 関連AnswerSlot

## 8.11 Point Transaction Index Screen

### URL

```txt
GET /point_transactions
```

### Controller

```txt
Admin::PointTransactionsController#index
```

### Purpose

ポイント履歴を確認する画面である。

### Access

| Role          | Access      |
| ------------- | ----------- |
| 未ログイン         | 不可          |
| Model         | 自分のポイント履歴中心 |
| Administrator | 全体を確認可      |

### Display Items

* ID
* user
* points
* reason
* activity_log
* metadata概要
* 作成日時

### Filters

MVPで用意してよい絞り込みは以下である。

* user
* reason
* pointsが正または負
* 作成日時
* submission_id

### Actions

* ポイント履歴詳細を開く
* 関連活動ログを開く
* 関連案件を開く

Administratorには、手動ポイント調整への導線を表示する。

## 8.12 Point Transaction Detail Screen

### URL

```txt
GET /point_transactions/:id
```

### Controller

```txt
Admin::PointTransactionsController#show
```

### Purpose

個別のポイント履歴を確認する画面である。

### Access

| Role          | Access      |
| ------------- | ----------- |
| 未ログイン         | 不可          |
| Model         | 自分のポイント履歴のみ |
| Administrator | 可           |

### Display Items

* user
* points
* reason
* activity_log
* metadata全文
* 作成日時
* 関連Agreement
* 関連Submission
* 関連Answer
* 関連AnswerSlot

## 8.13 Manual Point Adjustment Screen

### URL

```txt
POST /point_transactions
```

### Controller

```txt
Admin::PointTransactionsController#create
```

### Purpose

Administratorが手動でポイント調整を行う。

### Access

| Role          | Access |
| ------------- | ------ |
| 未ログイン         | 不可     |
| Model         | 不可     |
| Administrator | 可      |

### Input Fields

| Field     | Required | Description         |
| --------- | -------- | ------------------- |
| `user_id` | required | 対象User              |
| `points`  | required | 増減ポイント              |
| `reason`  | required | `manual_adjustment` |
| `note`    | optional | 調整理由                |

### Notes

手動ポイント調整は `ActivityLog` に記録する。

減算後に `users.points` が0未満にならないようにする。

## 9. Status Display Rules

## 9.1 AnswerSlot Status Labels

`AnswerSlot.status` は内部enumとして以下を使う。

```txt
queued
processing
unknown
answered
skipped
```

画面表示では、localeごとに以下のように変換する。

| status       | ja      | en             | ko    | zh   |
| ------------ | ------- | -------------- | ----- | ---- |
| `queued`     | 判定キュー待ち | Waiting        | 판정 대기 | 等待判定 |
| `processing` | 判定中     | In progress    | 판정 중  | 判定中  |
| `unknown`    | 判定不能    | Unknown        | 판정 불가 | 无法判定 |
| `answered`   | 回答済み    | Answered       | 답변 완료 | 已回答  |
| `skipped`    | 対象外     | Not applicable | 대상 아님 | 不适用  |

## 9.2 Computed Submission Status Labels

MVPでは `submissions.status` は持たない。

案件全体の状態は、`Submission#computed_status` のような表示用メソッドで算出する。

表示用状態は以下を想定する。

```txt
removed
 gone
processing
queued
skipped
answered
unknown
```

表示優先順位は以下とする。

```txt
1. removed_at がある場合: removed
2. image_purged_at がある場合: gone
3. 1つ以上の AnswerSlot が processing: processing
4. 1つ以上の AnswerSlot が queued: queued
5. すべての AnswerSlot が skipped: skipped
6. 1つ以上の AnswerSlot が answered: answered
7. それ以外: unknown
```

画面表示では以下のように変換する。

| computed_status | ja      | en             | ko      | zh    |
| --------------- | ------- | -------------- | ------- | ----- |
| `removed`       | 削除済み    | Removed        | 삭제됨     | 已移除   |
| `gone`          | 画像削除済み  | Image removed  | 이미지 삭제됨 | 图片已删除 |
| `processing`    | 判定中     | In progress    | 판정 중    | 判定中   |
| `queued`        | 判定キュー待ち | Waiting        | 판정 대기   | 等待判定  |
| `skipped`       | 対象外     | Not applicable | 대상 아님   | 不适用   |
| `answered`      | 回答済み    | Answered       | 답변 완료   | 已回答   |
| `unknown`       | 判定不能    | Unknown        | 판정 불가   | 无法判定  |

## 9.3 Terminal States

`AnswerSlot` の終端状態は以下である。

```txt
unknown
answered
skipped
```

すべての `AnswerSlot` が終端状態になった場合、`Submission.completed_at` を設定する。

終端状態から `queued` または `processing` に戻った場合、必要に応じて `Submission.completed_at` を解除する。

## 10. Permission-Based Display

## 10.1 Unauthenticated Visitor

未ログイン利用者に表示する画面は以下である。

* 投稿画面
* 公開案件ページ
* 410 Gone
* 通報または削除依頼導線

未ログイン利用者には以下を表示しない。

* 案件一覧
* 管理画面
* 回答作成フォーム
* メタデータ候補
* 生メタデータ
* 内部メモ
* 活動ログ
* ポイント履歴
* User管理
* AnswerCategory管理

## 10.2 Model

Modelに表示する画面は以下である。

* ログイン画面
* ダッシュボード
* 案件一覧
* 案件詳細
* 回答編集
* 自分の活動ログ
* 自分のポイント履歴

Modelには以下の管理操作を表示しない。

* User作成
* User編集
* User停止
* User削除
* ロール変更
* AnswerCategory管理
* ポイント手動調整
* 他ユーザーの全活動ログ
* 他ユーザーの全ポイント履歴

## 10.3 Administrator

Administratorには、Modelが見られる画面に加えて以下を表示する。

* User管理
* AnswerCategory管理
* 全体活動ログ
* 全体ポイント履歴
* ポイント手動調整
* 不適切な回答や同意の削除または無効化導線

Administratorが回答作業を行った場合、ActivityLogには記録するが、原則としてポイントは付与しない。

## 11. Main User Flows

## 11.1 Public Submission Flow

```txt
未ログイン利用者
  ↓
投稿画面を開く
  ↓
JPEGまたはPNG画像を選択する
  ↓
必要に応じて補足メモを入力する
  ↓
注意事項を確認する
  ↓
投稿する
  ↓
画像検証、メタデータ抽出、候補作成、画像圧縮、Submission作成、AnswerSlot作成
  ↓
/cases/:uuid にリダイレクト
  ↓
公開案件ページで状態を確認する
```

## 11.2 Model Answer Flow

```txt
Model
  ↓
/login からログイン
  ↓
/dashboard を開く
  ↓
キュー待ち案件を選ぶ
  ↓
/submissions/:id を開く
  ↓
画像、メタデータ候補、既存回答を確認する
  ↓
AnswerSlotを processing にする
  ↓
回答を作成する、候補を採用する、unknownにする、またはskippedにする
  ↓
ActivityLogを作成する
  ↓
ポイント対象操作ならPointTransactionを作成する
  ↓
案件詳細に戻る
```

## 11.3 Metadata Candidate Adoption Flow

```txt
Model または Administrator
  ↓
案件詳細を開く
  ↓
撮影者またはワールドのMetadataCandidateを確認する
  ↓
候補が妥当なら採用する
  ↓
MetadataCandidateの値を元にAnswerを作成する
  ↓
対象AnswerSlotをansweredにする
  ↓
ActivityLogを作成する
  ↓
Modelの場合はPointTransactionを作成する
```

## 11.4 Agreement Flow

```txt
Model
  ↓
案件詳細を開く
  ↓
他のModelが作成したAnswer、unknown判断、skipped判断を確認する
  ↓
妥当なら同意する
  ↓
Agreementを作成する
  ↓
ActivityLogを作成する
  ↓
同意ポイントのPointTransactionを作成する
```

同じModelは、同じ対象に複数回同意できない。

自分自身の回答や状態判断に同意してポイントを得ることはできない。

## 11.5 Inappropriate Case Flow

```txt
Model または Administrator
  ↓
案件詳細を開く
  ↓
不適切画像、NSFW、晒し、プライバシー問題などを確認する
  ↓
画像を削除する、または案件を削除済み扱いにする
  ↓
image_purged_at / removed_at を設定する
  ↓
ActivityLogを作成する
  ↓
公開案件ページは410 Goneになる
```

## 11.6 Expired Image Purge Flow

```txt
PurgeCompletedSubmissionImagesJob
  ↓
completed_at <= 1.week.ago の案件を探す
  ↓
image_purged_at が空で、画像が添付されている案件を対象にする
  ↓
Active Storage上の圧縮済み画像を削除する
  ↓
image_purged_at を設定する
  ↓
image_purge_reason = expired を設定する
  ↓
ActivityLogを作成する
  ↓
公開案件ページは410 Goneになる
```

## 12. MVP Non-Screens

MVPでは、以下の画面を作らない。

* 公開案件一覧
* 公開検索
* ランダム案件表示
* 投稿者マイページ
* 一般利用者向けアカウント登録
* 投稿者ログイン
* クリエイター本人向けアカウント
* 公開前承認画面
* 回答レビュー専用画面
* ポイントランキング画面
* 高度なグラフダッシュボード
* ActivityLogの高度検索画面
* CSVエクスポート画面
* 失敗ジョブ管理画面
* ストレージ使用量ダッシュボード
* 複数画像投稿画面
* 画像再投稿画面
* 通知設定画面

## 13. Error and Empty States

## 13.1 Public Upload Error

投稿に失敗した場合は、投稿画面を再表示し、ユーザー向けの簡潔なエラーを表示する。

内部エラー詳細は表示しない。

## 13.2 Case Not Found

存在しないUUIDの場合は、404として扱う。

メッセージ例は以下である。

```txt
案件が見つかりませんでした。
URLが正しいか確認してください。
```

## 13.3 Gone Case

画像削除済みまたは削除済み扱いの場合は、410として扱う。

メッセージ例は以下である。

```txt
この案件は利用できません。
画像の保存期間が終了した、または運営判断により公開を終了した可能性があります。
```

## 13.4 Admin Unauthorized

未ログインで管理画面へアクセスした場合は、`/login` にリダイレクトする。

ログイン済みだが権限がない場合は、`/dashboard` または `/submissions` にリダイレクトし、権限がないことを表示する。

## 13.5 No Submissions

案件一覧に表示する案件がない場合は、空状態を表示する。

```txt
表示できる案件はありません。
```

## 13.6 No Metadata Candidates

案件詳細で候補がない場合は、以下のように表示する。

```txt
メタデータ候補はありません。
```

候補がないことは異常ではない。

## 13.7 No Answers

公開案件ページまたは管理画面で回答がない場合は、以下のように表示する。

```txt
まだ回答はありません。
```

公開画面では、カテゴリごとの状態を併せて表示する。

## 14. Implementation Notes

## 14.1 I18n Keys

画面文言は、原則としてRails I18nで管理する。

例:

```yaml
ja:
  statuses:
    answer_slot:
      queued: "判定キュー待ち"
      processing: "判定中"
      unknown: "判定不能"
      answered: "回答済み"
      skipped: "対象外"
```

カテゴリ名は `AnswerCategoryName` から取得する。

固定文言、ボタン文言、エラーメッセージ、注意事項はI18n YAMLで管理する。

## 14.2 View Helpers

以下のような表示用helperを用意してよい。

```rb
answer_slot_status_label(answer_slot.status)
submission_status_label(submission.computed_status)
answer_category_name(answer_category, locale: I18n.locale)
```

ControllerやViewで内部enum文字列を直接表示しない。

## 14.3 Public and Admin Separation

公開画面と管理画面は、同じ `Submission` を扱っていてもControllerとViewを分ける。

```txt
公開画面:
- CasesController
- app/views/cases/

管理画面:
- Admin::SubmissionsController
- app/views/admin/submissions/
```

同じ情報を扱う場合でも、公開画面と管理画面で表示してよい項目が異なるため、Viewを共用しすぎない。

## 14.4 Activity Logging

管理画面上の主要操作は `ActivityLog` に記録する。

対象は以下である。

* 回答作成
* 回答編集
* 回答削除
* 回答枠ステータス変更
* メタデータ候補採用
* メタデータ候補無視
* 同意作成
* 同意削除
* 画像削除
* 案件削除済み扱い
* User作成
* User編集
* ロール変更
* User停止
* ポイント手動調整

## 14.5 Point Transaction Creation

Modelによるポイント対象操作では、`PointTransaction` を作成する。

Administratorによる同様の操作では、原則として `PointTransaction` を作成しない。

ただし、ActivityLogは作成する。

## 15. Future Considerations

MVP後に必要であれば、以下を検討する。

* 公開通報専用画面の整備
* AbuseReport管理画面
* 回答品質レビュー画面
* ポイントランキング画面
* Model別プロフィール画面
* 探偵モデル一覧画面
* 投稿者向け通知画面
* クリエイター本人向け削除依頼画面
* 高度な案件検索
* タグによる案件分類
* 複数画像投稿
* 画像再投稿または再調査依頼
* 失敗ジョブ管理画面
* ストレージ使用量確認画面
* 管理画面の完全多言語化
