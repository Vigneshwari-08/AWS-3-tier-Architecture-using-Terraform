# AWS 3-Tier Architecture with Terraform Modules

Production-grade, modular Terraform project deploying a complete 3-tier web application architecture on AWS. Built as part of a DevOps portfolio to demonstrate infrastructure-as-code best practices, security-first network design, and high availability patterns.

---

## Architecture

```
                          ┌─────────────────────────────────────┐
                          │              INTERNET                │
                          └──────────────────┬──────────────────┘
                                             │
                          ┌──────────────────▼──────────────────┐
                          │    Application Load Balancer (ALB)   │
                          │    Public Subnets: AZ-a, AZ-b        │
                          │    SG: allows 80/443 from 0.0.0.0/0  │
                          └──────────────────┬──────────────────┘
                                             │ (HTTP only from ALB SG)
                          ┌──────────────────▼──────────────────┐
                          │     EC2 Auto Scaling Group (ASG)     │
                          │     Private Subnets: AZ-a, AZ-b      │
                          │     Min: 1 | Desired: 2 | Max: 4     │
                          │     Scale out: CPU > 70%             │
                          │     Scale in:  CPU < 30%             │
                          └──────────────────┬──────────────────┘
                                             │ (MySQL only from EC2 SG)
                          ┌──────────────────▼──────────────────┐
                          │           RDS MySQL 8.0              │
                          │     DB Subnets: AZ-a, AZ-b           │
                          │     Encrypted | No public access     │
                          │     Password in SSM Parameter Store  │
                          └─────────────────────────────────────┘
```

## Project Structure

```
aws-3tier-terraform/
├── modules/
│   ├── vpc/          # VPC, subnets, IGW, NAT GW, route tables
│   ├── alb/          # Application Load Balancer, Target Group, Listener
│   ├── compute/      # Launch Template, Auto Scaling Group, CloudWatch alarms
│   └── database/     # RDS MySQL, DB Subnet Group, SSM password storage
├── main.tf           # Root module — wires all modules together
├── variables.tf      # All input variable definitions with descriptions
├── outputs.tf        # Useful outputs printed after apply
├── terraform.tfvars  # Your values (edit this before running)
└── README.md
```

## Security Design

| Layer | Security Measure |
|-------|-----------------|
| Network | 3 isolated subnet tiers — public, private, DB |
| ALB SG | Only 80/443 from internet |
| EC2 SG | Only port 80 from ALB security group |
| RDS SG | Only port 3306 from EC2 security group |
| RDS access | No public endpoint, not reachable from internet |
| DB Password | Random 20-char password, stored in SSM Parameter Store (SecureString) |
| EC2 access | No SSH key, no port 22 — access via SSM Session Manager |
| Storage | RDS storage encrypted at rest |
| IAM | EC2 uses instance profile with SSM policy (least-privilege) |

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.5.0
- AWS CLI configured (`aws configure`)
- IAM user/role with permissions for: EC2, VPC, RDS, IAM, SSM, CloudWatch, ELB

## Usage

### 1. Clone the repo

```bash
git clone https://github.com/vigneshwari-k/aws-3tier-terraform.git
cd aws-3tier-terraform
```

### 2. Verify your AMI ID

Get the latest Amazon Linux 2 AMI for your region:

```bash
aws ec2 describe-images \
  --owners amazon \
  --filters 'Name=name,Values=amzn2-ami-hvm-2.0.*-x86_64-gp2' \
  --query 'sort_by(Images, &CreationDate)[-1].ImageId' \
  --region ap-south-1
```

Update `ami_id` in `terraform.tfvars` with the result.

### 3. Deploy

```bash
terraform init
terraform plan
terraform apply
```

### 4. Access the application

After apply completes, Terraform outputs the ALB URL:

```
alb_url = "http://vk-3tier-alb-1234567890.ap-south-1.elb.amazonaws.com"
```

Open it in your browser. Refresh a few times — you'll see different EC2 hostnames as the ALB distributes load.

### 5. Retrieve the DB password

```bash
aws ssm get-parameter \
  --name /vk-3tier/rds/master-password \
  --with-decryption \
  --region ap-south-1
```

### 6. Access EC2 instances (no SSH needed)

```bash
# List running instances
aws ec2 describe-instances \
  --filters "Name=tag:Project,Values=vk-3tier" "Name=instance-state-name,Values=running" \
  --query 'Reservations[].Instances[].[InstanceId,PrivateIpAddress]' \
  --output table

# Shell into an instance via SSM (no bastion, no port 22)
aws ssm start-session --target i-XXXXXXXXXXXXXXXXX
```

### 7. Destroy (to avoid AWS charges)

```bash
terraform destroy
```

## Cost Estimate (ap-south-1, dev config)

| Resource | Cost/month (approx) |
|----------|-------------------|
| 2x EC2 t3.micro | ~$15 |
| NAT Gateway | ~$35 |
| RDS db.t3.micro | ~$15 |
| ALB | ~$18 |
| **Total** | **~$83/month** |

> **Tip:** Run `terraform destroy` when not actively testing. NAT Gateway is the biggest cost driver.

## Modules

### `modules/vpc`
Creates the full network layer: VPC, 6 subnets across 2 AZs (public/private/db), Internet Gateway, NAT Gateway, and route tables. The DB subnets have no internet route at all.

### `modules/alb`
Creates the Application Load Balancer in public subnets. Health checks on `/health`. EC2 instances are registered automatically via the Auto Scaling Group.

### `modules/compute`
Creates a Launch Template (Amazon Linux 2 + nginx via user data) and Auto Scaling Group across private subnets. Scaling policies trigger at 70% CPU (scale out) and 30% CPU (scale in). EC2s use SSM Session Manager — no SSH keys or bastion host needed.

### `modules/database`
Creates an RDS MySQL 8.0 instance in isolated DB subnets. Password is randomly generated and stored in SSM Parameter Store as a SecureString. Enhanced monitoring enabled.

## Author

**Vigneshwari K** — Cloud & DevOps Engineer  
[linkedin.com/in/vigneshwari-k](https://linkedin.com/in/vigneshwari-k)
