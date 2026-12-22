# SnackTrack infrastructure

Terraform code that builds the AWS platform for
[SnackTrack](https://github.com/DinHasnaad/food-ordering-backend): a
Kubernetes cluster on Amazon EKS in `eu-west-2` (London).

Nothing is created by hand in the AWS Console. Everything is made with
`terraform apply` and removed with `terraform destroy`.

## Folders

| Folder | What it builds | Where its state lives |
| --- | --- | --- |
| `bootstrap/` | S3 bucket for Terraform state, GitHub OIDC identity provider, IAM role for GitHub Actions | On the laptop (run once) |
| `eks/` | VPC across 2 availability zones, EKS cluster, 1 worker node (t3.small) | In the S3 bucket from `bootstrap/` |

## How GitHub Actions logs in to AWS (OIDC)

No AWS access keys are stored in GitHub. Each workflow run gets a short-lived
token from GitHub, AWS checks that it came from this repo, and swaps it for
temporary credentials (1 hour) of the role made in `bootstrap/`.

## Run it from GitHub Actions

Workflow: `.github/workflows/terraform.yml`.

- A pull request that changes `eks/` runs `terraform plan` only.
- **Actions > Terraform EKS > Run workflow** runs `plan`, `apply` or `destroy`.

Secrets in **Settings > Environments > dev**:

| Secret | Value |
| --- | --- |
| `AWS_ROLE_ARN` | `github_actions_role_arn` output of `bootstrap/` |
| `TF_STATE_BUCKET` | `state_bucket` output of `bootstrap/` |

## Run it from the laptop

```powershell
aws sso login --profile din

cd bootstrap
terraform init
terraform apply          # once: state bucket + OIDC role

cd ../eks
terraform init -backend-config="bucket=<state_bucket from bootstrap>" -backend-config="profile=din"
terraform plan
terraform apply          # about 15 minutes
terraform destroy        # ALWAYS at the end of a session
```

## Cost

While the cluster exists: EKS control plane + NAT gateway + 1 t3.small node,
roughly 25p an hour. `terraform destroy` stops all of it.
