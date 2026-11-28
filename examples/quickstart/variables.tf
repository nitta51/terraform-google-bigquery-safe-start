variable "project_id" {
  description = "BigQuery を使う既存の GCP プロジェクトの ID。"
  type        = string
}

variable "billing_account" {
  description = "請求先アカウントの ID (例: 012345-6789AB-CDEF01)。`gcloud billing accounts list` で確認できる。"
  type        = string
}

variable "budget_amount" {
  description = "1 か月の予算額。通貨は請求先アカウントの通貨に従う。"
  type        = number
}
