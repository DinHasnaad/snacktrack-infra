# Shown after "terraform apply".

output "cluster_name" {
  description = "EKS cluster name (used by: aws eks update-kubeconfig)."
  value       = module.eks.cluster_name
}

output "vpc_id" {
  description = "ID of the VPC the cluster runs in."
  value       = module.vpc.vpc_id
}

output "configure_kubectl" {
  description = "Command that connects kubectl on the laptop to this cluster."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name} --profile din"
}
