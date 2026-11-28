# データセットのサブモジュールのテスト。モックプロバイダを使うので、GCP の認証情報は不要。

mock_provider "google" {}

variables {
  project_id = "bq-safe-start-test"
  dataset_id = "analytics"
}

run "defaults" {
  command = plan

  assert {
    condition     = google_bigquery_dataset.this.location == "US"
    error_message = "デフォルトのロケーションは US のはず"
  }

  assert {
    condition     = google_bigquery_dataset.this.max_time_travel_hours == "48"
    error_message = "タイムトラベル期間のデフォルトは 48 時間のはず"
  }

  assert {
    condition     = google_bigquery_dataset.this.default_table_expiration_ms == null
    error_message = "テーブルの有効期限はデフォルトで設定しないはず"
  }

  assert {
    condition     = google_bigquery_dataset.this.delete_contents_on_destroy == false
    error_message = "テーブルが残っているデータセットは destroy で消さないはず"
  }
}

run "scratch_dataset" {
  command = plan

  variables {
    default_table_expiration_days = 7
  }

  assert {
    condition     = google_bigquery_dataset.this.default_table_expiration_ms == 604800000
    error_message = "7 日は 604800000 ミリ秒になるはず"
  }
}

run "rejects_invalid_time_travel" {
  command = plan

  variables {
    max_time_travel_hours = 24
  }

  expect_failures = [var.max_time_travel_hours]
}
