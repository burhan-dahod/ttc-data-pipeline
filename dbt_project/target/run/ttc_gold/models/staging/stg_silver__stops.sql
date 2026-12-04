create or replace view
    "awsdatacatalog"."ttc_gold_db"."stg_silver__stops"
  as
    SELECT
    s.stop_id,
    s.stop_code,
    s.stop_name,
    s.stop_lat,
    s.stop_lon,
    s.location_type,
    s.parent_station,
    s.wheelchair_boarding,
    s.feed_version,
    f.feed_start_date AS valid_from,
    f.feed_end_date   AS valid_to
FROM "awsdatacatalog"."ttc_silver_db"."stops" s
LEFT JOIN "awsdatacatalog"."ttc_silver_db"."dim_feed_versions" f
    ON s.feed_version = f.feed_version
