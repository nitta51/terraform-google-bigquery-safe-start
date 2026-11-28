output "project_id" {
  value = module.bigquery_safe_start.project_id
}

output "query_usage_per_day_gib" {
  value = module.bigquery_safe_start.query_usage_per_day_gib
}
