create or replace view
    "awsdatacatalog"."ttc_gold_db"."stg_silver__routes"
  as
    SELECT
    r.route_id,
    r.agency_id,
    r.route_short_name,
    r.route_long_name,
    r.route_type,
    CASE r.route_type
        WHEN 0 THEN 'Streetcar'
        WHEN 1 THEN 'Subway'
        WHEN 2 THEN 'Rail'
        WHEN 3 THEN 'Bus'
        ELSE 'Other'
    END AS transit_mode,
    r.route_color,
    r.route_text_color,
    r.feed_version,
    f.feed_start_date AS valid_from,
    f.feed_end_date   AS valid_to
FROM "awsdatacatalog"."ttc_silver_db"."routes" r
LEFT JOIN "awsdatacatalog"."ttc_silver_db"."dim_feed_versions" f
    ON r.feed_version = f.feed_version
