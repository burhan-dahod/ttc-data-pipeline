SELECT
    TO_HEX(MD5(TO_UTF8(CONCAT(route_id, '|', COALESCE(feed_version, 'UNKNOWN'))))) AS route_sk,
    route_id,
    agency_id,
    route_short_name,
    route_long_name,
    route_type,
    transit_mode,
    route_color,
    route_text_color,
    feed_version,
    valid_from,
    valid_to,
    CASE WHEN valid_to IS NULL THEN TRUE ELSE FALSE END AS is_current
FROM "awsdatacatalog"."ttc_gold_db"."stg_silver__routes"