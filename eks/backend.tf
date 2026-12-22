# Where Terraform keeps its state (its list of what exists in AWS).
#
# The state is kept in the S3 bucket made by the bootstrap folder, so the
# laptop and GitHub Actions share ONE state. The bucket name is NOT written
# here (it contains the account ID). It is given when running init:
#
#   terraform init -backend-config="bucket=<state_bucket output>"
#
# use_lockfile = true puts a small lock file next to the state while a plan or
# apply runs, so two runs at the same time cannot damage it.

terraform {
  backend "s3" {
    key          = "eks/terraform.tfstate"
    region       = "eu-west-2"
    use_lockfile = true
  }
}
