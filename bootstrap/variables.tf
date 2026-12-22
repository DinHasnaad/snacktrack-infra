variable "region" {
  description = "AWS region for everything (London)."
  type        = string
  default     = "eu-west-2"
}

variable "aws_profile" {
  description = "AWS CLI profile used on the laptop (made with aws configure sso)."
  type        = string
  default     = "din"
}

variable "prefix" {
  description = "Start of every resource name, so din- resources are easy to spot in the shared account."
  type        = string
  default     = "din"
}

variable "github_repo" {
  description = "The only GitHub repo allowed to use the GitHub Actions role, as owner/name."
  type        = string
  default     = "DinHasnaad/snacktrack-infra"
}

variable "github_owner_id" {
  description = "GitHub's number for the repo owner (never changes). Used by the new OIDC token format."
  type        = string
  default     = "352375302"
}

variable "create_github_oidc_provider" {
  description = "true = create the GitHub identity provider. false = it already exists in the account, so look it up."
  type        = bool
  default     = false
}
