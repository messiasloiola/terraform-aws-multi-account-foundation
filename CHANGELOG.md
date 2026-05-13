# Changelog

All notable changes to this project will be documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] — 2026-05-13

### Added
- Initial release: VPC, 4-tier subnets (`public`, `compute`, `data`, `cache`) × N AZs, HA or single NAT, VPC Flow Logs to CloudWatch.
- Default Security Group locked down (explicit `aws_default_security_group` with no ingress/egress rules).
- Flow Logs CloudWatch Log Group encrypted with a dedicated KMS CMK (key rotation enabled, key policy scoped via `kms:EncryptionContext`).
- Examples: `basic` (single NAT, 2 AZs, no flow logs) and `production-ha` (3 NATs, 3 AZs, 365-day flow logs).
- CI: `terraform fmt`, `terraform validate`, `tflint`, `tfsec`, `checkov` on every PR.
