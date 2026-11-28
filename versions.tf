terraform {
  # mock_provider を使った terraform test に 1.7 以上が必要
  required_version = ">= 1.7"

  required_providers {
    google = {
      source = "hashicorp/google"
      # ignore_safety_checks にカンマ区切りで複数の値を指定できるのは v8.12.0 から
      version = ">= 8.12, < 9.0"
    }
  }
}
