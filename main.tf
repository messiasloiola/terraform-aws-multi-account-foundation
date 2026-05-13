locals {
  az_count = length(var.availability_zones)

  # Resolve actual number of NAT Gateways based on the single_nat_gateway switch.
  nat_count = var.single_nat_gateway ? 1 : local.az_count

  # Base tags applied everywhere.
  base_tags = merge(
    {
      Environment = var.environment
      ManagedBy   = "terraform"
      Module      = "messiasloiola/multi-account-foundation/aws"
    },
    var.tags,
  )
}

# -----------------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------------

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.base_tags, {
    Name = "${var.environment}-vpc"
  })
}

# -----------------------------------------------------------------------------
# Default Security Group lockdown
#
# AWS auto-creates a default Security Group inside every VPC. Left alone, it
# allows all intra-VPC traffic. We explicitly take ownership and remove every
# ingress/egress rule, forcing callers to attach their own SGs to workloads.
# -----------------------------------------------------------------------------

resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(local.base_tags, {
    Name = "${var.environment}-default-locked"
  })
}

# -----------------------------------------------------------------------------
# Internet Gateway
# -----------------------------------------------------------------------------

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(local.base_tags, {
    Name = "${var.environment}-igw"
  })
}

# -----------------------------------------------------------------------------
# Subnets (4 tiers × N AZs)
# -----------------------------------------------------------------------------

resource "aws_subnet" "public" {
  count = local.az_count

  vpc_id                  = aws_vpc.this.id
  cidr_block              = var.subnet_cidrs["public"][count.index]
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = false # ALB/NAT will get EIPs explicitly

  tags = merge(local.base_tags, {
    Name = "${var.environment}-public-${var.availability_zones[count.index]}"
    Tier = "public"
  })
}

resource "aws_subnet" "compute" {
  count = local.az_count

  vpc_id            = aws_vpc.this.id
  cidr_block        = var.subnet_cidrs["compute"][count.index]
  availability_zone = var.availability_zones[count.index]

  tags = merge(local.base_tags, {
    Name = "${var.environment}-compute-${var.availability_zones[count.index]}"
    Tier = "compute"
  })
}

resource "aws_subnet" "data" {
  count = local.az_count

  vpc_id            = aws_vpc.this.id
  cidr_block        = var.subnet_cidrs["data"][count.index]
  availability_zone = var.availability_zones[count.index]

  tags = merge(local.base_tags, {
    Name = "${var.environment}-data-${var.availability_zones[count.index]}"
    Tier = "data"
  })
}

resource "aws_subnet" "cache" {
  count = local.az_count

  vpc_id            = aws_vpc.this.id
  cidr_block        = var.subnet_cidrs["cache"][count.index]
  availability_zone = var.availability_zones[count.index]

  tags = merge(local.base_tags, {
    Name = "${var.environment}-cache-${var.availability_zones[count.index]}"
    Tier = "cache"
  })
}

# -----------------------------------------------------------------------------
# NAT Gateways
#
# `single_nat_gateway = true`  → 1 NAT in public-AZ1, used by all private subnets.
# `single_nat_gateway = false` → 1 NAT per AZ (HA), each private subnet egresses
# through its own-AZ NAT.
# -----------------------------------------------------------------------------

resource "aws_eip" "nat" {
  count = local.nat_count

  domain = "vpc"

  tags = merge(local.base_tags, {
    Name = "${var.environment}-nat-eip-${count.index + 1}"
  })

  depends_on = [aws_internet_gateway.this]
}

resource "aws_nat_gateway" "this" {
  count = local.nat_count

  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id

  tags = merge(local.base_tags, {
    Name = "${var.environment}-nat-${count.index + 1}"
  })

  depends_on = [aws_internet_gateway.this]
}

# -----------------------------------------------------------------------------
# Route tables
# -----------------------------------------------------------------------------

# Public route table — single one, shared across all public subnets.
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = merge(local.base_tags, {
    Name = "${var.environment}-public-rt"
    Tier = "public"
  })
}

resource "aws_route_table_association" "public" {
  count = local.az_count

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Private route tables — one per AZ. Each one routes 0.0.0.0/0 to either
# the AZ-local NAT (HA mode) or to the shared NAT (single-NAT mode).
resource "aws_route_table" "private" {
  count = local.az_count

  vpc_id = aws_vpc.this.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.this[var.single_nat_gateway ? 0 : count.index].id
  }

  tags = merge(local.base_tags, {
    Name = "${var.environment}-private-rt-${var.availability_zones[count.index]}"
  })
}

resource "aws_route_table_association" "compute" {
  count = local.az_count

  subnet_id      = aws_subnet.compute[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

resource "aws_route_table_association" "data" {
  count = local.az_count

  subnet_id      = aws_subnet.data[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

resource "aws_route_table_association" "cache" {
  count = local.az_count

  subnet_id      = aws_subnet.cache[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

# -----------------------------------------------------------------------------
# VPC Flow Logs — CloudWatch destination
#
# PCI-DSS R10 calls for at least 1 year of retention. The default here is 90
# days; bump `flow_logs_retention_days` to 365 in production.
#
# Logs are encrypted at rest with a dedicated KMS CMK (auto-rotated annually).
# -----------------------------------------------------------------------------

data "aws_caller_identity" "current" {
  count = var.enable_flow_logs ? 1 : 0
}

data "aws_region" "current" {
  count = var.enable_flow_logs ? 1 : 0
}

resource "aws_kms_key" "flow_logs" {
  count = var.enable_flow_logs ? 1 : 0

  description             = "CMK for VPC Flow Logs (${var.environment})"
  enable_key_rotation     = true
  deletion_window_in_days = 7

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "EnableIAMUserPermissions"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current[0].account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "AllowCloudWatchLogs"
        Effect = "Allow"
        Principal = {
          Service = "logs.${data.aws_region.current[0].name}.amazonaws.com"
        }
        Action = [
          "kms:Encrypt*",
          "kms:Decrypt*",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:Describe*",
        ]
        Resource = "*"
        Condition = {
          ArnLike = {
            "kms:EncryptionContext:aws:logs:arn" = "arn:aws:logs:${data.aws_region.current[0].name}:${data.aws_caller_identity.current[0].account_id}:log-group:/aws/vpc/${var.environment}/flow-logs"
          }
        }
      },
    ]
  })

  tags = merge(local.base_tags, {
    Name = "${var.environment}-vpc-flow-logs-cmk"
  })
}

resource "aws_kms_alias" "flow_logs" {
  count = var.enable_flow_logs ? 1 : 0

  name          = "alias/${var.environment}-vpc-flow-logs"
  target_key_id = aws_kms_key.flow_logs[0].key_id
}

resource "aws_cloudwatch_log_group" "flow_logs" {
  count = var.enable_flow_logs ? 1 : 0

  name              = "/aws/vpc/${var.environment}/flow-logs"
  retention_in_days = var.flow_logs_retention_days
  kms_key_id        = aws_kms_key.flow_logs[0].arn

  tags = local.base_tags
}

data "aws_iam_policy_document" "flow_logs_assume" {
  count = var.enable_flow_logs ? 1 : 0

  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "flow_logs_publish" {
  count = var.enable_flow_logs ? 1 : 0

  statement {
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogGroups",
      "logs:DescribeLogStreams",
    ]
    resources = ["${aws_cloudwatch_log_group.flow_logs[0].arn}:*"]
  }
}

resource "aws_iam_role" "flow_logs" {
  count = var.enable_flow_logs ? 1 : 0

  name               = "${var.environment}-vpc-flow-logs"
  assume_role_policy = data.aws_iam_policy_document.flow_logs_assume[0].json

  tags = local.base_tags
}

resource "aws_iam_role_policy" "flow_logs" {
  count = var.enable_flow_logs ? 1 : 0

  name   = "publish"
  role   = aws_iam_role.flow_logs[0].id
  policy = data.aws_iam_policy_document.flow_logs_publish[0].json
}

resource "aws_flow_log" "this" {
  count = var.enable_flow_logs ? 1 : 0

  vpc_id          = aws_vpc.this.id
  log_destination = aws_cloudwatch_log_group.flow_logs[0].arn
  iam_role_arn    = aws_iam_role.flow_logs[0].arn
  traffic_type    = "ALL"

  tags = merge(local.base_tags, {
    Name = "${var.environment}-vpc-flow-logs"
  })
}
