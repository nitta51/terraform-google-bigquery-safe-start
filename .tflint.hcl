config {
  # モジュールの呼び出し先 (examples から ../../ を参照している) も検査する
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "google" {
  enabled = true
  version = "0.41.0"
  source  = "github.com/terraform-linters/tflint-ruleset-google"
}

# ignore_safety_checks はカンマ区切りで複数の値を指定できる (provider のドキュメントに明記されていて、
# E2E テストでも動作を確認済み)。このルールは単一の値しか想定していないので誤検知になる。
rule "google_cloud_quotas_quota_preference_invalid_ignore_safety_checks" {
  enabled = false
}
