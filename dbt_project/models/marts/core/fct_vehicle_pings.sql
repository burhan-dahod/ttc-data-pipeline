{{
  config(
    materialized         = 'incremental',
    table_type           = 'iceberg',
    format               = 'parquet',
    write_compression    = 'snappy',
    partitioned_by       = ['ping_date'],
    unique_key           = ['vehicle_id', 'ping_timestamp_utc'],
    incremental_strategy = 'merge'
  )
}}

WITH watermark AS (
    {% if is_incremental() %}
    SELECT COALESCE(MAX(ping_timestamp_toronto), TIMESTAMP '1970-01-01 00:00:00') AS max_ts
    FROM {{ this }}
    {% else %}
    SELECT TIMESTAMP '1970-01-01 00:00:00' AS max_ts
    {% endif %}
),

source_pings AS (
    SELECT v.*
    FROM {{ ref('stg_silver__vehicles') }} v
    {% if is_incremental() %}
    CROSS JOIN watermark w
    -- Read 15 extra minutes purely as lookback context for LAG()
    WHERE v.ping_date >= CAST(CURRENT_TIMESTAMP AT TIME ZONE 'America/Toronto' AS DATE) - INTERVAL '2' DAY
      AND v.ping_timestamp_toronto >= w.max_ts - INTERVAL '15' MINUTE
    {% endif %}
),

kinematics AS (
    SELECT
        *,
        LAG(ping_timestamp_utc) OVER (
            PARTITION BY vehicle_id
            ORDER BY ping_timestamp_utc ASC
        ) AS prev_ping_timestamp_utc,
        LAG(latitude) OVER (
            PARTITION BY vehicle_id
            ORDER BY ping_timestamp_utc ASC
        ) AS prev_latitude,
        LAG(longitude) OVER (
            PARTITION BY vehicle_id
            ORDER BY ping_timestamp_utc ASC
        ) AS prev_longitude,
        LAG(route_id) OVER (
            PARTITION BY vehicle_id
            ORDER BY ping_timestamp_utc ASC
        ) AS prev_route_id
    FROM source_pings
),

calculated_metrics AS (
    SELECT
        c.*,
        -- Elapsed seconds since the vehicle's previous GPS ping
        CASE
            WHEN c.prev_ping_timestamp_utc IS NOT NULL
                THEN DATE_DIFF('second', c.prev_ping_timestamp_utc, c.ping_timestamp_utc)
            ELSE NULL
        END AS seconds_since_prev_ping,

        -- Haversine surface distance in meters between consecutive GPS coordinates
        CASE
            WHEN c.prev_latitude IS NOT NULL
             AND c.prev_longitude IS NOT NULL
             AND c.latitude IS NOT NULL
             AND c.longitude IS NOT NULL
                THEN 2.0 * 6371000.0 * ASIN(
                    SQRT(
                        LEAST(
                            1.0,
                            POWER(SIN(RADIANS(c.latitude - c.prev_latitude) / 2.0), 2)
                            + COS(RADIANS(c.prev_latitude))
                            * COS(RADIANS(c.latitude))
                            * POWER(SIN(RADIANS(c.longitude - c.prev_longitude) / 2.0), 2)
                        )
                    )
                )
            ELSE NULL
        END AS distance_from_prev_ping_meters
    FROM kinematics c
    {% if is_incremental() %}
    CROSS JOIN watermark w
    -- Drop the 15 min lookback rows now that LAG() is done; keep ONLY new pings from this batch
    WHERE c.ping_timestamp_toronto > w.max_ts
    {% endif %}
),

enriched_facts AS (
    SELECT
        -- Surrogate Fact Key
        TO_HEX(MD5(TO_UTF8(CONCAT(c.vehicle_id, '|', CAST(c.ping_timestamp_utc AS VARCHAR))))) AS ping_sk,

        -- Dimension Foreign Keys (SCD Type 2 point-in-time joins via feed_version)
        TO_HEX(MD5(TO_UTF8(c.vehicle_id)))                                                    AS vehicle_sk,
        r.route_sk,
        s.stop_sk,

        -- Natural Keys
        c.vehicle_id,
        c.route_id,
        c.trip_id,
        c.stop_id,
        c.feed_version,

        -- Spatial & Telemetry Measures
        c.latitude,
        c.longitude,
        c.bearing,
        c.odometer,
        c.current_stop_sequence,
        c.current_status,
        COALESCE(c.occupancy_status, 'NO_DATA_AVAILABLE')                                     AS occupancy_level,
        (c.current_status = 'STOPPED_AT')                                                     AS is_at_stop,
        (c.route_id IS NULL)                                                                  AS is_deadheading,

        -- Kinematics & Derived Speed (filtered for valid 1s–180s intervals and <= 120 km/h)
        c.seconds_since_prev_ping,
        ROUND(c.distance_from_prev_ping_meters, 2)                                            AS distance_from_prev_ping_meters,
        ROUND(c.reported_speed_mps * 3.6, 2)                                                  AS reported_speed_kmh,
        CASE
            WHEN c.seconds_since_prev_ping BETWEEN 1 AND 180
             AND (c.distance_from_prev_ping_meters / c.seconds_since_prev_ping) * 3.6 <= 120.0
                THEN ROUND((c.distance_from_prev_ping_meters / c.seconds_since_prev_ping) * 3.6, 2)
            ELSE NULL
        END                                                                                   AS calculated_speed_kmh,
        CASE
            WHEN c.seconds_since_prev_ping BETWEEN 1 AND 180
             AND (c.distance_from_prev_ping_meters / c.seconds_since_prev_ping) * 3.6 < 2.0
                THEN TRUE
            ELSE FALSE
        END                                                                                   AS is_stationary,

        -- Time & Service Period Attributes (Toronto Local Time)
        c.ping_timestamp_utc,
        c.ping_timestamp_toronto,
        EXTRACT(HOUR FROM c.ping_timestamp_toronto)                                           AS ping_hour_toronto,
        DAY_OF_WEEK(c.ping_timestamp_toronto)                                                 AS day_of_week_num,
        (DAY_OF_WEEK(c.ping_timestamp_toronto) IN (6, 7))                                     AS is_weekend,
        CASE
            WHEN DAY_OF_WEEK(c.ping_timestamp_toronto) IN (6, 7)
                THEN 'Weekend'
            WHEN EXTRACT(HOUR FROM c.ping_timestamp_toronto) BETWEEN 6 AND 8
                THEN 'AM Peak (06:00-09:00)'
            WHEN EXTRACT(HOUR FROM c.ping_timestamp_toronto) BETWEEN 9 AND 14
                THEN 'Midday (09:00-15:00)'
            WHEN EXTRACT(HOUR FROM c.ping_timestamp_toronto) BETWEEN 15 AND 18
                THEN 'PM Peak (15:00-19:00)'
            WHEN EXTRACT(HOUR FROM c.ping_timestamp_toronto) BETWEEN 19 AND 23
                THEN 'Evening (19:00-00:00)'
            ELSE 'Overnight (00:00-06:00)'
        END                                                                                   AS service_period,

        -- Iceberg Partition Column
        c.ping_date
    FROM calculated_metrics c
    LEFT JOIN {{ ref('dim_routes') }} r
        ON c.route_id = r.route_id
       AND c.feed_version = r.feed_version
    LEFT JOIN {{ ref('dim_stops') }} s
        ON c.stop_id = s.stop_id
       AND c.feed_version = s.feed_version
)

SELECT *
FROM enriched_facts