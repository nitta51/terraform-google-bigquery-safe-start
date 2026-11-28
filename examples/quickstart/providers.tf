terraform {
  required_version = ">= 1.7"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.12, < 9.0"
    }
  }

  # state はまずローカルに置く。GCS に置く方法は README を参照。
}

# 認証には ADC (gcloud auth application-default login) を使う。
#
# Cloud Quotas API と Billing Budgets API は、ユーザーの ADC で呼ぶと quota project が必要になる。
# google provider は ADC ファイルの quota_project_id を読まないので、ここで明示的に指定する。
# (gcloud auth application-default set-quota-project だけでは Terraform には効かない)
#
# この設定にすると、すべての API 呼び出しがこのプロジェクトの quota を使う。
# そのため、プロジェクトの情報を読む Cloud Resource Manager API を事前に有効にしておくこと:
#   gcloud services enable cloudresourcemanager.googleapis.com --project=<project_id>
provider "google" {
  user_project_override = true
  billing_project       = var.project_id
}
