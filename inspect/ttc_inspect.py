from google.transit import gtfs_realtime_pb2
import requests
from datetime import datetime

# Official TTC GTFS-RT Vehicle Positions endpoint
TTC_VEHICLE_POSITIONS_URL = "https://bustime.ttc.ca/gtfsrt/vehicles"


def inspect_feed():
  print("Fetching live binary data from TTC GTFS-RT feed...")
  response = requests.get(TTC_VEHICLE_POSITIONS_URL, timeout=15)
  response.raise_for_status()

  # Parse the binary response using GTFS-Realtime protocol buffer bindings
  feed = gtfs_realtime_pb2.FeedMessage()
  feed.ParseFromString(response.content)

  entities = feed.entity
  print(f"\nSuccessfully decoded feed!")
  print(f"Total active vehicle entities found: {len(entities)}")

  if len(entities) > 0:
    print("\n--- Sample Single Vehicle Record ---")
    sample = entities[0]
    print(f"Vehicle ID: {sample.vehicle.vehicle.id}")
    print(f"Route ID: {sample.vehicle.trip.route_id}")
    print(f"Latitude: {sample.vehicle.position.latitude}")
    print(f"Longitude: {sample.vehicle.position.longitude}")
    print(f"Timestamp: {datetime.fromtimestamp(sample.vehicle.timestamp)}")

    # Print full text representation of the first entity object
    print("\n--- Full Entity Structure ---")
    # print(str(sample))


if __name__ == "__main__":
  inspect_feed()