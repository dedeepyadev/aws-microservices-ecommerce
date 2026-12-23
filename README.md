# AWS Cloud-Native E-Commerce Infrastructure (Terraform)

Production-style 2-tier AWS cloud architecture deployed in **ap-south-1 (Mumbai)** using **Terraform** with an **S3 + DynamoDB** remote state backend.

## Architecture Overview
- **Networking (`vpc.tf`)**: Custom VPC (`10.0.0.0/16`), Internet Gateway, 2 Public Subnets, and 2 Private Subnets across two Availability Zones.
- **Security (`security.tf`)**: Layered Security Groups isolating private RDS PostgreSQL (`5432`) strictly to the EC2 App Security Group (`80`/`8000`).
- **Database & Secrets (`database.tf`)**: Private RDS PostgreSQL (`db.t4g.micro`) with auto-generated password encrypted in AWS SSM Parameter Store (`SecureString`).
- **Messaging & Storage (`messaging.tf`)**: Amazon SQS Order Queue + Dead-Letter Queue (DLQ), SNS Notifications Topic, and encrypted S3 Invoice Bucket.
- **Compute & App (`compute.tf`)**: IAM Instance Profile (least-privilege SSM + SQS access) and Amazon Linux 2023 EC2 (`t3.micro`) running a FastAPI storefront.
