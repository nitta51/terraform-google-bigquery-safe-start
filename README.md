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
| **クエリ量の上限 (プロジェクト全体)** | プロジェクト全体で、1 日にスキャンできるデータ量に上限をかける | **30 GiB / 日** |
| **クエリ量の上限 (ユーザーごと)** | 1 人 (サービスアカウントを含む) が 1 日にスキャンできるデータ量に上限をかける | **30 GiB / 日** |
| **AI 関数のトークンの上限** | AI.GENERATE などで Gemini を呼び出すときの、1 日の入力・出力トークン数に上限をかける | **0 (使えない)** |
| **予算アラート** | 月の予算の 50% / 90% / 100% に達したら、メールで通知する | 金額は自分で指定 |
| **データセットの安全なデフォルト** | タイムトラベル期間を最短の 48 時間にする。作業用のデータセットにはテーブルの有効期限も設定できる | サブモジュールで提供 |
| **API の最小化** | 必要な API (BigQuery、Cloud Quotas、Billing Budgets) だけを有効にする | — |
| **IAM** | 指定したメンバーに、クエリの実行とデータの閲覧の権限を付与する (既存の権限は変更しない) | 何もしない |

### いくらになるかの目安

デフォルトの 30 GiB / 日の上限で、毎日上限まで使い切った場合の目安です。

- 1 か月のスキャン量: 30 GiB × 31 日 = 930 GiB
- クエリは毎月最初の 1 TiB (= 1024 GiB) まで無料
- **毎日使い切っても、無料枠に収まる計算です**

上限はおおよその値なので、これは保証ではなく目安です (下の「できないこと」を参照)。

ただし無料枠は、プロジェクトごとではなく**請求先アカウントごと**です。同じ請求先アカウントのほかのプロジェクトでも BigQuery を使っている場合は、その分だけ無料枠が減ります。

30 GiB / 日は、学習や個人の分析、小規模データには十分な量です。足りなくなったら変数を変更してapplyすれば上げられます。

> 料金はロケーションによって違います。最新の料金は [BigQuery の料金](https://cloud.google.com/bigquery/pricing) を確認してください。

## できないこと (知っておいてほしい制約)

- **1 クエリあたりの上限 (`maximum_bytes_billed`) はかけられません。** これはクエリを実行する側 (クライアント) の設定で、プロジェクト単位で強制する仕組みがないためです。代わりに 1 日あたりの上限で守ります。
- **上限はおおよその値で、超えることがあります。** 上限を超えるクエリは基本的に実行前に拒否されますが、Google の公式ドキュメントでは「概算」とされていて、上限を超えるクエリが実行されることがあります。このモジュールの金額は、すべて保証ではなく目安です。
- **埋め込みの生成 (`AI.EMBED` など) の料金は、AI 関数のトークンの上限の対象外です。** 課金の仕組みが違うため、Google のトークンのクォータが適用されません。
- **Vertex AI で学習する BigQuery ML のモデル (ブースティング木、DNN、AutoML など) の料金は、上限の対象外です。** 詳しくは [BigQuery ML を使うには](#bigquery-ml-を使うには) を参照してください。
- **予算アラートは知らせるだけで、課金は止まりません。** 課金を自動で止める仕組み (キルスイッチ) は、BigQuery 以外のサービスまで止めてしまう危険があるので、このモジュールでは扱っていません。
- **ストレージの料金は上限の対象外です。** データを保存しているだけでかかる料金は、クエリのクォータでは止まりません。不要なデータは削除するか、テーブルの有効期限を設定してください。(US のストレージ料金は、論理ストレージ課金で 1 GiB あたり月約 $0.02、90 日間変更のないデータは約 $0.01 です。毎月 10 GiB までは無料なので、多くの場合は安く済みます)
- **オンデマンド課金だけが対象です。** Editions (スロットの予約) を使っている場合、クエリのクォータは効きません。

## はじめかた

### 0. 必要なもの

- [Google Cloud CLI (gcloud)](https://cloud.google.com/sdk/docs/install)
- [Terraform](https://developer.hashicorp.com/terraform/install) 1.7 以上 (または OpenTofu 1.8 以上)
- GCP の請求先アカウント

### 1. プロジェクトを作る

プロジェクトは、Terraform を使わずに gcloud で作ります。

```bash
P=my-bq-project-12345          # プロジェクト ID (世界中で一意。6〜30 文字の英小文字・数字・ハイフン)
BA=XXXXXX-XXXXXX-XXXXXX        # 請求先アカウントの ID。`gcloud billing accounts list` で確認できる

gcloud projects create $P
gcloud billing projects link $P --billing-account=$BA
gcloud services enable cloudresourcemanager.googleapis.com --project=$P
gcloud auth application-default login
```

### 2. Terraform のコードを書く

作業用のディレクトリを作り、次の 3 つのファイルを置きます。モジュールは `terraform init` のときに Terraform Registry から自動でダウンロードされるので、このリポジトリを使わずに利用できます。

```bash
mkdir my-bigquery-infra && cd my-bigquery-infra
```

`main.tf`

```hcl
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.12, < 9.0"
    }
  }
}

# Cloud Quotas API と Billing Budgets API を ADC で呼ぶには、この 2 行が必要
provider "google" {
  user_project_override = true
  billing_project       = var.project_id
}

module "bigquery_safe_start" {
  source  = "nitta51/bigquery-safe-start/google"
  version = "~> 1.0"

  project_id      = var.project_id
  billing_account = var.billing_account
  budget_amount   = var.budget_amount
}
```

Terraform を利用してデータセットを作る場合は、[Terraform でデータセットを作る](#terraform-でデータセットを作る) を参照してください。

`variables.tf`

```hcl
variable "project_id" {
  type = string
}

variable "billing_account" {
  type = string
}

variable "budget_amount" {
  type = number
}
```

`terraform.tfvars`

```hcl
project_id      = "my-bq-project-12345"
billing_account = "XXXXXX-XXXXXX-XXXXXX"
budget_amount   = 3000 # 1 か月の予算。通貨は請求先アカウントの通貨 (円なら円)
```

`terraform.tfvars` にはご自身の請求先アカウントの ID が入り、`terraform.tfstate` には機密情報が含まれることがあります。Git で管理する場合は、どちらも `.gitignore` に入れてください。

同じ内容のファイル一式は [examples/quickstart](examples/quickstart) にもあります (こちらはデータセットを作る例も含みます)。

### 3. apply する

```bash
terraform init
terraform plan
terraform apply
```

### 4. 確認する

```bash
# クォータ: 30720 (MiB = 30 GiB) になっていれば OK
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
  query_usage_per_day_gib          = 500 # プロジェクト全体で 1 日 500 GiB
  query_usage_per_user_per_day_gib = 100 # 1 人あたり 1 日 100 GiB
}
```

- 上限は**太平洋時間の 0 時** (日本時間の 16 時または 17 時) にリセットされます
- 上限を**下げる**変更は数分で反映されます
- 上限を**上げる**変更は、Google の承認が必要になり、時間がかかることがあります
- ユーザーごとの上限が不要なら、最初の apply の前に `null` にします (プロジェクト全体の上限だけがかかります)。apply した後に `null` にしても上限は残るので、[上限を外すには](#上限を外すには) の手順に従ってください

チームで使う場合は、1 人が使い切ってほかのメンバーが使えなくならないよう、ユーザーごとの上限をプロジェクト全体より小さくするのがおすすめです。

### AI 関数を使うには

`AI.GENERATE`、`AI.IF`、`AI.CLASSIFY` などの AI 関数は、Gemini を呼び出すたびに Vertex AI がトークン数に応じて課金します。**この料金はクエリ量の上限では止まりません。** Google のデフォルトの上限は 1 日あたり入力 2,000 億・出力 200 億トークンと非常に大きい設定です。

そこでこのモジュールは、AI 関数のトークンの上限を**デフォルトで 0** にしています。上限が 0 のまま AI 関数を使うと、次のエラーで止まります。

```
Resources exceeded during query execution: Quota exceeded for metric bigquery.googleapis.com/quota/query/ai_...
```

使うときは、自分で上限を決めて上げてください。

```hcl
module "bigquery_safe_start" {
  # ...
  ai_input_tokens_per_day  = 1200000 # 1 日 120 万トークン
  ai_output_tokens_per_day = 120000  # 1 日 12 万トークン (思考トークンを含む)
}
```

あわせて Vertex AI の API を有効にします。

```bash
gcloud services enable aiplatform.googleapis.com --project=$P
```

Vertex AI の API を有効にすると、Vertex AI で学習する BigQuery ML のモデルも使えるようになります。こちらの料金はこのモジュールの上限では止まらないので注意してください ([BigQuery ML を使うには](#bigquery-ml-を使うには) を参照)。

#### 上限ごとの金額の目安

BigQuery のデフォルトのモデル (gemini-3.5-flash-lite) で、毎日上限まで使い切った場合に、月の金額がおよそ $5 / $20 / $100 になる上限です。入力と出力の比率は 10 : 1 と仮定しています (2026 年 11 月時点の通常料金、31 日で計算)。

| 月の目安 | `ai_input_tokens_per_day` | `ai_output_tokens_per_day` | 1 日にできることの目安 | 同じ上限で、いちばん高いモデル (gemini-4-carbon) を使った場合 |
|---|---|---|---|---|
| $0 (このモジュールのデフォルト) | `0` | `0` | AI 関数は使えない | $0 |
| **約 $5 / 月** | `300000` (30 万) | `30000` (3 万) | 短い文章 (100 トークン) を約 3,000 行分類 | 約 $61 / 月 |
| **約 $20 / 月** | `1200000` (120 万) | `120000` (12 万) | 同じく約 1 万 2,000 行 | 約 $250 / 月 |
| **約 $100 / 月** | `6000000` (600 万) | `600000` (60 万) | 同じく約 6 万行 | 約 $1,230 / 月 |

- 単価 (100 万トークンあたり): gemini-3.5-flash-lite は入力 $0.30・出力 $2.50、gemini-4-carbon は入力 $4.40・出力 $22.00 (リージョン指定のエンドポイントの場合)
- **トークンの上限はモデルごとには分かれていません。** 高いモデルを使うと、同じ上限でも金額は約 12 倍になります。高いモデルを使う場合は、上限を小さくしてください
- **数百万トークンより小さい上限は、正確には効かないことがあります。** Google はトークンを 100 万単位で集計しているためです。$5 / $20 の行の上限は、多少超えることがある目安と考えてください
- 出力には**思考トークン**も含まれます。新しいモデルほど思考トークンが多くなりがちです
- 上限に達すると、それ以降の AI 関数のクエリは拒否されます。実行中のクエリでは、まだ処理していない行がクォータ超過のエラーになります
- 最新の料金は [Vertex AI の料金](https://cloud.google.com/vertex-ai/generative-ai/pricing) を確認してください

使う前に `AI.COUNT_TOKENS` で入力トークン数を見積もり、まずは少ない行数で試すのがおすすめです。

### BigQuery ML を使うには

BigQuery ML は、モデルの種類によって、料金とこのモジュールの上限の効き方が違います。

| モデルの種類 | 例 | 料金 | このモジュールの上限 |
|---|---|---|---|
| **BigQuery の中で学習するモデル** | 線形回帰、ロジスティック回帰、k-means、行列分解、PCA、ARIMA_PLUS、`AI.FORECAST` | BigQuery のクエリ料金 (学習は割高になることがある) | ✅ クエリ量の上限が効く |
| **Vertex AI で学習するモデル** | ブースティング木、ランダムフォレスト、DNN、Wide & Deep、オートエンコーダー、AutoML | Vertex AI の学習料金 + BigQuery のクエリ料金 | ❌ 学習の料金は止まらない |
| **インポートしたモデル** | ONNX、TensorFlow、XGBoost | 推論は BigQuery のクエリ料金 (`CREATE MODEL` 自体は無料) | ✅ クエリ量の上限が効く |

#### BigQuery の中で学習するモデル

そのまま使えます。`CREATE MODEL` (学習) は、同じスキャン量でも通常のクエリより割高になることがあります。クエリ量の上限は、この割増しを含めた金額に換算して数えられるので、**BigQuery ML を使っても、金額は通常のクエリの上限の範囲に収まります。**
例えば50 倍の料金がかかる学習なら、30 GiB / 日の上限で学習に使えるのは、1 日あたり約 600 MiB 分のデータとなります。足りない場合は `query_usage_per_day_gib` を上げてください。学習の前に dry run でスキャン量を確認できます。

#### Vertex AI で学習するモデル

学習は Vertex AI で行われ、Vertex AI の学習料金が別にかかります。**この料金はこのモジュールの上限では止まりません。** また、dry run でスキャン量を事前に見積もることもできません。

これらのモデルは Vertex AI の API (`aiplatform.googleapis.com`) が必要なので、このモジュールのデフォルトの状態では使えません。AI 関数のために Vertex AI の API を有効にすると使えるようになるので、使う場合は予算アラートの金額を低めにしておくなど、自分で費用に気をつけてください。

料金の詳細は [BigQuery ML の料金](https://cloud.google.com/bigquery/pricing#bqml) を確認してください。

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

### Terraform でデータセットを作る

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

### 上限を外すには

**一度 apply した上限は、変数を `null` にしても、`terraform destroy` しても元に戻りません。** Cloud Quotas API がクォータの設定の削除に対応していないため、Terraform の管理から外れるだけで、値はそのまま残ります。たとえば AI 関数の上限を `0` から `null` に変えても、上限は `0` のままで、AI 関数は使えません。

上限を外したいときは、先に値を Google のデフォルトに戻して apply してから、`null` にしてください。

| 変数 | Google のデフォルトに相当する値 |
|---|---|
| `query_usage_per_day_gib` | `204800` (200 TiB) |
| `query_usage_per_user_per_day_gib` | `204800` (プロジェクト全体と同じにすれば、実質的に制限なし) |
| `ai_input_tokens_per_day` | `200000000000` |
| `ai_output_tokens_per_day` | `20000000000` |
| `ai_input_tokens_per_user_per_day` | `150000000000` |
| `ai_output_tokens_per_user_per_day` | `15000000000` |

デフォルトの範囲内で上限を上げる変更は、すぐに反映されます。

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
| `query_usage_per_day_gib` | プロジェクト全体で 1 日にスキャンできる量 (GiB) | `30` |
| `query_usage_per_user_per_day_gib` | ユーザーごとに 1 日にスキャンできる量 (GiB)。`null` で設定しない | `30` |
| `ai_input_tokens_per_day` | プロジェクト全体で 1 日に AI 関数が使える入力トークン数。`null` で設定しない | `0` |
| `ai_output_tokens_per_day` | プロジェクト全体で 1 日に AI 関数が使える出力トークン数 (思考トークンを含む)。`null` で設定しない | `0` |
| `ai_input_tokens_per_user_per_day` | ユーザーごとに 1 日に AI 関数が使える入力トークン数 | `null` (設定しない) |
| `ai_output_tokens_per_user_per_day` | ユーザーごとに 1 日に AI 関数が使える出力トークン数 | `null` (設定しない) |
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

仕様です。Cloud Quotas API はクォータの設定の削除に対応していないので、destroy しても上限はかかったまま残ります (安全側に倒れる挙動です)。変数を `null` にした場合も同じです。上限を外したいときは、[上限を外すには](#上限を外すには) の手順に従ってください。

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

## ライセンス

[MIT](LICENSE)
