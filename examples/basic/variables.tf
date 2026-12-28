variable "region" {
  description = "Region of the EKS cluster."
  type        = string
}

variable "cluster_name" {
  description = "Name of the EKS cluster."
  type        = string
}

variable "connect_token" {
  description = "The connect token from the Connect dialog in the Zoorik console."
  type        = string
  sensitive   = true
  ephemeral   = true
}

variable "node_optimization" {
  description = "Installs live migration for Node optimization. False when Node optimization is off in the Connect dialog."
  type        = bool
  default     = true
}

variable "patch_enabled" {
  description = "With Guard, installs Patch. False scans only, with guard_registry left out."
  type        = bool
  default     = true
}

variable "guard_registry" {
  description = "The registry Guard pushes patched images to, <account>.dkr.ecr.<region>.amazonaws.com[/path]."
  type        = string
  default     = null
}

variable "app_registries" {
  description = "The ECR registries the apps pull from, <account>.dkr.ecr.<region>.amazonaws.com."
  type        = list(string)
  default     = []
}
