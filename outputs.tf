output "vpc_id" {
  description = "The VPC ID."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "The VPC CIDR block."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "Ordered list of public subnet IDs, one per AZ."
  value       = aws_subnet.public[*].id
}

output "compute_subnet_ids" {
  description = "Ordered list of compute subnet IDs, one per AZ."
  value       = aws_subnet.compute[*].id
}

output "data_subnet_ids" {
  description = "Ordered list of data subnet IDs, one per AZ."
  value       = aws_subnet.data[*].id
}

output "cache_subnet_ids" {
  description = "Ordered list of cache subnet IDs, one per AZ."
  value       = aws_subnet.cache[*].id
}

output "nat_gateway_ids" {
  description = "NAT Gateway IDs (1 or N depending on `single_nat_gateway`)."
  value       = aws_nat_gateway.this[*].id
}

output "nat_eip_public_ips" {
  description = "Public Elastic IPs in front of the NATs — useful for partner allow-listing."
  value       = aws_eip.nat[*].public_ip
}

output "internet_gateway_id" {
  description = "Internet Gateway ID."
  value       = aws_internet_gateway.this.id
}

output "flow_logs_log_group_name" {
  description = "CloudWatch Log Group name where VPC Flow Logs are published (null when disabled)."
  value       = var.enable_flow_logs ? aws_cloudwatch_log_group.flow_logs[0].name : null
}
