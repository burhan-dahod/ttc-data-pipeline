terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket         = "ttc-data-bronze-951928130946-us-east-2-an"
    key            = "terraform/state/bronze_pipeline.tfstate"
    region         = "us-east-2"
  }
}

provider "aws" {
  region = "us-east-2"
}

# Call Storage Module
module "storage" {
  source             = "./modules/storage"
  bronze_bucket_name = var.bronze_bucket_name
  silver_bucket_name = var.silver_bucket_name
  gold_bucket_name   = var.gold_bucket_name
}

# Call bronze vehicles Ingestion Module
module "bronze_vehicles_ingest" {
  source             = "./modules/bronze_vehicles_ingest"
  bronze_bucket_name = module.storage.bronze_bucket_name
  lambda_role_arn    = var.lambda_role_arn
}

# Call bronze vehicles Ingestion Module
module "bronze_static_gtfs_ingest" {
  source               = "./modules/bronze_static_gtfs_ingest"
  bronze_bucket_name   = module.storage.bronze_bucket_name
  lambda_role_arn      = var.lambda_role_arn
  state_machine_arn    = module.orchestration.static_gtfs_state_machine_arn
  eventbridge_role_arn = module.orchestration.eventbridge_start_sfn_role_arn
}

# Call silver_static_gtfs Module
module "silver_static_gtfs" {
  source                    = "./modules/silver_static_gtfs"
  glue_silver_database_name = var.glue_silver_database_name
  bronze_bucket_arn         = module.storage.bronze_bucket_arn
  silver_bucket_arn         = module.storage.silver_bucket_arn
  silver_bucket_name        = module.storage.silver_bucket_name
  bronze_bucket_name        = module.storage.bronze_bucket_name
  image_tag                 = var.silver_static_image_tag
}

module "silver_vehicles_ingest" {
  source                    = "./modules/silver_vehicles_ingest"
  bronze_bucket_name        = module.storage.bronze_bucket_name
  bronze_bucket_arn         = module.storage.bronze_bucket_arn
  silver_bucket_name        = module.storage.silver_bucket_name
  silver_bucket_arn         = module.storage.silver_bucket_arn
  glue_silver_database_name = var.glue_silver_database_name
  aws_region                = var.aws_region
  image_tag                 = var.silver_vehicles_image_tag
  state_machine_arn         = module.orchestration.silver_vehicles_state_machine_arn
  eventbridge_role_arn      = module.orchestration.eventbridge_start_sfn_role_arn
  depends_on                = [module.silver_static_gtfs]
}

module "gold_dbt" {
  source                    = "./modules/gold_dbt"
  silver_bucket_arn         = module.storage.silver_bucket_arn
  gold_bucket_name          = module.storage.gold_bucket_name
  gold_bucket_arn           = module.storage.gold_bucket_arn
  glue_silver_database_name = var.glue_silver_database_name
  glue_gold_database_name   = var.glue_gold_database_name
  aws_region                = var.aws_region
  image_tag                 = var.gold_image_tag
  depends_on                = [module.silver_static_gtfs, module.silver_vehicles_ingest]
}

module "orchestration" {
  source                       = "./modules/orchestration"
  aws_region                   = var.aws_region
  bronze_static_lambda_arn     = module.bronze_static_gtfs_ingest.lambda_function_arn
  silver_static_lambda_arn     = module.silver_static_gtfs.silver_lambda_arn
  silver_vehicles_lambda_arn   = module.silver_vehicles_ingest.lambda_function_arn
  gold_dbt_lambda_arn          = module.gold_dbt.lambda_function_arn
}

module "grafana_ec2" {
  source                    = "./modules/grafana_ec2"
  aws_region                = var.aws_region
  gold_bucket_name          = module.storage.gold_bucket_name
  gold_bucket_arn           = module.storage.gold_bucket_arn
  glue_gold_database_name   = var.glue_gold_database_name
  glue_silver_database_name = var.glue_silver_database_name
  allowed_ssh_cidr          = var.allowed_ssh_cidr
}