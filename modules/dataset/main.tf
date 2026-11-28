terraform {
  required_version = ">= 1.7"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.0, < 9.0"
    }
  }
}

locals {
  ms_per_day = 24 * 60 * 60 * 1000
}

resource "google_bigquery_dataset" "this" {
  project       = var.project_id
  dataset_id    = var.dataset_id
  friendly_name = var.friendly_name
  description   = var.description
  location      = var.location
  labels        = var.labels

  # タイムトラベル期間を短くして、削除・更新したデータのストレージ料金を抑える
  max_time_travel_hours = var.max_time_travel_hours

  # null のときはデフォルト (論理ストレージ課金) のまま
  storage_billing_model = var.storage_billing_model

  default_table_expiration_ms = (
    var.default_table_expiration_days == null ? null :
    var.default_table_expiration_days * local.ms_per_day
  )
  default_partition_expiration_ms = (
    var.default_partition_expiration_days == null ? null :
    var.default_partition_expiration_days * local.ms_per_day
  )

  # テーブルが残っているデータセットを、terraform destroy で誤って消さないようにする
  delete_contents_on_destroy = false
}
