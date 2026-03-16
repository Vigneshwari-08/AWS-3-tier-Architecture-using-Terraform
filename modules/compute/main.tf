# ==============================================================================
# MODULE: COMPUTE
# Creates:
#   - Security Group: EC2 instances — only accepts traffic FROM the ALB SG
#   - IAM Role + Instance Profile (SSM access — no bastion host needed)
#   - Launch Template (Amazon Linux 2, user data installs + starts nginx)
#   - Auto Scaling Group across private subnets
#   - Scaling Policies: scale out at 70% CPU, scale in at 30% CPU
# ==============================================================================

# ------------------------------------------------------------------------------
# SECURITY GROUP: EC2 instances
# Key rule: HTTP (80) is ONLY allowed from the ALB security group.
# This means nobody can hit EC2 directly — all traffic must go through the ALB.
# SSH is intentionally NOT opened; use SSM Session Manager instead.
# ------------------------------------------------------------------------------
resource "aws_security_group" "ec2" {
  name        = "${var.project_name}-ec2-sg"
  description = "Security group for EC2 instances — only allows traffic from ALB"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Allow HTTP only from ALB security group"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [var.alb_security_group_id]
  }

  egress {
    description = "Allow all outbound (needed for yum updates via NAT)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-ec2-sg"
  })
}

# ------------------------------------------------------------------------------
# IAM ROLE: EC2 → SSM
# Attaches the AWS-managed SSM policy so you can shell into EC2s
# using Session Manager without opening port 22 or managing SSH keys.
# This is the modern, secure way to access private EC2 instances.
# ------------------------------------------------------------------------------
resource "aws_iam_role" "ec2_ssm" {
  name = "${var.project_name}-ec2-ssm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-ec2-ssm-role"
  })
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2_ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ec2_ssm" {
  name = "${var.project_name}-ec2-instance-profile"
  role = aws_iam_role.ec2_ssm.name
}

# ------------------------------------------------------------------------------
# LAUNCH TEMPLATE
# Defines what each EC2 instance looks like when the ASG spins one up.
# User data script:
#   1. Updates the OS
#   2. Installs nginx
#   3. Writes a simple HTML page (shows hostname so you can see load balancing)
#   4. Starts and enables nginx
# ------------------------------------------------------------------------------
resource "aws_launch_template" "app" {
  name_prefix   = "${var.project_name}-lt-"
  image_id      = var.ami_id
  instance_type = var.instance_type

  iam_instance_profile {
    name = aws_iam_instance_profile.ec2_ssm.name
  }

  network_interfaces {
    associate_public_ip_address = false # Private subnet — no public IP
    security_groups             = [aws_security_group.ec2.id]
  }

  # User data runs once on first boot
  user_data = base64encode(<<-EOF
    #!/bin/bash
    set -e

    # Update OS packages
    yum update -y

    # Install nginx
    amazon-linux-extras install nginx1 -y

    # Create a simple health check endpoint and index page
    cat > /usr/share/nginx/html/index.html <<HTML
    <!DOCTYPE html>
    <html>
      <head><title>${var.project_name}</title></head>
      <body>
        <h1>3-Tier AWS Architecture</h1>
        <p>Served by: $(hostname -f)</p>
        <p>Instance ID: $(curl -s http://169.254.169.254/latest/meta-data/instance-id)</p>
        <p>AZ: $(curl -s http://169.254.169.254/latest/meta-data/placement/availability-zone)</p>
      </body>
    </html>
    HTML

    # Health check endpoint (ALB health check hits /health)
    mkdir -p /usr/share/nginx/html
    echo "OK" > /usr/share/nginx/html/health

    # Start and enable nginx
    systemctl start nginx
    systemctl enable nginx
  EOF
  )

  tag_specifications {
    resource_type = "instance"
    tags = merge(var.common_tags, {
      Name = "${var.project_name}-app-instance"
    })
  }

  lifecycle {
    create_before_destroy = true
  }
}

# ------------------------------------------------------------------------------
# AUTO SCALING GROUP
# Spreads EC2 instances across ALL private subnets (= across AZs).
# Registers instances into the ALB Target Group automatically.
# ------------------------------------------------------------------------------
resource "aws_autoscaling_group" "app" {
  name                = "${var.project_name}-asg"
  desired_capacity    = var.asg_desired
  min_size            = var.asg_min
  max_size            = var.asg_max
  vpc_zone_identifier = var.private_subnet_ids
  target_group_arns   = [var.target_group_arn]

  # Health check: ALB health check is more meaningful than EC2 status check
  health_check_type         = "ELB"
  health_check_grace_period = 300

  launch_template {
    id      = aws_launch_template.app.id
    version = "$Latest"
  }

  # Ensure new instances are healthy before terminating old ones during updates
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
  }

  tag {
    key                 = "Name"
    value               = "${var.project_name}-asg"
    propagate_at_launch = false
  }

  dynamic "tag" {
    for_each = var.common_tags
    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

# ------------------------------------------------------------------------------
# SCALING POLICIES
# Scale OUT: add 1 instance when average CPU > 70% for 2 consecutive minutes
# Scale IN:  remove 1 instance when average CPU < 30% for 5 consecutive minutes
# ------------------------------------------------------------------------------
resource "aws_autoscaling_policy" "scale_out" {
  name                   = "${var.project_name}-scale-out"
  autoscaling_group_name = aws_autoscaling_group.app.name
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = 1
  cooldown               = 300
}

resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  alarm_name          = "${var.project_name}-high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Average"
  threshold           = 70
  alarm_description   = "Scale out when CPU > 70% for 2 minutes"
  alarm_actions       = [aws_autoscaling_policy.scale_out.arn]

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.app.name
  }

  tags = var.common_tags
}

resource "aws_autoscaling_policy" "scale_in" {
  name                   = "${var.project_name}-scale-in"
  autoscaling_group_name = aws_autoscaling_group.app.name
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = -1
  cooldown               = 300
}

resource "aws_cloudwatch_metric_alarm" "low_cpu" {
  alarm_name          = "${var.project_name}-low-cpu"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 5
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Average"
  threshold           = 30
  alarm_description   = "Scale in when CPU < 30% for 5 minutes"
  alarm_actions       = [aws_autoscaling_policy.scale_in.arn]

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.app.name
  }

  tags = var.common_tags
}
