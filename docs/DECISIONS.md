# 設計判断の記録 (Decisions)

BigQuery Safe Start の方針として決めたことを記録する。
変更する場合はこのファイルを更新し、理由を残すこと。

最終更新: 2026-11-28

---

## 1. 想定ユーザー

**組織 (Organization) を持たない個人・小規模チームが、新しく GCP プロジェクトを作って BigQuery を始めるとき。**

- 最も事故 (想定外の高額請求) が起きやすく、困っている層
- 組織ポリシーに依存しないので、誰でもすぐに試せる
- 企業向けの機能 (組織ポリシー、共有 VPC など) は将来オプションとして追加する余地を残す

## 2. 適用範囲と state の扱い

- **プロジェクトは利用者が手動で作り、Terraform はその中だけを管理する** (2026-11-28 に方針を変更)
  - 事前の作業は gcloud のコマンドだけ: `gcloud projects create`、`gcloud billing projects link`、`gcloud services enable cloudresourcemanager.googleapis.com`、`gcloud auth application-default login`
  - 当初は「プロジェクトの作成から Terraform で行う」予定だったが、E2E テストで次の問題が分かったので変更した (詳しくは 4 章の「予算アラートと ADC」)
    - Cloud Quotas API と Billing Budgets API は、ユーザーの ADC で呼ぶと quota project が必要になる。プロジェクトを Terraform で作る方式だと quota project がまだ存在しないので、provider を 2 つに分ける必要があった
    - さらに、プロジェクトを作った直後は IAM が反映されておらず、403 になった (`time_sleep` で待つ必要があった)
  - 変更によって得たもの: provider が 1 つで済む (alias が不要)、待ち時間が不要になる、既存のプロジェクトでも使える、destroy してもプロジェクトは消えない
- **state はまずローカルに置く。** プロジェクトが先にあるので、最初から GCS に置くこともできる。その手順は README に載せる

## 3. コストに上限をかける方式

- **オンデマンド課金 ＋ カスタムクォータのみ**
- **Editions (スロット予約) は扱わない**
- **キルスイッチ (予算超過時に課金を自動で無効化する仕組み) は扱わない**
  - 他のサービスまで止まり、リソースが削除されるおそれがある
  - 予算通知には遅延があり、即時のブレーキにならない
  - Cloud Functions のコードを保守する負担が増える

### 既知の制約 (README に明記する)

- `maximum_bytes_billed` (1 クエリあたりのスキャン上限) はプロジェクト単位で強制できず、Terraform では設定できない
- カスタムクォータは事前にチェックされる。残りのクォータを超えるクエリは、実行される前に拒否される (E2E テストで確認済み)。ただし公式ドキュメントでは概算とされていて、上限を超えるクエリがまれに実行されることがある

## 4. v1 に含める防御策

| 防御策 | v1 | 内容 |
|---|---|---|
| カスタムクォータ | ✅ | プロジェクト全体の 1 日あたりの上限と、ユーザーごとの 1 日あたりの上限 (`QueryUsagePerDay` / `QueryUsagePerUserPerDay`) |
| 予算アラート | ✅ | `google_billing_budget` によるメール通知。止める仕組みではなく、気づくための仕組み |
| データセットの安全なデフォルト | ✅ | タイムトラベル期間の短縮、テーブル有効期限 (任意) など |
| API の最小化 | ✅ | BigQuery に必要な API だけを有効にする |
| IAM | △ | jobUser や dataViewer を付与するメンバーを変数で渡す程度の最小限 |
| 監査ログのシンクとアラート | ❌ | v1 では見送る。代わりに INFORMATION_SCHEMA.JOBS で高コストなクエリを見つける SQL をドキュメントに載せる |

### ストレージ関連の方針

- `max_time_travel_hours`: 168 時間から 48 時間 (最小値) に短縮する
- `default_table_expiration_ms`: 任意で指定する (作業用データセット向け)
- `storage_billing_model`: デフォルトは論理ストレージ課金のままにする。物理ストレージ課金との損得は README で解説する

### クォータの実装方式 (2026-11-28 調査済み)

**`google_cloud_quotas_quota_preference` (Cloud Quotas API) を使う。**

| | `google_cloud_quotas_quota_preference` | `google_service_usage_consumer_quota_override` |
|---|---|---|
| provider | **GA の `google` provider で使える** | `google-beta` provider でしか使えない |
| 対象の指定 | `service` と `quota_id` で指定する (読みやすい) | `metric` と `limit` を urlencode して指定する |
| 既知の問題 | — | コンソールで先に値を設定していると 409 エラーになる |

`gcloud beta quotas info describe` で確認した、BigQuery のクォータの実際の値:

| quota_id | 単位 | デフォルト値 | 次元 |
|---|---|---|---|
| `QueryUsagePerDay` | **MiB** (`MiBy`) | 209715200 (= 200 TiB) | なし (プロジェクト全体) |
| `QueryUsagePerUserPerDay` | **MiB** (`MiBy`) | 9223372036854775807 (= 無制限) | `user` |

- 指定する値の単位は MiB。コンソールでは TiB で入力するが、API では MiB で指定する。100 GiB は `102400`
- `dimensions` は空にする。`user` の次元は値を指定できず、指定しなければ全ユーザーに適用される
- 値を下げる幅が大きい (200 TiB から 100 GiB) ので、`ignore_safety_checks = "QUOTA_DECREASE_PERCENTAGE_TOO_HIGH"` が必要になる見込み (未検証)
- **`terraform destroy` をしてもクォータは元に戻らない。** Cloud Quotas API が QuotaPreference の削除に対応しておらず、provider 側でも削除をしない設定 (`exclude_delete: true`) になっている。destroy しても上限が外れないので、安全側に倒れる。README に明記する
- 有効化する API に `cloudquotas.googleapis.com` を加える
- 権限: `roles/cloudquotas.admin`。プロジェクトのオーナーであれば持っている
- クォータは太平洋時間の 0 時にリセットされる (README に明記する)

**E2E テスト:** クォータの値が反映されることは確認済み (4 章の「予算アラートと ADC」の E2E テストの結果を参照)。上限を超えたクエリが実行前に拒否されることも確認済み。

### 予算アラートと ADC (2026-11-28 調査、E2E テスト済み)

- provider のドキュメントには次の警告がある: ユーザーの ADC で `google_billing_budget` を使うときは、quota project を指定する必要がある。指定しないと 403 になる
- E2E テストで、**Cloud Quotas API も同じく quota project が必要**だと分かった (403 `SERVICE_DISABLED`。consumer が gcloud の OAuth クライアントのプロジェクトになっていた)
- 当初は「Terraform で作るプロジェクトを `user_project_override` 付きの別の provider で quota project にする」方式を試した。しかし、IAM の反映が遅れて 403 (`USER_PROJECT_DENIED`) になり、構成も複雑になった
- 2 回目の E2E テストで、**google provider は ADC ファイルの `quota_project_id` を読まない**と分かった。`gcloud auth application-default set-quota-project` で設定しても、consumer は gcloud の OAuth クライアントのプロジェクトのままで、403 になった (golang/oauth2 の issue 702 で報告されている既知の挙動)
- **結論:** プロジェクトを手動で作ってもらい、provider を 1 つだけ使って、そこで `user_project_override = true` と `billing_project = var.project_id` を指定する。プロジェクトがすでに存在するので、provider 全体にこの設定をかけても問題ない
  - 3 回目の E2E テストで、この設定にするとすべての API 呼び出しの consumer がこのプロジェクトになり、無効になっている Cloud Resource Manager API で `data.google_project` が 403 になると分かった。data source は plan の段階で読まれるので、Terraform で API を有効にしても間に合わない
    → 事前の手順に `gcloud services enable cloudresourcemanager.googleapis.com` を加える。Service Usage API は新しいプロジェクトで最初から有効になっている。cloudquotas と billingbudgets は Terraform が `depends_on` の順で有効にする
    → provider を 2 つに分けて (override なしと override あり) 手順を減らす案もあったが、利用者のコードの単純さを優先した
  - `user_project_override = true` だけだと、リソースが属するプロジェクトが quota project として使われる。しかし予算は請求先アカウントに属するリソースでプロジェクトを持たないので、`billing_project` の指定も必要

**予算の設計:**

- 通知先は、デフォルトの IAM の受信者 (請求先アカウントの管理者とユーザー) にする。個人の場合は本人に届くので、メールアドレスの変数は不要
- `currency_code` は省略し、請求先アカウントの通貨に従わせる。利用者が指定するのは金額だけ
- `budget_filter.projects` で対象のプロジェクトに限定する。プロジェクト番号は `data.google_project` で取得する
- 閾値は 50% / 90% / 100%

**E2E テストの結果 (2026-11-28, 手動でプロジェクトを作る方式):**

- ✅ apply が通った (API 3 つ、クォータ 2 つ、予算、データセット 2 つ)
- ✅ クォータ: `QueryUsagePerDay` と `QueryUsagePerUserPerDay` の preferred と granted がどちらも 102400 MiB になり、実際に適用されている値も 102400 になった。`ignore_safety_checks` を指定した大幅な引き下げも即座に反映された
- ✅ 予算: 請求先アカウントの通貨 (JPY) が自動で使われ、対象はこのプロジェクトだけになり、閾値も 50% / 90% / 100% になった

- ✅ 上限を超えたクエリが拒否された: ユーザーごとの上限を 1 GiB に下げ、6.8 GiB のクエリを実行したところ、1 回目から `Custom quota exceeded: Your usage exceeded the custom quota for QueryUsagePerUserPerDay` で拒否された。値を変更した場合 (100 GiB から 1 GiB) の apply も問題なく通った

## 5. デフォルト値

| 変数 | デフォルト | 補足 |
|---|---|---|
| プロジェクト全体の 1 日あたりのクエリ量 | **100 GiB** | 月の最悪値は約 3 TiB。無料枠 1 TiB を引いて約 2 TiB、およそ $12〜15/月 |
| ユーザーごとの 1 日あたりのクエリ量 | **100 GiB** | プロジェクト全体と同じ値。チームで使うときは下げてもらう |
| 予算額 | **必須 (デフォルトなし)** | 通貨と金額は利用者ごとに違うため |
| 予算の通知閾値 | 50% / 90% / 100% | |
| タイムトラベル期間 | 48 時間 | |
| ロケーション | **US** | マルチリージョン。最も安い |

## 6. リポジトリ構成

```
terraform-google-bigquery-safe-start/
├── main.tf, variables.tf, outputs.tf, versions.tf  # ルートモジュール: 既存のプロジェクトに安全な設定を入れる
├── modules/
│   └── dataset/          # サブモジュール: 安全なデフォルトのデータセット
├── examples/
│   └── quickstart/       # 利用者がコピーして使う出発点
└── docs/
    ├── DECISIONS.md
    └── queries/          # 高コストなクエリを見つける SQL
```

- Terraform Registry に公開するため、リポジトリ直下をルートモジュールにする
- **利用者のコードは利用者自身のリポジトリに置く。** `examples/quickstart` をコピーし、Registry のモジュールを `version` を固定して参照する
  - こうしておけば、安全設定を改善したときに、利用者は version を上げるだけで反映できる
- テンプレートリポジトリ (`bigquery-safe-start-template`) は、利用者が増えてから追加を検討する
- Terraform で管理するもの: データセット、IAM、転送設定などの変更が少ないインフラ
- Terraform で管理しないもの: テーブルのスキーマ、ビュー、変換の SQL。dbt / Dataform を推奨すると README に書く

## 7. 対応バージョン

- Terraform `>= 1.7` (モックプロバイダを使った `terraform test` を使うため)。OpenTofu は 1.8 以上
- OpenTofu も公式にサポートし、CI で両方をテストする
- google provider は `>= 8.0, < 9.0` (2026-11 時点の最新メジャーは v8)

## 8. ドキュメントの言語

- **README は日本語のみ**
- 英語版は要望があれば作る
- 「日本語で読める BigQuery の安全な始め方」であることを差別化のポイントにする

## 9. ライセンスと CI

- **ライセンス: MIT**
- CI (GitHub Actions)
  - `terraform fmt` / `terraform validate`
  - `tflint`
  - `trivy config`
  - モックプロバイダを使った `terraform test` (課金アカウントを CI に渡さない)
  - `terraform-docs` (README の変数表を自動生成する)
  - `release-please` (セマンティックバージョニングとタグ付け。Registry への公開に必要)
- 実際の GCP に適用する E2E テストは、v1 では手動で行う

## 10. 名前

- GitHub リポジトリ名: `terraform-google-bigquery-safe-start` (Registry の命名規則に合わせる)
- 表示名: **BigQuery Safe Start**

> 注: ローカルのディレクトリ名は `bigquery-safe-start`。GitHub に push するときは、上記のリポジトリ名で作成する。
