-- 直近 7 日間で、スキャン量 (= オンデマンド課金の料金) が大きかったクエリの上位 20 件
--
-- 使い方:
--   1. `region-us` は、データセットを置いたロケーションに合わせて書き換える
--      (例: 東京リージョンなら `region-asia-northeast1`)
--   2. JOBS_BY_PROJECT の参照には roles/bigquery.resourceViewer などの権限が必要
--
-- 料金の目安は US のオンデマンド料金 ($6.25 / TiB) で計算している。
-- 毎月最初の 1 TiB は無料なので、実際の請求額はこれより少なくなる。
-- ロケーションによって料金は違う。

SELECT
  creation_time,
  user_email,
  job_id,
  ROUND(total_bytes_billed / POW(1024, 3), 2) AS gib_billed,
  ROUND(total_bytes_billed / POW(1024, 4) * 6.25, 4) AS estimated_usd,
  LEFT(query, 200) AS query_head
FROM
  `region-us`.INFORMATION_SCHEMA.JOBS_BY_PROJECT
WHERE
  creation_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 7 DAY)
  AND job_type = 'QUERY'
  AND statement_type != 'SCRIPT' -- スクリプトの親ジョブは子ジョブと重複して数えないよう除外する
ORDER BY
  total_bytes_billed DESC
LIMIT 20;
