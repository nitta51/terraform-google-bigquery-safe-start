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

# ignore_safety_checks にカンマ区切りで複数の値を指定できるのは provider v8.12.0 から。
# tflint-ruleset-google v0.41.0 のこのルールは、それより前の provider の定義
# (単一の値だけを受け付ける) から作られているので、無効にする。
# provider の下限は versions.tf で >= 8.12 にしている。
rule "google_cloud_quotas_quota_preference_invalid_ignore_safety_checks" {
  enabled = false
}
