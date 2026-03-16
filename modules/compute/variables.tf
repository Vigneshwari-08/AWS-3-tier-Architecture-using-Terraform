variable "project_name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "alb_security_group_id" {
  description = "ALB SG ID — EC2 only accepts HTTP from this SG"
  type        = string
}

variable "target_group_arn" {
  description = "ALB Target Group ARN to register ASG instances into"
  type        = string
}

variable "ami_id" {
  description = "Amazon Linux 2 AMI ID (region-specific)"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

variable "asg_desired" {
  description = "Desired number of EC2 instances"
  type        = number
  default     = 2
}

variable "asg_min" {
  description = "Minimum number of EC2 instances"
  type        = number
  default     = 1
}

variable "asg_max" {
  description = "Maximum number of EC2 instances"
  type        = number
  default     = 4
}

variable "common_tags" {
  type    = map(string)
  default = {}
}
