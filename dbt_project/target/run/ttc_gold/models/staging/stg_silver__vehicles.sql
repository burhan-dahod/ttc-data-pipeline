create or replace view
    "awsdatacatalog"."ttc_gold_db"."stg_silver__vehicles"
  as
    SELECT
    v.entity_id,
    v.vehicle_id,
    v.trip_id,
    v.route_id,
    v.trip_start_time,
    v.trip_start_date,
    v.schedule_relationship,
    v.latitude,
    v.longitude,
    v.bearing,
    v.speed AS reported_speed_mps,
    v.odometer,
    v.current_stop_sequence,
    v.current_status,
    v.stop_id,
    v.occupancy_status,
    v.timestamp AS ping_timestamp_utc,
    CAST(
        DATE_FORMAT(
            AT_TIMEZONE(WITH_TIMEZONE(v.timestamp, 'UTC'), 'America/Toronto'),
            '%Y-%m-%d %H:%i:%s.%f'
        ) AS TIMESTAMP
    ) AS ping_timestamp_toronto,
    CAST(v.silver_date AS DATE) AS ping_date,
    CAST(v.silver_hour AS INTEGER) AS ping_hour,
    f.feed_version
FROM "awsdatacatalog"."ttc_silver_db"."vehicles" v
LEFT JOIN "awsdatacatalog"."ttc_silver_db"."dim_feed_versions" f
    ON CAST(AT_TIMEZONE(CAST(v.timestamp AS TIMESTAMP WITH TIME ZONE), 'America/Toronto') AS TIMESTAMP) >= f.feed_start_date
   AND CAST(AT_TIMEZONE(CAST(v.timestamp AS TIMESTAMP WITH TIME ZONE), 'America/Toronto') AS TIMESTAMP) < COALESCE(f.feed_end_date, TIMESTAMP '2099-12-31 23:59:59')
