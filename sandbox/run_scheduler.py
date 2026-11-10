import time
from datetime import datetime, timezone
from ingest import fetch_and_store_bronze

# Polling interval set to 60 seconds (1 minute)
POLL_INTERVAL_SECONDS = 60

if __name__ == "__main__":
  print(
      f"Starting local Bronze Layer ingestion scheduler. Polling every"
      f" {POLL_INTERVAL_SECONDS} seconds (1 minute)."
  )
  print("Press Ctrl+C to stop the scheduler.\n")

  try:
    while True:
      loop_start_time = time.time()

      # Execute the ingestion and S3 upload
      fetch_and_store_bronze()

      # Calculate elapsed time to maintain a precise cadence
      elapsed_time = time.time() - loop_start_time
      sleep_time = max(0, POLL_INTERVAL_SECONDS - elapsed_time)

      if sleep_time > 0:
        time.sleep(sleep_time)
      else:
        now_str = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S")
        print(f"[{now_str}] Warning: Ingestion took longer than {POLL_INTERVAL_SECONDS}s!")

  except KeyboardInterrupt:
    print(
        "\n[!] Scheduler stopped gracefully by user. Local automation loop "
        "terminated."
    )