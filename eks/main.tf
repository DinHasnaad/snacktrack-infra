# =============================================================================
# EKS: a Kubernetes cluster for SnackTrack (based on the class main.tf).
#
# Builds:
#   1. A VPC (private network) across 2 availability zones.
#   2. An EKS cluster (AWS runs the Kubernetes control plane: API server,
#      etcd, scheduler, controller manager).
#   3. A managed node group: the EC2 server(s) where the pods run.
#
# COST while it exists: EKS control plane + NAT gateway + node(s).
# Always finish with "terraform destroy".
# =============================================================================

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region

  # Laptop: profile "din". GitHub Actions sets aws_profile to "" (empty), so
  # no profile is used and the OIDC credentials from the workflow are used.
  profile = var.aws_profile == "" ? null : var.aws_profile

  default_tags {
    tags = {
      Project   = "snacktrack"
      Owner     = "din"
      ManagedBy = "terraform"
    }
  }
}

locals {
  cluster_name = "${var.prefix}-snacktrack-eks"
}

# -----------------------------------------------------------------------------
# The two identities that may run Terraform and kubectl:
#   - the laptop's SSO role (aws sso login --profile din)
#   - the GitHub Actions role made in bootstrap/
# They are looked up by name, so no account ID is typed into the code.
# -----------------------------------------------------------------------------

data "aws_iam_role" "laptop_admin" {
  name = var.laptop_admin_role_name
}

data "aws_iam_role" "github_actions" {
  name = "${var.prefix}-github-actions-terraform"
}

locals {
  admin_role_arns = {
    laptop = data.aws_iam_role.laptop_admin.arn
    github = data.aws_iam_role.github_actions.arn
  }
}

# -----------------------------------------------------------------------------
# 1. VPC
# -----------------------------------------------------------------------------

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = "${var.prefix}-snacktrack-vpc"
  cidr = "10.0.0.0/16" # 65,536 private IP addresses to share out

  # 2 availability zones = 2 separate data centres. EKS needs at least 2, so
  # the cluster keeps working if one zone fails.
  azs = ["${var.region}a", "${var.region}b"]

  # Private subnets: the worker nodes live here (no public IP addresses).
  private_subnets = ["10.0.1.0/24", "10.0.2.0/24"]

  # Public subnets: for the NAT gateway and, later, the internet-facing load
  # balancer that lets browsers reach SnackTrack.
  public_subnets = ["10.0.101.0/24", "10.0.102.0/24"]

  # NAT gateway: lets private nodes reach the internet (to pull Docker images)
  # without being reachable FROM the internet. One shared NAT keeps cost down.
  enable_nat_gateway   = true
  single_nat_gateway   = true
  enable_dns_hostnames = true

  # Tags that tell Kubernetes which subnets to use for load balancers.
  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
  }
}

# -----------------------------------------------------------------------------
# 2 + 3. EKS cluster and node group
# -----------------------------------------------------------------------------

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = local.cluster_name
  kubernetes_version = var.kubernetes_version

  # Lets kubectl on the laptop reach the cluster's API server over the
  # internet (it still needs valid AWS credentials). Default is false, which
  # would block kubectl from outside the VPC.
  endpoint_public_access = true

  # Cluster admins. Both the laptop and GitHub Actions are listed by name,
  # instead of "whoever ran apply", so kubectl works from the laptop even
  # when GitHub Actions created the cluster (and the plan stays the same
  # whichever one runs it).
  enable_cluster_creator_admin_permissions = false

  access_entries = {
    for who, arn in local.admin_role_arns : who => {
      principal_arn = arn
      policy_associations = {
        admin = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  }

  # The KMS key encrypts Kubernetes Secrets (where the app's API keys will
  # go). Both identities may manage the key, for the same reason as above.
  kms_key_administrators = values(local.admin_role_arns)

  # Core add-ons every cluster needs:
  #   vpc-cni    gives each pod an IP address in the VPC
  #   kube-proxy routes traffic to Services
  #   coredns    lets pods find each other by name (e.g. "postgres")
  #   eks-pod-identity-agent lets pods use IAM roles
  # before_compute = true installs them before the nodes start, so the nodes
  # join the cluster cleanly.
  addons = {
    coredns = {}
    eks-pod-identity-agent = {
      before_compute = true
    }
    kube-proxy = {}
    vpc-cni = {
      before_compute = true
    }
  }

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  eks_managed_node_groups = {
    default = {
      # Amazon Linux 2023, the standard image for EKS nodes.
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = [var.node_instance_type]

      # Start with 1 node; allow up to 2 if more room is needed.
      min_size     = 1
      max_size     = 2
      desired_size = 1
    }
  }
}
