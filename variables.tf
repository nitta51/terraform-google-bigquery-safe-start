#------------------------------------------------------------------------------
# プロジェクト
#------------------------------------------------------------------------------

variable "project_id" {
  description = "BigQuery を使う既存の GCP プロジェクトの ID。プロジェクトは事前に作成し、請求先アカウントを紐づけておくこと (README を参照)。"
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id は 6〜30 文字で、英小文字で始まり、英小文字・数字・ハイフンだけを使い、末尾をハイフン以外にしてください。"
  }
}

variable "billing_account" {
  description = "予算を作成する請求先アカウントの ID (例: 012345-6789AB-CDEF01)。プロジェクトに紐づけたものと同じアカウントを指定する。"
  type        = string

  validation {
    condition     = can(regex("^[0-9A-F]{6}-[0-9A-F]{6}-[0-9A-F]{6}$", var.billing_account))
    error_message = "billing_account は XXXXXX-XXXXXX-XXXXXX の形式 (英大文字と数字) で指定してください。"
  }
}

#------------------------------------------------------------------------------
# クエリのクォータ (オンデマンド課金のスキャン量の上限)
#------------------------------------------------------------------------------

variable "query_usage_per_day_gib" {
  description = "プロジェクト全体で 1 日にスキャンできるデータ量の上限 (GiB)。太平洋時間の 0 時にリセットされる。"
  type        = number
  default     = 100

  validation {
    condition     = var.query_usage_per_day_gib >= 1 && floor(var.query_usage_per_day_gib) == var.query_usage_per_day_gib
    error_message = "query_usage_per_day_gib は 1 以上の整数で指定してください。"
  }
}

variable "query_usage_per_user_per_day_gib" {
  description = "ユーザー (サービスアカウントを含む) ごとに、1 日にスキャンできるデータ量の上限 (GiB)。null にすると設定しない (プロジェクト全体の上限だけがかかる)。"
  type        = number
  default     = 100

  validation {
    condition = (
      var.query_usage_per_user_per_day_gib == null ? true :
      var.query_usage_per_user_per_day_gib >= 1 && floor(var.query_usage_per_user_per_day_gib) == var.query_usage_per_user_per_day_gib
    )
    error_message = "query_usage_per_user_per_day_gib は 1 以上の整数か、null を指定してください。"
  }
}

#------------------------------------------------------------------------------
# 予算アラート
#------------------------------------------------------------------------------

variable "budget_amount" {
  description = "1 か月の予算額。通貨は請求先アカウントの通貨 (JPY、USD など) に従う。予算はアラートのためのもので、課金を止めることはない。"
  type        = number

  validation {
    condition     = var.budget_amount > 0 && floor(var.budget_amount) == var.budget_amount
    error_message = "budget_amount は 1 以上の整数で指定してください。"
  }
}

variable "budget_alert_thresholds" {
  description = "予算アラートを通知する閾値 (1.0 が 100%)。"
  type        = list(number)
  default     = [0.5, 0.9, 1.0]

  validation {
    condition     = length(var.budget_alert_thresholds) > 0 && alltrue([for t in var.budget_alert_thresholds : t > 0])
    error_message = "budget_alert_thresholds には 0 より大きい値を 1 つ以上指定してください。"
  }
}

#------------------------------------------------------------------------------
# IAM
#------------------------------------------------------------------------------

variable "bigquery_users" {
  description = "BigQuery でクエリを実行し、データを閲覧できるようにするメンバー (例: [\"user:alice@example.com\"])。roles/bigquery.jobUser と roles/bigquery.dataViewer をプロジェクト単位で付与する。既存の権限は削除しない。"
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for m in var.bigquery_users : can(regex("^(user|group|serviceAccount|domain):", m))])
    error_message = "bigquery_users の各要素は user: / group: / serviceAccount: / domain: のいずれかで始めてください。"
  }
}
