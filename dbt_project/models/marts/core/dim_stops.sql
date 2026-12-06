SELECT
    TO_HEX(MD5(TO_UTF8(CONCAT(stop_id, '|', COALESCE(feed_version, 'UNKNOWN'))))) AS stop_sk,
    stop_id,
    stop_code,
    stop_name,
    stop_lat,
    stop_lon,
    location_type,
    parent_station,
    wheelchair_boarding,
    feed_version,
    valid_from,
    valid_to,
    CASE
        WHEN feed_version = MAX(feed_version) OVER () THEN TRUE
        ELSE FALSE
    END AS is_current
FROM {{ ref('stg_silver__stops') }}