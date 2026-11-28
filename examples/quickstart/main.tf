# BigQuery Safe Start のクイックスタート
#
# このディレクトリを自分のリポジトリにコピーして使う。
# プロジェクトは事前に作成しておくこと (README を参照)。
# コピーしたあとは、下の module の source を Terraform Registry のものに書き換えること:
#
#   source  = "nitta51/bigquery-safe-start/google"
#   version = "~> 1.0"

module "bigquery_safe_start" {
  source = "../.."

  project_id      = var.project_id
  billing_account = var.billing_account
  budget_amount   = var.budget_amount

  # デフォルト値: プロジェクト全体で 1 日 30 GiB、ユーザーごとに 1 日 30 GiB (毎日使い切っても無料枠に収まる)
  # query_usage_per_day_gib          = 30
  # query_usage_per_user_per_day_gib = 30

  # bigquery_users = ["user:teammate@example.com"]
}

# 安全なデフォルト (タイムトラベル期間 48 時間など) を設定したデータセット
module "analytics" {
  # コピーしたあとは "nitta51/bigquery-safe-start/google//modules/dataset" に書き換える
  source = "../../modules/dataset"

  project_id = module.bigquery_safe_start.project_id
  dataset_id = "analytics"
  location   = "US"
}

# 作業用のデータセット。テーブルは 7 日で自動的に削除される
module "scratch" {
  source = "../../modules/dataset"

  project_id                    = module.bigquery_safe_start.project_id
  dataset_id                    = "scratch"
  location                      = "US"
  default_table_expiration_days = 7
}
