-- 日ごと・ユーザーごとのスキャン量。クォータ (1 日あたりの上限) に対してどれくらい使っているかを確認する。
--
-- 注意: クォータは太平洋時間の 0 時にリセットされるので、日付は America/Los_Angeles で区切っている。
-- `region-us` は、データセットを置いたロケーションに合わせて書き換える。

SELECT
  DATE(creation_time, 'America/Los_Angeles') AS quota_day_pt,
  user_email,
  COUNT(*) AS query_count,
  ROUND(SUM(total_bytes_billed) / POW(1024, 3), 2) AS gib_billed
FROM
  `region-us`.INFORMATION_SCHEMA.JOBS_BY_PROJECT
WHERE
  creation_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 14 DAY)
  AND job_type = 'QUERY'
  AND statement_type != 'SCRIPT'
GROUP BY
  quota_day_pt,
  user_email
ORDER BY
  quota_day_pt DESC,
  gib_billed DESC;
