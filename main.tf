locals {
  # Cloud Quotas API では、BigQuery のクエリ量のクォータは MiB 単位で指定する
  mib_per_gib = 1024

  # 有効にする API は必要最小限にする
  services = [
    "bigquery.googleapis.com",
    "billingbudgets.googleapis.com", # 予算の作成に必要
    "cloudquotas.googleapis.com",    # クォータの設定に必要
  ]

  # AI 関数のトークンのクォータ。null のものは設定しない
  ai_token_quotas = {
    for quota_id, value in {
      GenAiInputTokensPerDay         = var.ai_input_tokens_per_day
      GenAiOutputTokensPerDay        = var.ai_output_tokens_per_day
      GenAiInputTokensPerUserPerDay  = var.ai_input_tokens_per_user_per_day
      GenAiOutputTokensPerUserPerDay = var.ai_output_tokens_per_user_per_day
    } : quota_id => value if value != null
  }

  bigquery_user_roles = [
    "roles/bigquery.jobUser",
    "roles/bigquery.dataViewer",
  ]
}

#------------------------------------------------------------------------------
# プロジェクトと API
#
# プロジェクトは事前に手動で作成する (README を参照)。
# Terraform でプロジェクト自体を作ると、ユーザーの ADC で Cloud Quotas API や
# Billing Budgets API を呼ぶときの quota project がまだ存在せず、複雑になるため。
#------------------------------------------------------------------------------

data "google_project" "this" {
  project_id = var.project_id
}

resource "google_project_service" "this" {
  for_each = toset(local.services)

  project = data.google_project.this.project_id
  service = each.value

  # destroy で API を無効にすると、Terraform 以外で使っている機能まで止まるおそれがあるので、無効化はしない
  disable_on_destroy = false
}

#------------------------------------------------------------------------------
# クエリのクォータ
#
# 注意: Cloud Quotas API は QuotaPreference の削除に対応していないので、
# terraform destroy をしてもクォータは元の値に戻らない (上限は残る)。
#------------------------------------------------------------------------------

resource "google_cloud_quotas_quota_preference" "query_usage_per_day" {
  parent   = "projects/${data.google_project.this.project_id}"
  name     = "bigquery_googleapis_com-QueryUsagePerDay"
  service  = "bigquery.googleapis.com"
  quota_id = "QueryUsagePerDay"

  quota_config {
    preferred_value = var.query_usage_per_day_gib * local.mib_per_gib
  }

  # デフォルト (200 TiB) から大幅に下げるため、減少幅のチェックを無視する
  ignore_safety_checks = "QUOTA_DECREASE_BELOW_USAGE,QUOTA_DECREASE_PERCENTAGE_TOO_HIGH"
  justification        = "Cost guardrail managed by bigquery-safe-start"

  depends_on = [google_project_service.this]
}

resource "google_cloud_quotas_quota_preference" "query_usage_per_user_per_day" {
  count = var.query_usage_per_user_per_day_gib == null ? 0 : 1

  parent   = "projects/${data.google_project.this.project_id}"
  name     = "bigquery_googleapis_com-QueryUsagePerUserPerDay"
  service  = "bigquery.googleapis.com"
  quota_id = "QueryUsagePerUserPerDay"

  # dimensions は空にする。"user" には値を指定できず、空にすると全ユーザーに適用される。

  quota_config {
    preferred_value = var.query_usage_per_user_per_day_gib * local.mib_per_gib
  }

  ignore_safety_checks = "QUOTA_DECREASE_BELOW_USAGE,QUOTA_DECREASE_PERCENTAGE_TOO_HIGH"
  justification        = "Cost guardrail managed by bigquery-safe-start"

  depends_on = [google_project_service.this]
}

#------------------------------------------------------------------------------
# AI 関数のトークンのクォータ
#
# AI.GENERATE、AI.IF、AI.CLASSIFY など、Gemini を呼び出す関数のトークン数の上限。
# 料金は Vertex AI がトークン数に応じて課金する。クエリ量のクォータとは別に設定が必要。
# 埋め込みの生成 (AI.EMBED など) はこのクォータの対象外。
#------------------------------------------------------------------------------

resource "google_cloud_quotas_quota_preference" "ai_tokens" {
  for_each = local.ai_token_quotas

  parent   = "projects/${data.google_project.this.project_id}"
  name     = "bigquery_googleapis_com-${each.key}"
  service  = "bigquery.googleapis.com"
  quota_id = each.key

  quota_config {
    preferred_value = each.value
  }

  # デフォルト (入力 2,000 億、出力 200 億トークン) から大幅に下げるため、減少幅のチェックを無視する
  ignore_safety_checks = "QUOTA_DECREASE_BELOW_USAGE,QUOTA_DECREASE_PERCENTAGE_TOO_HIGH"
  justification        = "Cost guardrail managed by bigquery-safe-start"

  depends_on = [google_project_service.this]
}

#------------------------------------------------------------------------------
# 予算アラート
#
# 通知はデフォルトの受信者 (請求先アカウントの管理者とユーザー) にメールで届く。
#------------------------------------------------------------------------------

resource "google_billing_budget" "this" {
  billing_account = var.billing_account
  display_name    = "bigquery-safe-start: ${var.project_id}"

  budget_filter {
    projects = ["projects/${data.google_project.this.number}"]
  }

  amount {
    specified_amount {
      # currency_code は省略し、請求先アカウントの通貨に従わせる
      units = tostring(var.budget_amount)
    }
  }

  dynamic "threshold_rules" {
    for_each = var.budget_alert_thresholds
    content {
      threshold_percent = threshold_rules.value
    }
  }

  depends_on = [google_project_service.this]
}

#------------------------------------------------------------------------------
# IAM (既存の権限は削除しない、追加型の設定)
#------------------------------------------------------------------------------

resource "google_project_iam_member" "bigquery_users" {
  for_each = {
    for pair in setproduct(var.bigquery_users, local.bigquery_user_roles) :
    "${pair[0]}|${pair[1]}" => { member = pair[0], role = pair[1] }
  }

  project = data.google_project.this.project_id
  role    = each.value.role
  member  = each.value.member

  depends_on = [google_project_service.this]
}
