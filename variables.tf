# ==============================================================================
# ROOT VARIABLES
# All values can be overridden in terraform.tfvars
# ==============================================================================

variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "ap-south-1" # Mumbai — closest to Bengaluru
}

variable "project_name" {
  description = "Project name — used as prefix for all resources"
  type        = string
  default     = "vk-3tier"
}

variable "environment" {
  description = "Deployment environment (dev / staging / prod)"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

# ------------------------------------------------------------------------------
# NETWORKING
# ------------------------------------------------------------------------------
variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "AZs to deploy into — must match your region"
  type        = list(string)
  default     = ["ap-south-1a", "ap-south-1b"]
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDRs (ALB) — one per AZ"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "Private subnet CIDRs (EC2) — one per AZ"
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]
}

variable "db_subnet_cidrs" {
  description = "Isolated DB subnet CIDRs (RDS) — one per AZ"
  type        = list(string)
  default     = ["10.0.21.0/24", "10.0.22.0/24"]
}

# ------------------------------------------------------------------------------
# COMPUTE
# ------------------------------------------------------------------------------
variable "ami_id" {
  description = <<-EOT
    Amazon Linux 2 AMI ID.
    Find the latest for your region:
    AWS Console → EC2 → Launch Instance → search "Amazon Linux 2"
    Or run: aws ec2 describe-images --owners amazon \
      --filters 'Name=name,Values=amzn2-ami-hvm-2.0.*-x86_64-gp2' \
      --query 'sort_by(Images, &CreationDate)[-1].ImageId' \
      --region ap-south-1
  EOT
  type        = string
  # ap-south-1 Amazon Linux 2 AMI — update this if it's outdated
  default     = "ami-0f58b397bc5c1f2e8"
}

variable "instance_type" {
  description = "EC2 instance type for the application tier"
  type        = string
  default     = "t3.micro" # Free tier eligible
}

variable "asg_desired" {
  description = "Desired EC2 count in ASG"
  type        = number
  default     = 2
}

variable "asg_min" {
  description = "Minimum EC2 count in ASG"
  type        = number
  default     = 1
}

variable "asg_max" {
  description = "Maximum EC2 count in ASG"
  type        = number
  default     = 4
}

# ------------------------------------------------------------------------------
# DATABASE
# ------------------------------------------------------------------------------
variable "db_name" {
  description = "Initial database name"
  type        = string
  default     = "appdb"
}

variable "db_username" {
  description = "RDS master username"
  type        = string
  default     = "admin"
}

variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t3.micro"
}

variable "db_allocated_storage" {
  description = "RDS allocated storage in GB"
  type        = number
  default     = 20
}

variable "multi_az" {
  description = "Enable Multi-AZ for RDS (true = production, false = dev/cost saving)"
  type        = bool
  default     = false
}
