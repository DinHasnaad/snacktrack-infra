# =============================================================================
# BOOTSTRAP: things that must exist BEFORE the EKS code can run.
#
# Run once from the laptop (aws sso login --profile din). The state for this
# folder stays on the laptop (it is small and only changes rarely).
#
# It creates:
#   1. An S3 bucket that stores the EKS Terraform state, so the laptop AND
#      GitHub Actions both see the same list of what exists.
#   2. The GitHub OIDC identity provider (AWS trusts tokens from GitHub).
#   3. An IAM role that GitHub Actions can take on, but ONLY from the
#      snacktrack-infra repo. No AWS access keys are stored in GitHub.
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
  region  = var.region
  profile = var.aws_profile

  # Every resource gets these tags, so it is easy to find (and clean up)
  # din- resources in the shared ITC account.
  default_tags {
    tags = {
      Project   = "snacktrack"
      Owner     = "din"
      ManagedBy = "terraform"
    }
  }
}

# Reads the AWS account ID of whoever is logged in. Used to make the bucket
# name unique without typing the account ID into the code.
data "aws_caller_identity" "current" {}

# -----------------------------------------------------------------------------
# 1. S3 bucket for the EKS Terraform state
# -----------------------------------------------------------------------------

resource "aws_s3_bucket" "tfstate" {
  # S3 bucket names are global across ALL AWS accounts, so the account ID is
  # added to the end to keep the name unique.
  bucket = "${var.prefix}-snacktrack-tfstate-${data.aws_caller_identity.current.account_id}"

  # Training account: allows "terraform destroy" to delete the bucket even
  # when it still holds state files. In a real company this would be false.
  force_destroy = true
}

# Versioning keeps every old copy of the state file, so a broken state can be
# rolled back to the previous version.
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

# The state file must never be public.
resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# -----------------------------------------------------------------------------
# 2. GitHub OIDC identity provider
#
# An AWS account can only have ONE provider for this URL. If someone already
# made it in the shared account (IAM > Identity providers), set
# create_github_oidc_provider = false and the existing one is looked up.
# -----------------------------------------------------------------------------

locals {
  github_oidc_url = "https://token.actions.githubusercontent.com"
}

resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 1 : 0

  url = local.github_oidc_url

  # "Audience": GitHub's official AWS login action asks for this value.
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 0 : 1

  url = local.github_oidc_url
}

locals {
  # Whichever one is in use (new or already existing).
  github_oidc_provider_arn = (
    var.create_github_oidc_provider
    ? aws_iam_openid_connect_provider.github[0].arn
    : data.aws_iam_openid_connect_provider.github[0].arn
  )
}

# -----------------------------------------------------------------------------
# 3. IAM role for GitHub Actions
# -----------------------------------------------------------------------------

# "DinHasnaad/snacktrack-infra" split into its two parts.
locals {
  github_owner     = split("/", var.github_repo)[0]
  github_repo_name = split("/", var.github_repo)[1]
}

# The TRUST policy: who may take on (assume) this role.
data "aws_iam_policy_document" "github_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.github_oidc_provider_arn]
    }

    # The token must be meant for AWS STS.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # The token must come from THIS repo only. Any other repo (even another
    # trainee's in the same account) is refused.
    #
    # GitHub has two formats for the "sub" (subject) of the token:
    #   old: repo:DinHasnaad/snacktrack-infra:...
    #   new: repo:DinHasnaad@<owner id>/snacktrack-infra@<repo id>:...
    # Repos created from 15 July 2026 send the NEW format. The owner ID is a
    # number that never changes (even if the account is renamed), so the new
    # format cannot be faked by someone who takes over an old name.
    # Both formats are accepted here.
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_repo}:*",
        "repo:${local.github_owner}@${var.github_owner_id}/${local.github_repo_name}@*:*",
      ]
    }
  }
}

resource "aws_iam_role" "github_actions" {
  name                 = "${var.prefix}-github-actions-terraform"
  assume_role_policy   = data.aws_iam_policy_document.github_trust.json
  max_session_duration = 3600 # credentials last 1 hour at most
}

# What the role may DO once taken on. Terraform has to create a VPC, an EKS
# cluster and IAM roles for the nodes, so it needs wide rights. In a real
# company this would be a narrower custom policy.
resource "aws_iam_role_policy_attachment" "github_actions_admin" {
  role       = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
