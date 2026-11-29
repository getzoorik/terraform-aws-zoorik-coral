variable "cluster_name" {
  description = "Name of the EKS cluster, in the provider's account and region."
  type        = string
}

variable "irsa_oidc_issuer_url" {
  description = "Set to the cluster's OIDC issuer URL to give the agent its role through IRSA instead of EKS Pod Identity. The cluster's IAM OIDC provider must already exist."
  type        = string
  default     = null
}

variable "role_name" {
  description = "Name of the agent's role. Defaults to zoorik-agent-<cluster>, cut to 64 characters as zoorikctl does. A second cluster of the same name in this account takes zoorik-agent-<cluster>-<region>, the name zoorikctl uses then."
  type        = string
  default     = null
}
