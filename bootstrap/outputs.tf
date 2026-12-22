# Shown after "terraform apply". Both values are needed later:
#   - the bucket name for "terraform init" in the eks folder
#   - the role ARN for the GitHub secret AWS_ROLE_ARN

output "state_bucket" {
  description = "S3 bucket that stores the EKS Terraform state."
  value       = aws_s3_bucket.tfstate.bucket
}

output "github_actions_role_arn" {
  description = "Role that GitHub Actions takes on through OIDC."
  value       = aws_iam_role.github_actions.arn
}
