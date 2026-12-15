# TTC Transit Operations Data Lakehouse & Analytics Dashboard

An end-to-end cloud data engineering pipeline and real-time transit analytics dashboard built on **AWS**. The platform ingests live **Toronto Transit Commission (TTC)** vehicle telemetry (GTFS-RT) and scheduled route/stop feeds (GTFS Static), processes them across a **Medallion Lakehouse (Bronze, Silver, Gold)** using serverless compute and `dbt-athena`, and serves live operational metrics via **Amazon Athena** and a **Grafana** dashboard.

🌐 **Live Public Dashboard:** [https://ttc-data-dashboard.duckdns.org](https://ttc-data-dashboard.duckdns.org)

---

## Architecture Overview

![TTC Transit Operations Data Lakehouse & Public Dashboard Architecture](docs/architecture.png)

### Pipeline Flow
1. **Bronze Layer (Raw Ingestion)**
   * **Real-Time Vehicle Telemetry:** An Amazon EventBridge rule (`rate(1 minute)`) triggers `ttc-bronze-vehicles-ingest-lambda` (Python 3.11) to poll TTC GTFS-RT vehicle positions and land raw partitioned payloads in Amazon S3 (`ttc-data-bronze-*`).
   * **Static GTFS Schedules:** A daily EventBridge schedule (`cron(0 6 * * ? *)`) triggers the Static GTFS Step Functions workflow (`ttc-static-gtfs-workflow`), invoking `ttc-bronze-static-gtfs-ingest-lambda` to fetch updated route, trip, stop, and calendar archives into S3 Bronze.
2. **Silver Layer (Cleaned, Deduplicated & Partitioned Parquet)**
   * **Orchestrated Processing:** Hourly (`cron(5 * * * ? *)`) and daily AWS Step Functions state machines (`ttc-vehicles-workflow` and `ttc-static-gtfs-workflow`) invoke containerized Python Lambdas (`ttc-silver-vehicles-lambda` and `ttc-silver-static-gtfs-lambda`) deployed from Amazon ECR.
   * **Catalog & Storage:** Raw feeds are cleaned, deduplicated, schema-enforced, and written to S3 Silver (`ttc-data-silver-*`) as Snappy-compressed Parquet partitioned by `silver_date` / `silver_hour` (`America/Toronto`) and `feed_version`, with partitions registered in the **AWS Glue Data Catalog (`ttc_silver_db`)**[cite: 6].
3. **Gold Layer (Dimensional & Analytical Modeling with dbt)**[cite: 6]
   * Step Functions triggers the containerized `ttc-gold-dbt-lambda` (`dbt-athena`) to build analytical and dimensional models in S3 Gold (`ttc-data-gold-*`) and register them in **`ttc_gold_db`**[cite: 6].
   * High-frequency 1-minute telemetry micro-batches are compacted into consolidated analytical models to mitigate the S3 small-file problem and keep downstream Athena scans fast and cost-efficient[cite: 6, 7, 9].
4. **Serving & Visualization**
   * **Amazon Athena** executes SQL queries directly against `ttc_gold_db` (with a 7-day S3 lifecycle policy automatically expiring temporary files in `athena-staging/`)[cite: 6].
   * **AWS EC2 (`t4g.micro`)** runs Dockerized **Grafana** (bound to `127.0.0.1:3000` with the `grafana-athena-datasource` plugin and anonymous `Viewer` access) behind a **Caddy** reverse proxy (`:80` / `:443`) managing automatic Let's Encrypt TLS certificates for `ttc-data-dashboard.duckdns.org` via Elastic IP `77.114.50.127`[cite: 6, 8].

---

## Dashboard Highlights

The Grafana dashboard (**TTC Transit Operations & Lakehouse Analytics**) provides interactive filtering by **Transit Mode** and **Route**, tracking:
* **Fleet & Schedule KPIs:** Live active vehicle count, average moving speed (km/h), stationary vehicle percentage, and total ingested telemetry pings.
* **Temporal & Route Analytics:** Time-series fleet activity trends and top 10 busiest TTC routes ranked by active vehicles.
* **Geospatial & Service Breakdown:** Live Toronto fleet footprint map and speed-band distribution (`< 15 km/h` slow/stopped, `15–30 km/h` moderate, `30+ km/h` free-flowing).

---

## Tech Stack

| Layer | Technologies |
| :--- | :--- |
| **Cloud & Storage** | AWS S3 (versioned Silver/Gold buckets, public access blocks, lifecycle policies), AWS Glue Data Catalog |
| **Compute & Orchestration** | AWS Lambda (Python 3.11 `.zip` & ECR Docker images), AWS Step Functions, Amazon EventBridge |
| **Transformation & Query** | `dbt Core` (`dbt-athena`), Amazon Athena, Apache Parquet (Snappy), Python (`pandas`, `pyarrow`) |
| **Infrastructure as Code** | Terraform with modular architecture and S3 remote state backend |
| **CI/CD** | GitHub Actions (`deploy.yml`) with path-filtered Docker builds, ECR pushes, Lambda packaging |

---

## Repository Structure

```text
ttc-data-pipeline/
├── .github/workflows/
│   └── deploy.yml                  # CI/CD pipeline: builds Lambda zips/Docker images & runs Terraform
├── dbt_project/                    # dbt-athena models, tests, and profiles for the Gold layer
├── grafana/
│   └── *.json                      # Exported Grafana dashboard JSON backup
├── lambdas/
│   ├── bronze/
│   │   ├── vehicles/               # 1-minute GTFS-RT vehicle position ingestion Lambda
│   │   └── static_gtfs/            # Daily GTFS static schedule ingestion Lambda
│   ├── silver/
│   │   ├── vehicles/               # Containerized hourly Silver vehicle Parquet processor
│   │   └── static_gtfs/            # Containerized Silver static GTFS Parquet processor
│   └── gold/
│       └── vehicle_pings/          # Containerized dbt-athena Lambda runner
├── sandbox/                        # Local exploration and prototyping scripts
└── terraform/
    ├── main.tf                     # Root module wiring & S3 remote backend configuration
    ├── variables.tf                # Input variables
    ├── outputs.tf                  # Infrastructure outputs (buckets, Lambdas, ECR, Grafana URL)
    └── modules/
        ├── storage/                # Bronze, Silver, and Gold S3 buckets + lifecycle rules
        ├── bronze_vehicles_ingest/ # Vehicles ingest Lambda + 1-min EventBridge rule
        ├── bronze_static_gtfs_ingest/ # Static GTFS Lambda + daily EventBridge trigger
        ├── silver_vehicles_ingest/ # ECR repo, Silver vehicles Lambda, Glue table & hourly schedule
        ├── silver_static_gtfs/     # ECR repo, Silver static Lambda, Glue database & catalog tables
        ├── gold_dbt/               # ECR repo, Gold dbt Lambda, IAM policies for Athena/Glue/S3
        ├── orchestration/          # Step Functions state machines & EventBridge IAM roles[
        └── grafana_ec2/            # EC2 t4g.micro, IAM read-only role, security group, Docker + Caddy setup
