# terraform-aws-multi-account-foundation

> Base opinionada de VPC para setups **AWS multi-account**.
> Subnets em 4 tiers × N AZs, NAT em HA, VPC Flow Logs, pronto pra hub-and-spoke.

[![Terraform](https://img.shields.io/badge/Terraform-%E2%89%A51.6-7B42BC?logo=terraform&logoColor=white)](https://www.terraform.io/)
[![AWS Provider](https://img.shields.io/badge/AWS_Provider-%E2%89%A55.0-FF9900?logo=amazon-aws&logoColor=white)](https://registry.terraform.io/providers/hashicorp/aws/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

🇧🇷 **Português** · [🇬🇧 English version below](#english)

---

## Por que esse módulo

A maioria das organizações na AWS acaba rodando uma VPC por conta por ambiente (`dev`, `staging`, `prod`). Provisionar essa base na mão — especialmente com **4 tiers de subnet, NAT em HA e VPC Flow Logs no padrão PCI-DSS** — é repetitivo, propenso a erro e fácil de divergir entre contas.

Esse módulo entrega uma **base opinionada única** que:

- Provisiona uma VPC com **4 tiers lógicos** (`public`, `compute`, `data`, `cache`) replicados em `N` AZs.
- Default em **NAT HA** (1 por AZ) pra produção, com escape pra single-NAT em contas dev/sandbox.
- **VPC Flow Logs** habilitados por default (retenção configurável, destino CloudWatch).
- Exporta outputs limpos pra consumo por módulos downstream (RDS, ElastiCache, Lambda, EKS, ECS, Bastion, RDS Proxy, etc.).

**Não** é um módulo VPC kitchen-sink. Sem Transit Gateway, sem peering, sem VPN, sem NACLs. Compor essas peças separadamente.

## Tiers de subnet — por que quatro?

| Tier | Workload típico | Motivo da separação |
|---|---|---|
| `public` | NAT, ALB internet-facing | Único tier com rota pro IGW |
| `compute` | Lambda, EC2, ECS, EKS | Egress via NAT, sem inbound da internet |
| `data` | RDS, Aurora, RDS Proxy | Security Groups mais apertados, auditoria mais fácil |
| `cache` | ElastiCache, Redis, Valkey | Mesma ideia do `data` mas tipicamente CIDRs menores |

Setups mais simples colapsam `data` + `cache` num único tier `private`. A separação aqui facilita raciocínio sobre Security Groups e simplifica regras de least-privilege.

## Quickstart

```hcl
module "vpc" {
  source  = "messiasloiola/multi-account-foundation/aws"
  version = "~> 0.1"

  environment        = "prod"
  vpc_cidr           = "10.0.0.0/16"
  availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]

  subnet_cidrs = {
    public  = ["10.0.0.0/24",   "10.0.1.0/24",   "10.0.2.0/24"]
    compute = ["10.0.16.0/20",  "10.0.32.0/20",  "10.0.48.0/20"]
    data    = ["10.0.96.0/22",  "10.0.100.0/22", "10.0.104.0/22"]
    cache   = ["10.0.110.0/24", "10.0.111.0/24", "10.0.112.0/24"]
  }

  single_nat_gateway = false  # HA — 1 NAT por AZ
  enable_flow_logs   = true
  flow_logs_retention_days = 365  # PCI-DSS R10 — 12 meses

  tags = {
    Project     = "my-platform"
    Environment = "prod"
    ManagedBy   = "terraform"
  }
}
```

## Versionamento

Semantic Versioning. `0.x` é pré-estável; espere breaking changes entre minors até a `1.0.0`.

## Roadmap

- [ ] VPC Endpoints opcionais (S3 Gateway, SQS Interface, Secrets Manager Interface)
- [ ] Segundo NAT opcional em subnet distinta pra rotação blue/green
- [ ] Suporte IPv6 dual-stack
- [ ] Testes end-to-end com `terratest`

## Disclaimer

Esse módulo é uma destilação sanitizada de padrões que o autor usou em produção em empresas com workloads relevantes pra PCI-DSS. **Não** é cópia de codebase privado nenhum, e é fornecido como está sob licença MIT.

---

<a id="english"></a>

🇬🇧 **English** · [🇧🇷 Versão em português acima](#terraform-aws-multi-account-foundation)

## Why this module

Most AWS organizations end up running one VPC per account per environment (`dev`, `staging`, `prod`). Provisioning that base by hand — especially with **4 subnet tiers, HA NAT and PCI-DSS-style Flow Logs** — is repetitive, error-prone, and easy to drift across accounts.

This module gives you a **single opinionated base** that:

- Provisions a VPC with **4 logical tiers** (`public`, `compute`, `data`, `cache`) replicated across `N` AZs.
- Defaults to **HA NAT** (1 per AZ) for production, with a single-NAT escape hatch for dev/sandbox accounts.
- Enables **VPC Flow Logs** by default (configurable retention, CloudWatch destination).
- Exports clean outputs designed to be consumed by downstream modules (RDS, ElastiCache, Lambda, EKS, ECS, Bastion, RDS Proxy, etc.).

It is **not** a kitchen-sink VPC module. No Transit Gateway, no peering, no VPN, no NACLs. Compose those separately.

## Architecture

```mermaid
flowchart TB
    subgraph "VPC (10.0.0.0/16)"
        subgraph "AZ-a"
            pub_a["public-a"]
            cmp_a["compute-a"]
            dat_a["data-a"]
            cac_a["cache-a"]
        end
        subgraph "AZ-b"
            pub_b["public-b"]
            cmp_b["compute-b"]
            dat_b["data-b"]
            cac_b["cache-b"]
        end
        subgraph "AZ-c"
            pub_c["public-c"]
            cmp_c["compute-c"]
            dat_c["data-c"]
            cac_c["cache-c"]
        end

        igw["Internet Gateway"]
        nat_a["NAT-a"] --> pub_a
        nat_b["NAT-b"] --> pub_b
        nat_c["NAT-c"] --> pub_c

        cmp_a -.egress.-> nat_a
        cmp_b -.egress.-> nat_b
        cmp_c -.egress.-> nat_c

        pub_a --> igw
        pub_b --> igw
        pub_c --> igw
    end

    flow["VPC Flow Logs → CloudWatch"]
```

### Subnet tiers — why four?

| Tier | Typical workload | Reason for separation |
|---|---|---|
| `public` | NAT, Internet-facing ALB | Only tier with route to IGW |
| `compute` | Lambda, EC2, ECS, EKS | Egress through NAT, no inbound from Internet |
| `data` | RDS, Aurora, RDS Proxy | Tighter Security Groups, easier audit |
| `cache` | ElastiCache, Redis, Valkey | Same idea as `data` but typically smaller CIDRs |

Many simpler setups collapse `data` + `cache` into a single `private` tier. We keep them separate because Security Groups become easier to reason about and least-privilege rules are simpler to write.

## Quickstart

```hcl
module "vpc" {
  source  = "messiasloiola/multi-account-foundation/aws"
  version = "~> 0.1"

  environment        = "prod"
  vpc_cidr           = "10.0.0.0/16"
  availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]

  subnet_cidrs = {
    public  = ["10.0.0.0/24",   "10.0.1.0/24",   "10.0.2.0/24"]
    compute = ["10.0.16.0/20",  "10.0.32.0/20",  "10.0.48.0/20"]
    data    = ["10.0.96.0/22",  "10.0.100.0/22", "10.0.104.0/22"]
    cache   = ["10.0.110.0/24", "10.0.111.0/24", "10.0.112.0/24"]
  }

  single_nat_gateway = false  # HA — 1 NAT per AZ
  enable_flow_logs   = true
  flow_logs_retention_days = 365  # PCI-DSS R10 — 12 months

  tags = {
    Project     = "my-platform"
    Environment = "prod"
    ManagedBy   = "terraform"
  }
}
```

## Examples

- [`examples/basic`](examples/basic) — single-NAT, 2 AZs, Flow Logs off. Cheapest possible setup for sandbox/dev.
- [`examples/production-ha`](examples/production-ha) — HA NAT, 3 AZs, Flow Logs 365d retention. PCI-DSS-friendly.

## Inputs

> Generated by [terraform-docs](https://terraform-docs.io). Run `terraform-docs markdown table --output-file README.md --output-mode inject .` to refresh.

<!-- BEGIN_TF_DOCS -->
| Name | Description | Type | Default | Required |
|---|---|---|---|---|
| `environment` | Environment name (e.g. `dev`, `staging`, `prod`). Used in tags and resource names. | `string` | n/a | yes |
| `vpc_cidr` | CIDR block for the VPC. | `string` | n/a | yes |
| `availability_zones` | AZ names. Defines the multiplicity of subnets per tier. | `list(string)` | n/a | yes |
| `subnet_cidrs` | Map of tier → list of CIDRs, one per AZ. Tiers expected: `public`, `compute`, `data`, `cache`. | `map(list(string))` | n/a | yes |
| `single_nat_gateway` | When `true`, provisions a single NAT (cheap dev mode). When `false`, one NAT per AZ (HA). | `bool` | `false` | no |
| `enable_flow_logs` | Enable VPC Flow Logs to CloudWatch. | `bool` | `true` | no |
| `flow_logs_retention_days` | CloudWatch Logs retention for Flow Logs. | `number` | `90` | no |
| `tags` | Tags applied to every resource. | `map(string)` | `{}` | no |
<!-- END_TF_DOCS -->

## Outputs

| Name | Description |
|---|---|
| `vpc_id` | The VPC ID. |
| `vpc_cidr` | The VPC CIDR block. |
| `public_subnet_ids` | Ordered list of public subnet IDs, one per AZ. |
| `compute_subnet_ids` | Ordered list of compute subnet IDs, one per AZ. |
| `data_subnet_ids` | Ordered list of data subnet IDs, one per AZ. |
| `cache_subnet_ids` | Ordered list of cache subnet IDs, one per AZ. |
| `nat_gateway_ids` | NAT Gateway IDs. |
| `nat_eip_public_ips` | Elastic IPs in front of the NATs (useful for partner allow-listing). |
| `internet_gateway_id` | Internet Gateway ID. |

## Requirements

| Tool | Version |
|---|---|
| Terraform | `>= 1.6` |
| AWS Provider | `>= 5.0` |

## Versioning

Semantic Versioning. `0.x` is considered pre-stable; expect breaking changes between minors until `1.0.0`.

## Roadmap

- [ ] Optional VPC Endpoints (S3 Gateway, SQS Interface, Secrets Manager Interface)
- [ ] Optional second NAT in different subnet for blue/green NAT rotation
- [ ] IPv6 dual-stack support
- [ ] `terratest` end-to-end tests

## License

MIT — see [LICENSE](LICENSE).

## Disclaimer

This module is a sanitized distillation of patterns the author has used in production at companies running PCI-DSS-relevant workloads. It is **not** a copy of any private codebase, and it is provided as-is under the MIT license.
