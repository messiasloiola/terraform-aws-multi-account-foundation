# ----------------------------------------------------------------------------
# Basic example — single NAT, 2 AZs, Flow Logs off.
# Use this in sandbox or personal-account experiments. Not for production.
# ----------------------------------------------------------------------------

terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "vpc" {
  source = "../.."

  environment        = "sandbox"
  vpc_cidr           = "10.20.0.0/16"
  availability_zones = ["us-east-1a", "us-east-1b"]

  subnet_cidrs = {
    public  = ["10.20.0.0/24",  "10.20.1.0/24"]
    compute = ["10.20.16.0/20", "10.20.32.0/20"]
    data    = ["10.20.96.0/22", "10.20.100.0/22"]
    cache   = ["10.20.110.0/24", "10.20.111.0/24"]
  }

  single_nat_gateway = true
  enable_flow_logs   = false

  tags = {
    Project = "demo"
    Owner   = "messias"
  }
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "compute_subnet_ids" {
  value = module.vpc.compute_subnet_ids
}
