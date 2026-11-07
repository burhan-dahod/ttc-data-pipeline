from datetime import datetime
from google.transit import gtfs_realtime_pb2
import folium
import requests

# Official TTC GTFS-RT Vehicle Positions endpoint
TTC_VEHICLE_POSITIONS_URL = "https://bustime.ttc.ca/gtfsrt/vehicles"


def generate_vehicle_map():
  print("Fetching live TTC feed for mapping...")
  response = requests.get(TTC_VEHICLE_POSITIONS_URL, timeout=15)
  response.raise_for_status()

  feed = gtfs_realtime_pb2.FeedMessage()
  feed.ParseFromString(response.content)

  # Create a base map centered on downtown Toronto (Yonge & Queen area roughly)
  # Default zoom level 12 gives a great view of the entire city network
  toronto_map = folium.Map(location=[43.6532, -79.3832], zoom_start=12)

  vehicle_count = 0

  for entity in feed.entity:
    if entity.vehicle.HasField("position") and entity.vehicle.HasField("trip"):
      lat = entity.vehicle.position.latitude
      lon = entity.vehicle.position.longitude
      route_id = entity.vehicle.trip.route_id
      vehicle_id = (
          entity.vehicle.vehicle.id
          if entity.vehicle.HasField("vehicle")
          else "Unknown"
      )
      
      if not route_id.startswith("5"):
          continue

      # Format a nice popup label for when you click a marker
      popup_text = f"""
            <b>Route:</b> {route_id}<br>
            <b>Vehicle ID:</b> {vehicle_id}<br>
            <b>Speed:</b> {entity.vehicle.position.speed} m/s<br>
            <b>Lat/Lon:</b> {lat:.5f}, {lon:.5f}
            """

      # Add a custom marker for each vehicle to the map
      folium.CircleMarker(
          location=[lat, lon],
          radius=5,
          popup=folium.Popup(popup_text, max_width=250),
          color="crimson",
          fill=True,
          fill_color="crimson",
          fill_opacity=0.7,
      ).add_to(toronto_map)

      vehicle_count += 1

  # Save the rendered map to an HTML file
  output_file = "ttc_live_map.html"
  toronto_map.save(output_file)
  print(
      f"Successfully plotted {vehicle_count} active vehicles to '{output_file}'!"
  )
  print(
      "Open this file in your web browser to visually explore the live transit"
      " grid."
  )


if __name__ == "__main__":
  generate_vehicle_map()