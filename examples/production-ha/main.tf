# ----------------------------------------------------------------------------
# Production HA example — 3 NAT Gateways (1 per AZ), 3 AZs, Flow Logs 365d.
# This is the configuration to start from for a real production account.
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

  environment        = "prod"
  vpc_cidr           = "10.0.0.0/16"
  availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]

  subnet_cidrs = {
    public  = ["10.0.0.0/24",   "10.0.1.0/24",   "10.0.2.0/24"]
    compute = ["10.0.16.0/20",  "10.0.32.0/20",  "10.0.48.0/20"]
    data    = ["10.0.96.0/22",  "10.0.100.0/22", "10.0.104.0/22"]
    cache   = ["10.0.110.0/24", "10.0.111.0/24", "10.0.112.0/24"]
  }

  single_nat_gateway       = false
  enable_flow_logs         = true
  flow_logs_retention_days = 365 # PCI-DSS R10 — 12 months online retention

  tags = {
    Project     = "my-platform"
    Environment = "prod"
    Compliance  = "pci-dss-l4"
    ManagedBy   = "terraform"
  }
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

# Useful when partners need to allow-list outbound traffic from this VPC.
output "nat_eip_public_ips" {
  value = module.vpc.nat_eip_public_ips
}
