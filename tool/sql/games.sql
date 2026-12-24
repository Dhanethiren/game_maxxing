-- Whole games, block by block, to replay them and to teach the simulated
-- players how real people play (the last 28 days, at most 20,000 rows).
--
-- How to use it: docs/DATA.md, "The blocks". Put the name of your own table in
-- place of analytics_123456789, press Run, then "Save results" as CSV.
--
-- The players are only numbered here: no ID leaves Google.
WITH games AS (
  SELECT
    user_pseudo_id, event_timestamp,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'mode') AS mode,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'level') AS level,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'how') AS how,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'score') AS score,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'skill') AS skill,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'help') AS help,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'test') AS test,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'part') AS part,
    (SELECT STRING_AGG(value.string_value, '' ORDER BY key) FROM UNNEST(event_params)
      WHERE REGEXP_CONTAINS(key, '^b[0-9][0-9]$')) AS record
  FROM `analytics_123456789.events_*`
  WHERE event_name = 'game_blocks'
    AND _TABLE_SUFFIX >= FORMAT_DATE('%Y%m%d', DATE_SUB(CURRENT_DATE(), INTERVAL 28 DAY))
)
SELECT
  DENSE_RANK() OVER (ORDER BY FARM_FINGERPRINT(user_pseudo_id)) AS player,
  ROW_NUMBER() OVER (PARTITION BY user_pseudo_id ORDER BY event_timestamp) AS game,
  mode, level, how, score, skill, help, test, part, record
FROM games
ORDER BY player, game
LIMIT 20000
