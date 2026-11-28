variable "project_id" {
  description = "データセットを作成するプロジェクトの ID。"
  type        = string
}

variable "dataset_id" {
  description = "データセットの ID (英数字とアンダースコア)。"
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_]+$", var.dataset_id)) && length(var.dataset_id) <= 1024
    error_message = "dataset_id は 1024 文字以内で、英数字とアンダースコアだけを使ってください。"
  }
}

variable "location" {
  description = "データセットのロケーション。作成後は変更できない。"
  type        = string
  default     = "US"
}

variable "friendly_name" {
  description = "データセットの表示名。"
  type        = string
  default     = null
}

variable "description" {
  description = "データセットの説明。"
  type        = string
  default     = null
}

variable "labels" {
  description = "データセットに付けるラベル。"
  type        = map(string)
  default     = {}
}

variable "max_time_travel_hours" {
  description = "タイムトラベル期間 (時間)。48〜168 の範囲の 24 の倍数。短いほど、削除・更新したデータのストレージ料金が安くなる。"
  type        = number
  default     = 48

  validation {
    condition     = var.max_time_travel_hours >= 48 && var.max_time_travel_hours <= 168 && var.max_time_travel_hours % 24 == 0
    error_message = "max_time_travel_hours は 48〜168 の範囲の 24 の倍数で指定してください。"
  }
}

variable "storage_billing_model" {
  description = "ストレージの課金モデル (LOGICAL または PHYSICAL)。null のときはデフォルトの論理ストレージ課金になる。どちらが得かはデータの圧縮率で変わる。"
  type        = string
  default     = null

  validation {
    condition     = var.storage_billing_model == null ? true : contains(["LOGICAL", "PHYSICAL"], var.storage_billing_model)
    error_message = "storage_billing_model は LOGICAL か PHYSICAL を指定してください。"
  }
}

variable "default_table_expiration_days" {
  description = "新しく作るテーブルのデフォルトの有効期限 (日)。作業用のデータセットに設定しておくと、消し忘れたテーブルの料金を防げる。null のときは期限なし。"
  type        = number
  default     = null

  validation {
    condition     = var.default_table_expiration_days == null ? true : var.default_table_expiration_days >= 1
    error_message = "default_table_expiration_days は 1 以上で指定してください。"
  }
}

variable "default_partition_expiration_days" {
  description = "パーティション分割テーブルの、パーティションのデフォルトの有効期限 (日)。null のときは期限なし。"
  type        = number
  default     = null

  validation {
    condition     = var.default_partition_expiration_days == null ? true : var.default_partition_expiration_days >= 1
    error_message = "default_partition_expiration_days は 1 以上で指定してください。"
  }
}
