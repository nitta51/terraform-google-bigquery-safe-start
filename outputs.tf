output "project_id" {
  description = "プロジェクトの ID。必要な API の有効化が終わってから値が確定するので、データセットなどの作成にはこの値を使う。"
  value       = data.google_project.this.project_id

  depends_on = [google_project_service.this]
}

output "project_number" {
  description = "プロジェクトの番号。"
  value       = data.google_project.this.number
}

output "query_usage_per_day_gib" {
  description = "プロジェクト全体の 1 日あたりのスキャン量の上限 (GiB)。"
  value       = var.query_usage_per_day_gib
}

output "query_usage_per_user_per_day_gib" {
  description = "ユーザーごとの 1 日あたりのスキャン量の上限 (GiB)。null のときは設定していない。"
  value       = var.query_usage_per_user_per_day_gib
}

output "ai_token_quotas" {
  description = "AI 関数のトークンのクォータ (quota_id => 1 日あたりのトークン数)。設定していないものは含まない。"
  value       = local.ai_token_quotas
}

output "budget_name" {
  description = "作成した予算のリソース名。"
  value       = google_billing_budget.this.name
}
