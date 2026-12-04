{{
  config(
    materialized         = 'incremental',
    table_type           = 'iceberg',
    format               = 'parquet',
    write_compression    = 'snappy',
    unique_key           = 'vehicle_id',
    incremental_strategy = 'merge'
  )
}}

WITH recent_pings AS (
    SELECT
        v.vehicle_id,
        COALESCE(r.transit_mode, 'Unknown') AS transit_mode,
        COUNT(*)                            AS mode_pings,
        MIN(v.ping_timestamp_toronto)       AS min_seen_at,
        MAX(v.ping_timestamp_toronto)       AS max_seen_at
    FROM {{ ref('stg_silver__vehicles') }} v
    LEFT JOIN {{ ref('stg_silver__routes') }} r
        ON v.route_id = r.route_id
       AND v.feed_version = r.feed_version
    {% if is_incremental() %}
    WHERE v.ping_date >= CAST(CURRENT_TIMESTAMP AT TIME ZONE 'America/Toronto' AS DATE) - INTERVAL '2' DAY
      AND v.ping_timestamp_toronto > (
          SELECT COALESCE(MAX(last_seen_at), TIMESTAMP '1970-01-01 00:00:00')
          FROM {{ this }}
      )
    {% endif %}
    GROUP BY v.vehicle_id, COALESCE(r.transit_mode, 'Unknown')
),

batch_summary AS (
    SELECT
        vehicle_id,
        transit_mode                                    AS batch_primary_mode,
        MIN(min_seen_at) OVER (PARTITION BY vehicle_id) AS batch_first_seen_at,
        MAX(max_seen_at) OVER (PARTITION BY vehicle_id) AS batch_last_seen_at,
        SUM(mode_pings) OVER (PARTITION BY vehicle_id)  AS batch_pings,
        ROW_NUMBER() OVER (
            PARTITION BY vehicle_id
            ORDER BY CASE WHEN transit_mode IN ('Unknown', 'Other') THEN 1 ELSE 0 END ASC,
                     mode_pings DESC
        ) AS rn
    FROM recent_pings
),

deduped_batch AS (
    SELECT *
    FROM batch_summary
    WHERE rn = 1
)

SELECT
    TO_HEX(MD5(TO_UTF8(b.vehicle_id)))                                                      AS vehicle_sk,
    b.vehicle_id,
    {% if is_incremental() %}
    CASE
        WHEN b.batch_primary_mode IN ('Unknown', 'Other')
         AND existing.primary_transit_mode IS NOT NULL
         AND existing.primary_transit_mode NOT IN ('Unknown', 'Other')
            THEN existing.primary_transit_mode
        ELSE b.batch_primary_mode
    END                                                                                     AS primary_transit_mode,
    LEAST(COALESCE(existing.first_seen_at, b.batch_first_seen_at), b.batch_first_seen_at)   AS first_seen_at,
    GREATEST(COALESCE(existing.last_seen_at, b.batch_last_seen_at), b.batch_last_seen_at)   AS last_seen_at,
    COALESCE(existing.total_pings_observed, 0) + b.batch_pings                              AS total_pings_observed
    {% else %}
    b.batch_primary_mode                                                                    AS primary_transit_mode,
    b.batch_first_seen_at                                                                   AS first_seen_at,
    b.batch_last_seen_at                                                                    AS last_seen_at,
    b.batch_pings                                                                           AS total_pings_observed
    {% endif %}
FROM deduped_batch b
{% if is_incremental() %}
LEFT JOIN {{ this }} existing
    ON b.vehicle_id = existing.vehicle_id
{% endif %}