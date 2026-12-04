create or replace view
    "awsdatacatalog"."ttc_gold_db"."stg_silver__stop_times"
  as
    SELECT
    st.trip_id,
    st.stop_id,
    st.stop_sequence,
    st.arrival_time   AS scheduled_arrival_time,
    st.departure_time AS scheduled_departure_time,
    st.shape_dist_traveled,
    st.timepoint,
    st.feed_version
FROM "awsdatacatalog"."ttc_silver_db"."stop_times" st
