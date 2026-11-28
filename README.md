# BigQuery Safe Start

BigQuery を「うっかり高額請求」の心配なく始めるための Terraform モジュールです。

BigQuery のオンデマンド課金は、スキャンしたデータ量に応じて料金がかかります。`SELECT *` を大きなテーブルに対して何度か実行しただけで、数万円から数十万円の請求になることもあります。このモジュールは、**1 日にスキャンできる量に上限をかけ**、さらに**予算を超えそうになったらメールで知らせる**設定を、`terraform apply` 1 回で入れます。

```
BigQuery error in query operation: Error processing job '...':
Custom quota exceeded: Your usage exceeded the custom quota for QueryUsagePerUserPerDay,
which is set by your administrator.
```

↑ 上限を超えるクエリは、実行される前にこのエラーで止まります。このエラーが出たら、ちゃんと守られている証拠です。

## 対象とする人

- 組織 (Organization) を持たない個人や、小さなチーム
- これから新しく GCP プロジェクトを作って、BigQuery を使い始める人

既存のプロジェクトにも使えます。

## 何をしてくれるか

| 守り | 内容 | デフォルト |
|---|---|---|
| **クエリ量の上限 (プロジェクト全体)** | プロジェクト全体で、1 日にスキャンできるデータ量に上限をかける | **100 GiB / 日** |
| **クエリ量の上限 (ユーザーごと)** | 1 人 (サービスアカウントを含む) が 1 日にスキャンできるデータ量に上限をかける | **100 GiB / 日** |
| **予算アラート** | 月の予算の 50% / 90% / 100% に達したら、メールで通知する | 金額は自分で指定 |
| **データセットの安全なデフォルト** | タイムトラベル期間を最短の 48 時間にする。作業用のデータセットにはテーブルの有効期限も設定できる | サブモジュールで提供 |
| **API の最小化** | 必要な API (BigQuery、Cloud Quotas、Billing Budgets) だけを有効にする | — |
| **IAM** | 指定したメンバーに、クエリの実行とデータの閲覧の権限を付与する (既存の権限は変更しない) | 何もしない |

### 最悪の場合でいくらになるか

デフォルトの 100 GiB / 日の上限で、毎日上限まで使い切った場合の目安です (US のオンデマンド料金 $6.25 / TiB で計算)。

- 1 か月のスキャン量: 100 GiB × 30 日 ≒ 2.9 TiB
- 毎月最初の 1 TiB は無料なので、課金されるのは約 1.9 TiB
- **最悪でも約 $12 / 月**

100 GiB / 日は、学習や個人の分析、小規模データには十分な量です。足りなくなったら変数で上げられますし、もっと小さな上限にすることもできます。

> 料金はロケーションによって違います。最新の料金は [BigQuery の料金](https://cloud.google.com/bigquery/pricing) を確認してください。

## できないこと (知っておいてほしい制約)

- **1 クエリあたりの上限 (`maximum_bytes_billed`) はかけられません。** これはクエリを実行する側 (クライアント) の設定で、プロジェクト単位で強制する仕組みがないためです。代わりに 1 日あたりの上限で守ります。
- **予算アラートは知らせるだけで、課金は止まりません。** 課金を自動で止める仕組み (キルスイッチ) は、BigQuery 以外のサービスまで止めてしまう危険があるので、このモジュールでは扱っていません。
- **ストレージの料金は上限の対象外です。** データを保存しているだけでかかる料金は、クエリのクォータでは止まりません。不要なデータは削除するか、テーブルの有効期限を設定してください。(US のストレージ料金は、論理ストレージ課金で 1 GiB あたり月約 $0.02、90 日間変更のないデータは約 $0.01 です。毎月 10 GiB までは無料なので、多くの場合は安く済みます)
- **オンデマンド課金だけが対象です。** Editions (スロットの予約) を使っている場合、クエリのクォータは効きません。

## はじめかた

### 0. 必要なもの

- [Google Cloud CLI (gcloud)](https://cloud.google.com/sdk/docs/install)
- [Terraform](https://developer.hashicorp.com/terraform/install) 1.7 以上 (または OpenTofu 1.8 以上)
- GCP の請求先アカウント

### 1. プロジェクトを作る

プロジェクトは、Terraform を使わずに gcloud で作ります (理由は [docs/DECISIONS.md](docs/DECISIONS.md) を参照)。

```bash
P=my-bq-project-12345          # プロジェクト ID (世界中で一意。6〜30 文字の英小文字・数字・ハイフン)
BA=XXXXXX-XXXXXX-XXXXXX        # 請求先アカウントの ID。`gcloud billing accounts list` で確認できる

gcloud projects create $P
gcloud billing projects link $P --billing-account=$BA
gcloud services enable cloudresourcemanager.googleapis.com --project=$P
gcloud auth application-default login
```

### 2. quickstart をコピーする

```bash
git clone https://github.com/nitta51/terraform-google-bigquery-safe-start.git
cp -r terraform-google-bigquery-safe-start/examples/quickstart my-bigquery-infra
cd my-bigquery-infra
```

コピーした `main.tf` の `source` を、Terraform Registry のモジュールに書き換えます。

```hcl
module "bigquery_safe_start" {
  source  = "nitta51/bigquery-safe-start/google"
  version = "~> 1.0"
  # ...
}

module "analytics" {
  source  = "nitta51/bigquery-safe-start/google//modules/dataset"
  version = "~> 1.0"
  # ...
}
```

### 3. 変数を設定する

```bash
cp terraform.tfvars.example terraform.tfvars
```

```hcl
project_id      = "my-bq-project-12345"
billing_account = "XXXXXX-XXXXXX-XXXXXX"
budget_amount   = 3000   # 1 か月の予算。通貨は請求先アカウントの通貨 (円なら円)
```

`terraform.tfvars` にはご自身の請求先アカウントの ID が入るので、Git にコミットしないでください (`.gitignore` で除外されています)。

### 4. apply する

```bash
terraform init
terraform plan
terraform apply
```

### 5. 確認する

```bash
# クォータ: 102400 (MiB = 100 GiB) になっていれば OK
gcloud beta quotas info describe QueryUsagePerDay \
  --service=bigquery.googleapis.com --project=$P \
  --format="value(dimensionsInfos[0].details.value)"

# 予算
gcloud billing budgets list --billing-account=$BA
```

## 使い方

### クエリ量の上限を変える

```hcl
module "bigquery_safe_start" {
  # ...
  query_usage_per_day_gib          = 500  # プロジェクト全体で 1 日 500 GiB
  query_usage_per_user_per_day_gib = 100  # 1 人あたり 1 日 100 GiB
}
```

- 上限は**太平洋時間の 0 時** (日本時間の 16 時または 17 時) にリセットされます
- 上限を**下げる**変更は数分で反映されます
- 上限を**上げる**変更は、Google の承認が必要になり、時間がかかることがあります
- ユーザーごとの上限が不要なら `null` にします (プロジェクト全体の上限だけがかかります)

チームで使う場合は、1 人が使い切ってほかのメンバーが使えなくならないよう、ユーザーごとの上限をプロジェクト全体より小さくするのがおすすめです。

### メンバーを追加する

```hcl
module "bigquery_safe_start" {
  # ...
  bigquery_users = [
    "user:alice@example.com",
    "group:analysts@example.com",
  ]
}
```

`roles/bigquery.jobUser` (クエリの実行) と `roles/bigquery.dataViewer` (データの閲覧) を付与します。

### データセットを作る

```hcl
module "analytics" {
  source = "nitta51/bigquery-safe-start/google//modules/dataset"

  project_id = module.bigquery_safe_start.project_id
  dataset_id = "analytics"
}

# 作業用。テーブルは 7 日で自動的に削除される
module "scratch" {
  source = "nitta51/bigquery-safe-start/google//modules/dataset"

  project_id                    = module.bigquery_safe_start.project_id
  dataset_id                    = "scratch"
  default_table_expiration_days = 7
}
```

### Terraform で管理するもの、しないもの

| Terraform で管理するとよいもの | Terraform 以外で管理するとよいもの |
|---|---|
| データセット、IAM、データ転送の設定など、あまり変わらないインフラ | テーブルのスキーマ、ビュー、データを変換する SQL |

テーブルや SQL は頻繁に変わるので、[dbt](https://www.getdbt.com/) や [Dataform](https://cloud.google.com/dataform) で管理するのがおすすめです。

## 変数

### ルートモジュール

| 変数 | 説明 | デフォルト |
|---|---|---|
| `project_id` | 既存のプロジェクトの ID | (必須) |
| `billing_account` | 予算を作成する請求先アカウントの ID | (必須) |
| `budget_amount` | 1 か月の予算額 (請求先アカウントの通貨) | (必須) |
| `query_usage_per_day_gib` | プロジェクト全体で 1 日にスキャンできる量 (GiB) | `100` |
| `query_usage_per_user_per_day_gib` | ユーザーごとに 1 日にスキャンできる量 (GiB)。`null` で設定しない | `100` |
| `budget_alert_thresholds` | 予算アラートの閾値 (1.0 = 100%) | `[0.5, 0.9, 1.0]` |
| `bigquery_users` | BigQuery を使えるようにするメンバー | `[]` |

### modules/dataset

| 変数 | 説明 | デフォルト |
|---|---|---|
| `project_id` | プロジェクトの ID | (必須) |
| `dataset_id` | データセットの ID | (必須) |
| `location` | ロケーション (作成後は変更できない) | `"US"` |
| `max_time_travel_hours` | タイムトラベル期間 (48〜168 の範囲の 24 の倍数) | `48` |
| `default_table_expiration_days` | テーブルのデフォルトの有効期限 (日) | `null` (期限なし) |
| `default_partition_expiration_days` | パーティションのデフォルトの有効期限 (日) | `null` (期限なし) |
| `storage_billing_model` | `LOGICAL` または `PHYSICAL` | `null` (論理ストレージ課金) |
| `friendly_name` / `description` / `labels` | 表示名、説明、ラベル | — |

## 使用量を確認する

[docs/queries/](docs/queries/) に、BigQuery のコンソールでそのまま実行できる SQL を置いています。

- [expensive_queries.sql](docs/queries/expensive_queries.sql): 直近 7 日間で、スキャン量が大きかったクエリの上位 20 件
- [daily_usage.sql](docs/queries/daily_usage.sql): 日ごと・ユーザーごとのスキャン量 (クォータの上限と比べるのに使う)

## つまずきやすいところ

### `The cloudquotas.googleapis.com API requires a quota project` (403)

ユーザーの認証情報 (ADC) で Cloud Quotas API や Billing Budgets API を呼ぶと、「どのプロジェクトの quota を使うか (quota project)」の指定が必要です。quickstart の `providers.tf` にある次の設定を、消さないでください。

```hcl
provider "google" {
  user_project_override = true
  billing_project       = var.project_id
}
```

`gcloud auth application-default set-quota-project` を実行しても、Terraform の google provider はその設定を読まないので、このエラーは解消しません。

### `Cloud Resource Manager API has not been used in project ...` (403)

[はじめかた](#1-プロジェクトを作る) の `gcloud services enable cloudresourcemanager.googleapis.com` を実行し忘れています。実行してから、1 分ほど待って apply し直してください。

### `Caller does not have required permission to use project ...` (403, `USER_PROJECT_DENIED`)

プロジェクトを作った直後で、権限がまだ反映されていません。数分待ってから apply し直してください。

### `terraform destroy` をしてもクォータが元に戻らない

仕様です。Cloud Quotas API はクォータの設定の削除に対応していないので、destroy しても上限はかかったまま残ります (安全側に倒れる挙動です)。上限を外したいときは、destroy の前に値を大きくして apply してください。

## state を GCS に置く (任意)

最初はローカルに state (`terraform.tfstate`) が作られます。チームで使う場合や、PC が壊れたときに備える場合は、GCS に置いてください。

```bash
gcloud storage buckets create gs://$P-tfstate --project=$P --location=US \
  --uniform-bucket-level-access --public-access-prevention
gcloud storage buckets update gs://$P-tfstate --versioning
```

`providers.tf` の `terraform` ブロックに追記します。

```hcl
terraform {
  backend "gcs" {
    bucket = "my-bq-project-12345-tfstate"
    prefix = "bigquery-safe-start"
  }
}
```

```bash
terraform init -migrate-state
```

state には機密情報が含まれることがあります。バケットを公開しないでください。

## 開発

```bash
# テスト (モックプロバイダを使うので GCP の認証情報は不要)
terraform init -backend=false && terraform test
(cd modules/dataset && terraform init -backend=false && terraform test)

# quickstart の構文チェック
(cd examples/quickstart && terraform init -backend=false && terraform validate)
```

設計で判断したことと、その理由は [docs/DECISIONS.md](docs/DECISIONS.md) にまとめています。

## ライセンス

[MIT](LICENSE)
