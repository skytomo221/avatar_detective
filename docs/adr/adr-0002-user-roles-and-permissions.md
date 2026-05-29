# ADR-0002: User Roles and Permissions

## Status

Accepted

## Context

`avatar_detective` は、VRChatで撮影されたスクリーンショットを「案件 / Case」として受け付け、人間が画像を確認して推定結果を回答するRailsアプリケーションである。

公開画面では、ログインしていない利用者でも画像を投稿できる。

一方で、回答作業、案件管理、ユーザー管理などは、権限を持つユーザーだけが行えるようにする必要がある。

このサービスでは、回答者を「Model」と呼ぶ。

ここでの `Model` は、機械学習モデルではなく、人間の回答者を指すサービス上のロール名である。

ただし、RailsやRubyの文脈で `Model` というクラス名を作ると、Active Record model と紛らわしい。

そのため、`Model` は独立したクラスやテーブルではなく、`User.role` の値として扱う。

管理者は `Administrator` とし、回答者である `Model` の管理も行えるようにする。

## Decision

ログイン可能な利用者は `User` モデルで管理する。

`User` は以下の情報を持つ。

- ID
- ログインID
- 表示名
- パスワードダイジェスト
- ロール

パスワードは平文で保存しない。

Railsの `has_secure_password` を使い、パスワード保存用カラムは `password_digest` とする。

`User.role` は enum とし、以下の2種類を定義する。

- `model`
- `administrator`

未ログイン利用者は `User` として管理しない。

未ログイン利用者は、公開画面から案件を作成できる。

回答や管理操作は、ログイン済みの `model` または `administrator` のみが実行できる。

## Roles

### Unauthenticated Visitor

ログインしていない利用者。

できることは以下とする。

- トップページを閲覧する
- 画像を投稿して案件を作成する
- UUIDを知っている案件ページを閲覧する

できないことは以下とする。

- 案件一覧を見る
- 他人の案件を検索する
- 回答する
- 回答候補の内部情報を見る
- 生の画像メタデータを見る
- 管理画面を見る
- ユーザーを管理する

公開案件ページは `/cases/:uuid` とする。

UUIDを知らない利用者は案件ページにアクセスできない。

ただし、UUID付きURLは認証ではなく、限定公開URLとして扱う。

URLを共有された場合は第三者が閲覧できるため、公開画面には内部メモや生メタデータを表示しない。

### Model

`model` ロールを持つログインユーザー。

人間の回答者として案件を確認し、カテゴリごとに回答する。

できることは以下とする。

- 管理画面にログインする
- 案件一覧を見る
- 案件詳細を見る
- 画像を確認する
- メタデータ由来の回答候補を見る
- 回答枠の状態を変更する
- 回答を作成する
- 回答を編集する
- 回答を削除する
- 回答枠を `processing` にする
- 回答枠を `unknown` にする
- 回答枠を `answered` にする

できないことは以下とする。

- ユーザーを作成する
- ユーザーを削除する
- 他ユーザーのロールを変更する
- Administratorを作成する
- AnswerCategoryを管理する
- システム設定を変更する
- ポイントを手動調整する

`model` ロールのユーザーには、回答活動を促すためにポイントを付与できる。

ポイント付与や活動記録の詳細は、別ADRで定義する。

### Administrator

`administrator` ロールを持つログインユーザー。

サービス運用者として、回答作業と管理操作を行う。

できることは以下とする。

- `model` ができることすべて
- Userを作成する
- Userを編集する
- Userを停止または削除する
- Userのロールを変更する
- Modelユーザーを管理する
- AnswerCategoryを管理する
- 不適切な案件を削除する
- 不適切な回答を削除する
- ポイントを手動調整する
- 管理上必要な内部情報を確認する

Administratorは強い権限を持つため、将来的には重要操作を活動ログに記録する。

活動ログの詳細は、別ADRで定義する。

## User Model

`users` テーブルは以下のカラムを持つ。

- `id`
- `login_id`
- `display_name`
- `password_digest`
- `role`
- `points`
- `created_at`
- `updated_at`

`login_id` はログインに使う識別子である。

`display_name` は管理画面上に表示する名前である。

`password_digest` は `has_secure_password` で利用する。

`role` は権限管理に使う。

`points` はModelロールの活動量や貢献を表示するための集計値として使う。

ポイントの正確な履歴は、将来的に `point_transactions` で管理する。

## Role Representation

`model` と `administrator` は、別テーブルではなく `User.role` enum として表現する。

例:

```rb
class User < ApplicationRecord
  has_secure_password

  enum :role, {
    model: 0,
    administrator: 1
  }
end
````

`Model` というRailsクラスは作らない。

理由は、Railsにおける model という一般概念と衝突し、実装や会話上の混乱を招きやすいためである。

`Administrator` というRailsクラスも作らない。

理由は、管理者はユーザー種別の一つであり、独立した認証主体ではないためである。

## Permission Summary

|          操作          | 未ログイン | Model | Administrator |
| :--------------------: | :--------: | :---: | :-----------: |
|        案件作成        |     可     |  可   |      可       |
| UUID付き案件ページ閲覧 |     可     |  可   |      可       |
|      案件一覧閲覧      |    不可    |  可   |      可       |
|  案件詳細管理画面閲覧  |    不可    |  可   |      可       |
|      回答候補閲覧      |    不可    |  可   |      可       |
|    生メタデータ閲覧    |    不可    |  可   |      可       |
|        回答作成        |    不可    |  可   |      可       |
|        回答編集        |    不可    |  可   |      可       |
|        回答削除        |    不可    |  可   |      可       |
|  回答枠ステータス変更  |    不可    |  可   |      可       |
|        User管理        |    不可    | 不可  |      可       |
|       Model管理        |    不可    | 不可  |      可       |
|   AnswerCategory管理   |    不可    | 不可  |      可       |
|    ポイント手動調整    |    不可    | 不可  |      可       |
|     不適切案件削除     |    不可    | 不可  |      可       |

## Authentication

管理画面にアクセスするにはログインが必要である。

認証は `User` モデルを使う。

MVPでは、メールアドレスではなく `login_id` でログインする。

理由は、このサービスのログインユーザーは一般利用者ではなく、回答者と管理者に限定されるためである。

一般利用者向けのアカウント登録機能は作らない。

将来的に必要になった場合は、投稿者アカウントやクリエイター本人アカウントを別ADRで検討する。

## Authorization

権限判定は、ControllerまたはPolicy層で行う。

MVPではシンプルなヘルパーメソッドで実装してよい。

例:

```rb
def require_login
  redirect_to new_admin_session_path unless current_user
end

def require_administrator
  redirect_to admin_root_path unless current_user&.administrator?
end

def require_model_or_administrator
  redirect_to new_admin_session_path unless current_user&.model? || current_user&.administrator?
end
```

将来的に権限が複雑になった場合は、PunditなどのPolicy層を導入する。

ただし、MVP段階ではロールが2種類だけなので、過剰な抽象化は避ける。

## Public Case Access

公開案件ページは `/cases/:uuid` とする。

内部モデルは `Submission` とし、UUIDで案件を特定する。

例:

```txt
/cases/550e8400-e29b-41d4-a716-446655440000
```

UUIDを使うことで、連番IDによる推測を避ける。

ただし、UUIDは認証情報ではない。

そのため、公開案件ページに表示する情報は制限する。

公開案件ページに表示してよい情報は以下とする。

- 圧縮済み画像
- 案件の大まかな状態
- 公開可能な回答結果
- 回答の注意書き

公開案件ページに表示しない情報は以下とする。

- 生のVRChat画像メタデータ
- 内部調査メモ
- 回答者向け候補情報
- 管理者向け操作履歴
- 投稿者や第三者の個人情報に近い情報

## Rationale

このサービスでは、誰でも気軽に画像を投稿できることが重要である。

そのため、投稿のためにユーザー登録を必須にしない。

一方で、回答は人間が行うため、回答者を管理する必要がある。

誰でも回答できるようにすると、誤回答、荒らし、不適切なURL、晒し目的の回答などが発生しやすい。

そのため、回答できるのは `model` または `administrator` のみに制限する。

また、管理者と回答者の権限を分けることで、運用上の安全性を高める。

`model` は回答作業に集中し、`administrator` はユーザー管理、カテゴリ管理、不適切投稿対応などを担当する。

## Consequences

### Positive

- 未ログインでも案件を作成できる
- 投稿のハードルが低い
- 回答者を管理できる
- 管理者と回答者の責務を分離できる
- `Model` をクラス化しないため、Rails上の命名衝突を避けられる
- UUID付きURLにより、連番IDによる案件推測を避けられる
- 将来的なポイント機能や活動ログに拡張しやすい

### Negative

- 未ログイン投稿を許すため、スパム対策が必要になる
- UUID付きURLを知っている人は案件ページを閲覧できる
- 一般利用者のマイページや投稿履歴は提供できない
- 回答者の追加・削除を管理者が行う必要がある

### Neutral

- 将来的に投稿者アカウントを追加してもよい
- 将来的にクリエイター本人アカウントを追加してもよい
- 将来的により細かい権限を追加してもよい
- ただし、MVPでは `model` と `administrator` の2種類に限定する

## Security Considerations

パスワードは平文保存しない。

`password_digest` と `has_secure_password` を使う。

ログインIDは一意にする。

管理画面はログイン必須にする。

AdministratorのみがUser管理を行える。

ModelはUser管理を行えない。

UUID付き案件ページは限定公開URLとして扱う。

公開案件ページには、内部情報や生メタデータを表示しない。

不適切な投稿や回答を削除できる管理機能を用意する。

将来的には、重要な管理操作を活動ログに記録する。

## Future Considerations

将来的に以下を検討できる。

- 活動ログ
- ポイント履歴
- Modelランキング
- 回答品質レビュー
- 回答承認フロー
- Model招待制
- Model停止機能
- 投稿者アカウント
- クリエイター本人アカウント
- より細かい権限管理
- PunditなどのPolicy導入

ただし、MVPでは以下を採用する。

- 未ログイン投稿
- `User` による管理画面ログイン
- `model` と `administrator` の2ロール
- `User.role` enum による権限管理
