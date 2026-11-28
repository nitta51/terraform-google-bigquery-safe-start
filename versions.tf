terraform {
  # mock_provider を使った terraform test に 1.7 以上が必要
  required_version = ">= 1.7"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.0, < 9.0"
    }
  }
}
