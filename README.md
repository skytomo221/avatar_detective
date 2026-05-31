# avatar_detective

VRChat のスクリーンショットをもとに、画像に写っているアバター、衣装、ワールド、撮影者、被写体などを人間が調査・推定する Rails アプリケーションです。

公開画面ではユーザーが画像を投稿し、案件（Case）として結果ページを確認できます。管理画面では回答者・管理者が投稿内容を確認し、カテゴリごとに推定結果を登録します。

画像内容そのものの判定には AI・機械学習モデルを使わず、VRChat やアバター文化に詳しい人間による確認を前提にしています。

## 技術スタック

- Ruby 4.0.1
- Ruby on Rails 8.1
- PostgreSQL 16
- Importmap / Turbo / Stimulus
- Solid Cache / Solid Queue / Solid Cable
- Active Storage

## 開発環境の起動

### Docker Compose を使う場合

```sh
docker compose up --build
```

アプリケーションは `http://localhost:3000` で起動します。

別ターミナルから Rails コマンドを実行する場合は、次のように `web` コンテナ内で実行します。

```sh
docker compose exec web bin/rails db:prepare
docker compose exec web bin/rails test
```

### ローカル環境で起動する場合

PostgreSQL が起動していて、`config/database.yml` の接続情報でアクセスできる状態にします。デフォルトでは以下の接続先を使います。

- host: `localhost`
- port: `5432`
- username: `avatar_detective`
- password: `password`
- database: `avatar_detective_development`

依存関係のインストール、DB 準備、サーバー起動は以下でまとめて実行できます。

```sh
bin/setup
```

サーバーを起動せずにセットアップだけ行う場合は以下を使います。

```sh
bin/setup --skip-server
```

セットアップ済みの環境でサーバーだけ起動する場合は以下です。

```sh
bin/dev
```

## 初期データ

seed では回答カテゴリと開発用管理者を作成します。

開発・テスト環境では、環境変数を指定しない場合に以下の管理者ユーザーが作成されます。

- login ID: `admin`
- password: `password`

任意の管理者を作成したい場合は、seed 実行時に以下の環境変数を指定します。

```sh
AVATAR_DETECTIVE_ADMIN_LOGIN_ID=admin \
AVATAR_DETECTIVE_ADMIN_PASSWORD=password \
AVATAR_DETECTIVE_ADMIN_DISPLAY_NAME="Administrator" \
bin/rails db:seed
```

## よく使う開発コマンド

DB を作成・マイグレーション・seed まで準備します。

```sh
bin/rails db:prepare
```

DB を作り直して seed を入れ直します。

```sh
bin/rails db:reset
```

テストを実行します。

```sh
bin/rails test
```

Rubocop を実行します。

```sh
bin/rubocop
```

CI 相当のチェックをまとめて実行します。

```sh
bin/ci
```

`bin/ci` ではセットアップ、Rubocop、gem 監査、Importmap 監査、Brakeman、Rails テスト、seed の再投入確認を実行します。

## 画面

- 公開投稿画面: `http://localhost:3000/`
- 案件詳細画面: `/cases/:uuid`
- 管理ログイン: `http://localhost:3000/login`
- 管理ダッシュボード: `http://localhost:3000/dashboard`

## ドキュメント

設計メモや ADR は `docs/` 以下にあります。

- `docs/system-design.md`
- `docs/data-model.md`
- `docs/screen-design.md`
- `docs/er-diagram.md`
- `docs/adr/`
