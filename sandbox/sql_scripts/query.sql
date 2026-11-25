INSTALL httpfs;
LOAD httpfs;
INSTALL aws;
LOAD aws;

CREATE OR REPLACE SECRET silver_s3 (
    TYPE s3,
    PROVIDER credential_chain,
    REGION 'us-east-2'
);

    
-- COPY(
--     FROM(
--         DESCRIBE SELECT * FROM read_parquet('s3://ttc-data-silver-951928130946-us-east-2/calendar/feed_version=S1000544/part-000.parquet')
--     )
-- ) TO 'calendar.csv' (HEADER, DELIMITER ','); 
    
-- SELECT * FROM read_parquet('s3://ttc-data-silver-951928130946-us-east-2/calendar/feed_version=S1000544/part-000.parquet');-- WHERE location_type IS NOT NULL


SELECT 
    vehicle_id,
    timestamp,
    COUNT(*) AS total_records,
    COUNT(DISTINCT stop_id) AS unique_stops,
    COUNT(DISTINCT current_stop_sequence) AS unique_sequences,
    COUNT(DISTINCT current_status) AS unique_statuses,
    COUNT(DISTINCT trip_id) AS unique_trips,
    COUNT(DISTINCT route_id) AS unique_routes,
    COUNT(DISTINCT latitude) AS unique_lats,
    COUNT(DISTINCT longitude) AS unique_lons
FROM read_parquet('./sandbox/local_silver_output/vehicles_silver_cleaned.parquet')
GROUP BY vehicle_id, timestamp
HAVING COUNT(*) > 1 
   AND (
        COUNT(DISTINCT stop_id) > 1 
        OR COUNT(DISTINCT current_stop_sequence) > 1 
        OR COUNT(DISTINCT current_status) > 1
        OR COUNT(DISTINCT trip_id) > 1
   )
ORDER BY total_records DESC;


SELECT 
    vehicle_id,
    timestamp,
    stop_id,
    current_stop_sequence,
    current_status,
    latitude,
    longitude
FROM read_parquet('./sandbox/local_silver_output/vehicles_silver.parquet')
WHERE vehicle_id = '4424' --AND timestamp = '1794204775';
ORDER BY timestamp;

SELECT 
    vehicle_id,
    timestamp,
    stop_id,
    current_stop_sequence,
    current_status,
    latitude,
    longitude
FROM read_parquet('./sandbox/local_silver_output/vehicles_silver_cleaned.parquet')
WHERE vehicle_id = '8357'; --AND timestamp = '1794236324';
-- ORDER BY timestamp;



SELECT 
    DISTINCT current_status
FROM read_parquet('./sandbox/local_silver_output/vehicles_silver.parquet');

SELECT 
    vehicle_id,
    timestamp,
    COUNT(DISTINCT current_status) AS unique_statuses,
FROM read_parquet('./sandbox/local_silver_output/vehicles_silver.parquet')
WHERE current_status IS NOT NULL
GROUP BY vehicle_id, timestamp
HAVING unique_statuses > 1;


SELECT 
    *
FROM read_parquet('./sandbox/local_silver_output/vehicles_silver.parquet')
WHERE route_id = '505';