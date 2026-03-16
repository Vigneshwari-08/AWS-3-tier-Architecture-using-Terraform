# ==============================================================================
# ROOT OUTPUTS
# These are printed after `terraform apply` completes.
# ==============================================================================

output "alb_url" {
  description = "Open this URL in your browser to see the app running"
  value       = "http://${module.alb.alb_dns_name}"
}

output "alb_dns_name" {
  description = "Raw ALB DNS name"
  value       = module.alb.alb_dns_name
}

output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "nat_gateway_ip" {
  description = "NAT Gateway public IP (EC2 instances egress from this IP)"
  value       = module.vpc.nat_gateway_ip
}

output "asg_name" {
  description = "Auto Scaling Group name"
  value       = module.compute.asg_name
}

output "rds_endpoint" {
  description = "RDS endpoint — use this in your app config"
  value       = module.database.rds_endpoint
}

output "db_password_location" {
  description = "Retrieve the DB password with: aws ssm get-parameter --name <path> --with-decryption"
  value       = "aws ssm get-parameter --name ${module.database.db_password_ssm_path} --with-decryption --region ${var.aws_region}"
}

output "summary" {
  description = "Quick summary of deployed resources"
  value = <<-EOT

  ╔══════════════════════════════════════════════════════════╗
  ║          3-Tier AWS Architecture — Deployed!             ║
  ╠══════════════════════════════════════════════════════════╣
  ║  App URL   : http://${module.alb.alb_dns_name}
  ║  VPC ID    : ${module.vpc.vpc_id}
  ║  ASG Name  : ${module.compute.asg_name}
  ║  RDS       : ${module.database.rds_endpoint}
  ╚══════════════════════════════════════════════════════════╝

  EOT
}
