# ==============================================================================
# terraform.tfvars
# This is the ONLY file you need to edit before running terraform apply.
# All other values have sensible defaults in variables.tf.
# ==============================================================================

aws_region   = "ap-south-1"   # Mumbai
project_name = "vk-3tier"
environment  = "dev"

# ── NETWORKING ────────────────────────────────────────────────────────────────
vpc_cidr           = "10.0.0.0/16"
availability_zones = ["ap-south-1a", "ap-south-1b"]

public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24"]   # ALB lives here
private_subnet_cidrs = ["10.0.11.0/24", "10.0.12.0/24"] # EC2s live here
db_subnet_cidrs      = ["10.0.21.0/24", "10.0.22.0/24"] # RDS lives here (no internet)

# ── COMPUTE ───────────────────────────────────────────────────────────────────
# To get the latest Amazon Linux 2 AMI for ap-south-1, run:
#   aws ec2 describe-images --owners amazon \
#     --filters 'Name=name,Values=amzn2-ami-hvm-2.0.*-x86_64-gp2' \
#     --query 'sort_by(Images, &CreationDate)[-1].ImageId' \
#     --region ap-south-1
ami_id        = "ami-0f58b397bc5c1f2e8"  # Amazon Linux 2 — ap-south-1
instance_type = "t3.micro"               # Free tier eligible

asg_min     = 1
asg_desired = 2
asg_max     = 4

# ── DATABASE ──────────────────────────────────────────────────────────────────
db_name              = "appdb"
db_username          = "admin"
db_instance_class    = "db.t3.micro"
db_allocated_storage = 20
multi_az             = false  # Set true for production (doubles cost)
