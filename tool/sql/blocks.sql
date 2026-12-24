-- Which blocks come, and what they do to a game (the last 28 days).
--
-- How to use it: docs/DATA.md, "The blocks". Put the name of your own table in
-- place of analytics_123456789, then press Run.
--
--   dealt_pct   how often this kind of block comes
--   ends_pct    in how many of the lost games it was left over at the end and
--               fitted nowhere (there can be several in one game)
--   seconds     how long players think before they place it (35 at most)
WITH games AS (
  SELECT
    CONCAT(user_pseudo_id, '/', CAST(event_timestamp AS STRING)) AS id,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'mode') AS mode,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'how') AS how,
    (SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'part') AS part,
    (SELECT STRING_AGG(value.string_value, '' ORDER BY key) FROM UNNEST(event_params)
      WHERE REGEXP_CONTAINS(key, '^b[0-9][0-9]$')) AS record
  FROM `analytics_123456789.events_*`
  WHERE event_name = 'game_blocks'
    AND _TABLE_SUFFIX >= FORMAT_DATE('%Y%m%d', DATE_SUB(CURRENT_DATE(), INTERVAL 28 DAY))
),
lost AS (
  SELECT mode, COUNT(*) AS lost_games
  FROM games
  WHERE how = 'lost' AND part = 1
  GROUP BY mode
),
blocks AS (
  SELECT
    id, mode, how,
    3 * i + 1 AS at,
    IF(STRPOS(record, '+') = 0, 0, LENGTH(record) - STRPOS(REVERSE(record), '+') + 1) AS last_revive,
    SUBSTR(record, 3 * i + 1, 1) AS letter,
    SUBSTR(record, 3 * i + 2, 1) AS place,
    STRPOS('0123456789abcdefghijklmnopqrstuvwxyz', SUBSTR(record, 3 * i + 3, 1)) - 1 AS seconds
  FROM games
  CROSS JOIN UNNEST(GENERATE_ARRAY(0, DIV(LENGTH(record), 3) - 1)) AS i
),
named AS (
  SELECT
    id, mode, place, seconds,
    -- Not the ones before a second chance: that game went on.
    how = 'lost' AND place = '.' AND at > last_revive AS left_over,
    CASE
      WHEN letter = 'a' THEN 'single'
      WHEN letter IN ('b', 'c') THEN 'two'
      WHEN letter IN ('d', 'e') THEN 'three'
      WHEN letter IN ('f', 'g') THEN 'four'
      WHEN letter IN ('h', 'i') THEN 'five'
      WHEN letter = 'j' THEN 'square'
      WHEN letter = 'k' THEN 'big_square'
      WHEN letter IN ('l', 'm', 'n', 'o') THEN 'corner'
      WHEN letter IN ('p', 'q', 'r', 's', 't', 'u') THEN 'l'
      WHEN letter IN ('v', 'w') THEN 't'
      WHEN letter IN ('x', 'y') THEN 'z'
      ELSE 'other'
    END AS kind
  FROM blocks
  WHERE letter != '+'
),
counted AS (
  SELECT
    mode, kind,
    COUNT(*) AS dealt,
    COUNT(DISTINCT IF(left_over, id, NULL)) AS ended,
    AVG(IF(place != '.', seconds, NULL)) AS seconds
  FROM named
  GROUP BY mode, kind
)
SELECT
  counted.mode,
  counted.kind,
  counted.dealt,
  ROUND(100 * counted.dealt / SUM(counted.dealt) OVER (PARTITION BY counted.mode), 1) AS dealt_pct,
  ROUND(100 * counted.ended / lost.lost_games, 1) AS ends_pct,
  ROUND(counted.seconds, 1) AS seconds
FROM counted
LEFT JOIN lost ON lost.mode = counted.mode
ORDER BY counted.mode, ends_pct DESC
