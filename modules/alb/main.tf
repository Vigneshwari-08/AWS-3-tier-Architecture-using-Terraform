# ==============================================================================
# MODULE: ALB (Application Load Balancer)
# Creates:
#   - Security Group: allows HTTP/HTTPS from internet
#   - Application Load Balancer in public subnets
#   - Target Group (HTTP, health check on /health)
#   - HTTP Listener (port 80)
# ==============================================================================

# ------------------------------------------------------------------------------
# SECURITY GROUP: ALB
# Allows inbound HTTP (80) and HTTPS (443) from anywhere.
# Allows all outbound (so it can forward to EC2s).
# ------------------------------------------------------------------------------
resource "aws_security_group" "alb" {
  name        = "${var.project_name}-alb-sg"
  description = "Security group for the Application Load Balancer"
  vpc_id      = var.vpc_id

  ingress {
    description = "Allow HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Allow HTTPS from internet"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-alb-sg"
  })
}

# ------------------------------------------------------------------------------
# APPLICATION LOAD BALANCER
# Sits in public subnets, internet-facing.
# ------------------------------------------------------------------------------
resource "aws_lb" "main" {
  name               = "${var.project_name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = var.public_subnet_ids

  # Enable deletion protection in production — set to false for this demo
  enable_deletion_protection = false

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-alb"
  })
}

# ------------------------------------------------------------------------------
# TARGET GROUP
# The ALB forwards requests to this group.
# EC2 instances register themselves via the Auto Scaling Group.
# Health check hits GET /health on port 80.
# ------------------------------------------------------------------------------
resource "aws_lb_target_group" "app" {
  name        = "${var.project_name}-app-tg"
  port        = 80
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "instance"

  health_check {
    enabled             = true
    path                = "/health"
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    timeout             = 5
    interval            = 30
    matcher             = "200"
  }

  tags = merge(var.common_tags, {
    Name = "${var.project_name}-app-tg"
  })
}

# ------------------------------------------------------------------------------
# HTTP LISTENER  (port 80 → Target Group)
# In a real production setup you'd also add a 443 listener with an ACM cert
# and redirect 80 → 443. Kept simple here for portfolio demonstration.
# ------------------------------------------------------------------------------
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}
