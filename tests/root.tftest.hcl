# ルートモジュールのテスト。モックプロバイダを使うので、GCP の認証情報は不要。

mock_provider "google" {}

# data.google_project の number はモックだとランダムな文字列になるので固定する。
# project_id は設定ファイルの値が使われる (OpenTofu では設定値の上書きはエラーになる)。
# OpenTofu 1.8 は mock_provider の中の override_data に対応していないので、ファイルの直下に書く。
override_data {
  target = data.google_project.this
  values = {
    number = "123456789012"
  }
}

variables {
  project_id      = "bq-safe-start-test"
  billing_account = "012345-6789AB-CDEF01"
  budget_amount   = 3000
}

run "defaults" {
  command = plan

  assert {
    condition     = google_cloud_quotas_quota_preference.query_usage_per_day.quota_id == "QueryUsagePerDay"
    error_message = "プロジェクト全体のクォータの quota_id が違う"
  }

  assert {
    condition     = google_cloud_quotas_quota_preference.query_usage_per_day.quota_config[0].preferred_value == "30720"
    error_message = "デフォルトの 30 GiB は 30720 MiB になるはず"
  }

  assert {
    condition     = google_cloud_quotas_quota_preference.query_usage_per_user_per_day[0].quota_config[0].preferred_value == "30720"
    error_message = "ユーザーごとのクォータのデフォルトも 30 GiB (30720 MiB) のはず"
  }

  assert {
    condition     = google_billing_budget.this.budget_filter[0].projects == toset(["projects/123456789012"])
    error_message = "予算の対象はこのプロジェクトだけに絞るはず"
  }

  assert {
    condition     = google_billing_budget.this.amount[0].specified_amount[0].units == "3000"
    error_message = "予算額が反映されていない"
  }

  assert {
    condition     = length(google_billing_budget.this.threshold_rules) == 3
    error_message = "予算アラートの閾値はデフォルトで 3 つのはず"
  }

  assert {
    condition     = toset(keys(google_project_service.this)) == toset(["bigquery.googleapis.com", "billingbudgets.googleapis.com", "cloudquotas.googleapis.com"])
    error_message = "有効にする API が想定と違う"
  }

  assert {
    condition     = length(google_project_iam_member.bigquery_users) == 0
    error_message = "bigquery_users を指定しないときは IAM を変更しないはず"
  }
}

run "ai_tokens_default" {
  command = plan

  assert {
    condition     = toset(keys(google_cloud_quotas_quota_preference.ai_tokens)) == toset(["GenAiInputTokensPerDay", "GenAiOutputTokensPerDay"])
    error_message = "デフォルトではプロジェクト全体の入力と出力のトークンのクォータだけを作るはず"
  }

  assert {
    condition = alltrue([
      for q in google_cloud_quotas_quota_preference.ai_tokens : q.quota_config[0].preferred_value == "0"
    ])
    error_message = "AI 関数のトークンのクォータはデフォルトで 0 (使えない) のはず"
  }
}

run "ai_tokens_custom" {
  command = plan

  variables {
    ai_input_tokens_per_day           = 10000000
    ai_output_tokens_per_day          = 1000000
    ai_input_tokens_per_user_per_day  = 5000000
    ai_output_tokens_per_user_per_day = null
  }

  assert {
    condition     = length(google_cloud_quotas_quota_preference.ai_tokens) == 3
    error_message = "null のユーザーごとの出力のクォータは作らないはず"
  }

  assert {
    condition     = google_cloud_quotas_quota_preference.ai_tokens["GenAiInputTokensPerDay"].quota_config[0].preferred_value == "10000000"
    error_message = "入力のトークン数がそのまま設定されるはず (単位の換算はしない)"
  }

  assert {
    condition     = google_cloud_quotas_quota_preference.ai_tokens["GenAiInputTokensPerUserPerDay"].quota_id == "GenAiInputTokensPerUserPerDay"
    error_message = "ユーザーごとの入力のクォータの quota_id が違う"
  }
}

run "ai_tokens_unmanaged" {
  command = plan

  variables {
    ai_input_tokens_per_day  = null
    ai_output_tokens_per_day = null
  }

  assert {
    condition     = length(google_cloud_quotas_quota_preference.ai_tokens) == 0
    error_message = "すべて null のときは AI 関数のクォータを設定しないはず"
  }
}

run "rejects_negative_ai_tokens" {
  command = plan

  variables {
    ai_output_tokens_per_day = -1
  }

  expect_failures = [var.ai_output_tokens_per_day]
}

run "custom_quota" {
  command = plan

  variables {
    query_usage_per_day_gib          = 1024
    query_usage_per_user_per_day_gib = null
  }

  assert {
    condition     = google_cloud_quotas_quota_preference.query_usage_per_day.quota_config[0].preferred_value == "1048576"
    error_message = "1024 GiB は 1048576 MiB になるはず"
  }

  assert {
    condition     = length(google_cloud_quotas_quota_preference.query_usage_per_user_per_day) == 0
    error_message = "null のときはユーザーごとのクォータを作らないはず"
  }
}

run "bigquery_users" {
  command = plan

  variables {
    bigquery_users = ["user:alice@example.com", "group:analysts@example.com"]
  }

  assert {
    condition     = length(google_project_iam_member.bigquery_users) == 4
    error_message = "2 メンバー x 2 ロール = 4 件の IAM が付与されるはず"
  }
}

run "rejects_invalid_quota" {
  command = plan

  variables {
    query_usage_per_day_gib = 0
  }

  expect_failures = [var.query_usage_per_day_gib]
}

run "rejects_invalid_billing_account" {
  command = plan

  variables {
    billing_account = "not-a-billing-account"
  }

  expect_failures = [var.billing_account]
}
