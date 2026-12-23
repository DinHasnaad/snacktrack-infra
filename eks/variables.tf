variable "region" {
  description = "AWS region for everything (London)."
  type        = string
  default     = "eu-west-2"
}

variable "aws_profile" {
  description = "AWS CLI profile on the laptop. GitHub Actions sets this to \"\" (it uses OIDC instead)."
  type        = string
  default     = "din"
}

variable "laptop_admin_role_name" {
  description = "Name of the IAM role behind the laptop's SSO login (IAM > Roles, starts AWSReservedSSO_AdministratorAccess_). Made a cluster admin."
  type        = string
  default     = "AWSReservedSSO_AdministratorAccess_4b7129defa111b09"
}

variable "prefix" {
  description = "Start of every resource name, so din- resources are easy to spot in the shared account."
  type        = string
  default     = "din"
}

variable "kubernetes_version" {
  description = "Kubernetes version. Must be in EKS STANDARD support (older versions cost 6x more per hour)."
  type        = string
  default     = "1.37"
}

variable "node_instance_type" {
  description = "EC2 size for the worker node. The ITC account only allows t2.nano/micro/small/medium (DenyRunInstancesNonT2). t2.small fits about 11 pods."
  type        = string
  default     = "t2.small"
}
