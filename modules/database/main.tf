# ==============================================================================
# MODULE: DATABASE (RDS MySQL)
# Creates:
#   - Security Group: RDS only accepts MySQL (3306) from EC2 SG
#   - DB Subnet Group (RDS must span 2+ AZs)
#   - RDS MySQL instance (Multi-AZ for HA)
#   - Random password (stored in AWS SSM Parameter Store)
# ==============================================================================

# ------------------------------------------------------------------------------
# RANDOM PASSWORD for RDS
# Never hardcode DB passwords. This generates a secure random password
# and stores it in SSM Parameter Store as a SecureString (encrypted).
# ------------------------------------------------------------------------------
resource "random_password" "db" {
  length           = 20
  special          = true
  override_special = "!#$%^&*()-_=+[]{}|"
}

resource "aws_ssm_parameter" "db_password" {
  name        = "/${var.project_name}/rds/master-password"
  description = "RDS master password for ${var.project_name}"
  type        = "SecureString"
  value       = random_password.db.result

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-rds-password"
  })
}

# ------------------------------------------------------------------------------
# SECURITY GROUP: RDS
# Only allows MySQL port (3306) from the EC2 security group.
# The database is never directly reachable from the internet or the ALB.
# ------------------------------------------------------------------------------
resource "aws_security_group" "rds" {
  name        = "${var.project_name}-rds-sg"
  description = "Security group for RDS — only allows MySQL from EC2 SG"
  vpc_id      = var.vpc_id

  ingress {
    description     = "MySQL from EC2 instances only"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [var.ec2_security_group_id]
  }

  # No egress needed for RDS — it never initiates connections outbound

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-rds-sg"
  })
}

# ------------------------------------------------------------------------------
# DB SUBNET GROUP
# RDS requires a subnet group that spans at least 2 AZs for Multi-AZ support.
# We use the isolated DB subnets (no internet access).
# ------------------------------------------------------------------------------
resource "aws_db_subnet_group" "main" {
  name        = "${var.project_name}-db-subnet-group"
  description = "DB subnet group for ${var.project_name} — isolated subnets across AZs"
  subnet_ids  = var.database_subnet_ids

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-db-subnet-group"
  })
}

# ------------------------------------------------------------------------------
# RDS MYSQL INSTANCE
# - db.t3.micro: free tier eligible, good for demo/portfolio
# - Multi-AZ: AWS manages a standby in a second AZ for failover
# - Storage encrypted: always enable this — it's free
# - Deletion protection: off for demo (set to true in production)
# - Skip final snapshot: off for production, on here for easy teardown
# ------------------------------------------------------------------------------
resource "aws_db_instance" "main" {
  identifier = "${var.project_name}-mysql"

  # Engine
  engine         = "mysql"
  engine_version = "8.0"
  port           = 3306

  # Size
  instance_class        = var.db_instance_class
  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = 50 # Enables storage autoscaling up to 50GB
  storage_type          = "gp2"
  storage_encrypted     = true

  # Credentials
  db_name  = var.db_name
  username = var.db_username
  password = random_password.db.result

  # Network
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false # Never expose RDS to the internet

  # High Availability
  multi_az = var.multi_az

  # Backups
  backup_retention_period = 7       # Keep 7 days of automated backups
  backup_window           = "03:00-04:00"
  maintenance_window      = "Mon:04:00-Mon:05:00"

  # Monitoring
  monitoring_interval = 60 # Enhanced monitoring every 60 seconds
  monitoring_role_arn = aws_iam_role.rds_monitoring.arn

  # Teardown safety
  deletion_protection       = false # Set true in production
  skip_final_snapshot       = true  # Set false in production
  delete_automated_backups  = true

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-mysql"
  })
}

# ------------------------------------------------------------------------------
# IAM ROLE: RDS Enhanced Monitoring
# Allows RDS to publish OS-level metrics to CloudWatch.
# ------------------------------------------------------------------------------
resource "aws_iam_role" "rds_monitoring" {
  name = "${var.project_name}-rds-monitoring-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "monitoring.rds.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = var.common_tags
}

resource "aws_iam_role_policy_attachment" "rds_monitoring" {
  role       = aws_iam_role.rds_monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}
