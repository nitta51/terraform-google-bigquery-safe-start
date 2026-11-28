output "dataset_id" {
  description = "作成したデータセットの ID。"
  value       = google_bigquery_dataset.this.dataset_id
}

output "id" {
  description = "データセットのリソース ID (projects/{project}/datasets/{dataset})。"
  value       = google_bigquery_dataset.this.id
}
