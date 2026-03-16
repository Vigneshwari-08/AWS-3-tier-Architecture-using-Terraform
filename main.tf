# ==============================================================================
# ROOT MODULE: aws-3tier-terraform
#
# Architecture:
#   Internet
#      ↓
#   [ALB] ← public subnets (2 AZs)
#      ↓
#   [EC2 Auto Scaling Group] ← private subnets (2 AZs)
#      ↓
#   [RDS MySQL] ← isolated DB subnets (2 AZs, no internet)
#
# All inter-tier access is controlled via Security Groups.
# No hardcoded credentials anywhere — passwords live in SSM Parameter Store.
# ==============================================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }

  # ---------------------------------------------------------------------------
  # REMOTE STATE (optional but recommended)
  # Uncomment and fill in your bucket name to store state in S3.
  # Run `terraform init` again after uncommenting.
  # ---------------------------------------------------------------------------
  # backend "s3" {
  #   bucket         = "YOUR-BUCKET-NAME-tfstate"
  #   key            = "aws-3tier/terraform.tfstate"
  #   region         = "ap-south-1"
  #   encrypt        = true
  #   dynamodb_table = "terraform-state-lock"
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}

# ==============================================================================
# LOCALS
# ==============================================================================
locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
    Owner       = "Vigneshwari K"
    Repository  = "github.com/vigneshwari-k/aws-3tier-terraform"
  }
}

# ==============================================================================
# MODULE: VPC
# ==============================================================================
module "vpc" {
  source = "./modules/vpc"

  project_name         = var.project_name
  vpc_cidr             = var.vpc_cidr
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  db_subnet_cidrs      = var.db_subnet_cidrs
  availability_zones   = var.availability_zones
  common_tags          = local.common_tags
}

# ==============================================================================
# MODULE: ALB
# ==============================================================================
module "alb" {
  source = "./modules/alb"

  project_name      = var.project_name
  vpc_id            = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
  common_tags       = local.common_tags
}

# ==============================================================================
# MODULE: COMPUTE (EC2 Auto Scaling Group)
# ==============================================================================
module "compute" {
  source = "./modules/compute"

  project_name          = var.project_name
  vpc_id                = module.vpc.vpc_id
  private_subnet_ids    = module.vpc.private_subnet_ids
  alb_security_group_id = module.alb.alb_security_group_id
  target_group_arn      = module.alb.target_group_arn
  ami_id                = var.ami_id
  instance_type         = var.instance_type
  asg_desired           = var.asg_desired
  asg_min               = var.asg_min
  asg_max               = var.asg_max
  common_tags           = local.common_tags
}

# ==============================================================================
# MODULE: DATABASE (RDS MySQL)
# ==============================================================================
module "database" {
  source = "./modules/database"

  project_name          = var.project_name
  vpc_id                = module.vpc.vpc_id
  database_subnet_ids   = module.vpc.database_subnet_ids
  ec2_security_group_id = module.compute.ec2_security_group_id
  db_name               = var.db_name
  db_username           = var.db_username
  db_instance_class     = var.db_instance_class
  db_allocated_storage  = var.db_allocated_storage
  multi_az              = var.multi_az
  common_tags           = local.common_tags
}
