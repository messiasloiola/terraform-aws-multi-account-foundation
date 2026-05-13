variable "environment" {
  description = "Environment name (e.g. dev, staging, prod). Used in tags and resource names."
  type        = string

  validation {
    condition     = length(var.environment) > 0 && length(var.environment) <= 32
    error_message = "environment must be 1–32 characters."
  }
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr))
    error_message = "vpc_cidr must be a valid IPv4 CIDR (e.g. 10.0.0.0/16)."
  }
}

variable "availability_zones" {
  description = "AZ names (e.g. [\"us-east-1a\", \"us-east-1b\", \"us-east-1c\"]). Defines the multiplicity of subnets per tier."
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) >= 2 && length(var.availability_zones) <= 6
    error_message = "Provide between 2 and 6 AZs."
  }
}

variable "subnet_cidrs" {
  description = <<-EOT
    Map of tier name → list of CIDR blocks, one CIDR per AZ (same order as `availability_zones`).
    Expected tier keys: `public`, `compute`, `data`, `cache`.
  EOT
  type        = map(list(string))

  validation {
    condition = alltrue([
      for tier in ["public", "compute", "data", "cache"] :
      contains(keys(var.subnet_cidrs), tier)
    ])
    error_message = "subnet_cidrs must contain keys: public, compute, data, cache."
  }
}

variable "single_nat_gateway" {
  description = "When true, creates a single shared NAT Gateway (cheap dev mode). When false, creates one NAT per AZ (HA)."
  type        = bool
  default     = false
}

variable "enable_flow_logs" {
  description = "Enable VPC Flow Logs to CloudWatch."
  type        = bool
  default     = true
}

variable "flow_logs_retention_days" {
  description = "CloudWatch Logs retention for VPC Flow Logs (days)."
  type        = number
  default     = 90

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653], var.flow_logs_retention_days)
    error_message = "flow_logs_retention_days must be one of the values accepted by CloudWatch Logs."
  }
}

variable "tags" {
  description = "Tags applied to every resource created by this module."
  type        = map(string)
  default     = {}
}
