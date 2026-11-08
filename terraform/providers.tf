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