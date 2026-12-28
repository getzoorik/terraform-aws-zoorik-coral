variable "cluster_name" {
  description = "Name of the EKS cluster, in the provider's account and region."
  type        = string
}

variable "connect_token" {
  description = "The connect token from the Connect dialog in the Zoorik console. It works once, within an hour of being issued. It reaches the chart write-only, so it is kept in neither the plan nor the state."
  type        = string
  default     = null
  sensitive   = true
  ephemeral   = true

  validation {
    condition     = var.connect_token == null || can(regex("^zoorik_v1_[0-9A-Za-z]{22}_[0-9A-Za-z_-]{43}$", var.connect_token))
    error_message = "connect_token is not a Zoorik connect token: copy it from the Connect dialog in the Zoorik console."
  }
}

variable "connect_token_revision" {
  description = "Raise it by one with each new connect_token, so the chart receives it."
  type        = number
  default     = 1
  nullable    = false

  validation {
    condition     = var.connect_token_revision >= 1 && floor(var.connect_token_revision) == var.connect_token_revision
    error_message = "connect_token_revision is a whole number, 1 or more."
  }
}

variable "node_optimization" {
  description = "Installs live migration, which Node optimization uses to move a pod to another machine without a restart: the privileged DaemonSet zoorik-lm-daemon on each Linux node. Set false when Node optimization is off in the Connect dialog. The chart then leaves live migration out, and an upgrade removes it."
  type        = bool
  default     = true
  nullable    = false
}

variable "guard_enabled" {
  description = "Installs Guard, which scans every running image for known vulnerabilities and patches their OS packages, and gives the agent's role its registry rights."
  type        = bool
  default     = true
  nullable    = false
}

variable "patch_enabled" {
  description = "With Guard, installs Patch, which rebuilds an image with fixed OS packages: its BuildKit runs privileged in namespace zoorik-guard. Set false to scan only. The chart then keeps zoorik-guard at the restricted Pod Security level."
  type        = bool
  default     = true
  nullable    = false
}

variable "threats_enabled" {
  description = "Runs Threats with Guard: a sensor on each Linux node, in namespace zoorik-threat-sensor, that shows an attack while it happens. Off by default, as in the chart."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.threats_enabled || var.guard_enabled
    error_message = "threats_enabled is true and Guard is off: Threats runs with Guard, so set guard_enabled = true or leave threats_enabled out."
  }
}

variable "guard_registry" {
  description = "The registry Guard pushes patched images to, <account>.dkr.ecr.<region>.amazonaws.com[/path], as you pick it in Coral's console: an ECR registry of the cluster's account, one of app_registries. The role may push under guard/ there."
  type        = string
  default     = null

  validation {
    condition     = var.guard_registry == null || var.guard_enabled
    error_message = "guard_registry is set and Guard is off: Guard pushes patched images only with guard_enabled = true, so turn Guard on or leave guard_registry out."
  }

  validation {
    condition     = var.guard_registry == null || var.patch_enabled
    error_message = "guard_registry is set and Patch is off: only Patch pushes patched images, so set patch_enabled = true or leave guard_registry out."
  }

  validation {
    condition     = var.guard_registry == null || can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com(\\.cn)?$", split("/", trim(lower(trimspace(var.guard_registry)), "/"))[0]))
    error_message = "The Guard registry ${coalesce(var.guard_registry, "-")} is not an ECR registry, and this is an EKS cluster: give <account>.dkr.ecr.<region>.amazonaws.com[/path], an ECR registry the cluster pulls from."
  }

  validation {
    condition     = var.guard_registry == null || !can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com(\\.cn)?$", split("/", trim(lower(trimspace(var.guard_registry)), "/"))[0])) || contains(var.app_registries, split("/", trim(lower(trimspace(var.guard_registry)), "/"))[0])
    error_message = "The Guard registry ${coalesce(var.guard_registry, "-")} is not one of app_registries: Guard pushes only to a registry the cluster pulls from, so add it there."
  }
}

variable "app_registries" {
  description = "The ECR registries the cluster's apps pull from, <account>.dkr.ecr.<region>.amazonaws.com. With Guard on, the role may read each."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for host in var.app_registries : can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com(\\.cn)?$", host))])
    error_message = "app_registries lists ECR registries as <account>.dkr.ecr.<region>.amazonaws.com, with no path."
  }
}

variable "listing_registries" {
  description = "The ECR registries the EKS add-on's images come from, where Guard's helpers are. With Guard on, the role may read each."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for host in var.listing_registries : can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com(\\.cn)?$", host))])
    error_message = "listing_registries lists ECR registries as <account>.dkr.ecr.<region>.amazonaws.com, with no path."
  }
}

variable "chart_install" {
  description = "Installs the coral-agent chart. Set false when the EKS add-on installs it."
  type        = bool
  default     = true
  nullable    = false
}

variable "chart_version" {
  description = "Version of the coral-agent chart."
  type        = string
  default     = "20261228.155415.0"
  nullable    = false
}

variable "control_plane_url" {
  description = "Origin of the Zoorik control plane the console names, with no path and no trailing slash."
  type        = string
  default     = "https://app.zoorik.com"
  nullable    = false

  validation {
    condition     = can(regex("^https?://[^/]+$", var.control_plane_url))
    error_message = "control_plane_url is the control plane's origin only, such as https://app.zoorik.com: no path and no trailing slash."
  }
}

variable "irsa_oidc_issuer_url" {
  description = "Set to the cluster's OIDC issuer URL to give the agent its role through IRSA instead of EKS Pod Identity. The cluster's IAM OIDC provider must already exist."
  type        = string
  default     = null

  validation {
    condition     = var.irsa_oidc_issuer_url == null || can(regex("^https://[^/\\s]+(/[^\\s]*[^/\\s])?$", var.irsa_oidc_issuer_url))
    error_message = "irsa_oidc_issuer_url is the cluster's OIDC issuer URL as EKS shows it, https://oidc.eks.<region>.amazonaws.com/id/<id>, with no trailing slash."
  }
}

variable "pod_identity_agent" {
  description = "Adds the eks-pod-identity-agent add-on. Leave false when the cluster has it, runs EKS Auto Mode, or uses IRSA."
  type        = bool
  default     = false
  nullable    = false
}

variable "karpenter_role_arns" {
  description = "The IAM roles your own Karpenter controllers run as. Null means KarpenterControllerRole-<cluster>, the role zoorikctl connect creates. The agent may check their policies with a simulation. On EKS Auto Mode the agent checks the cluster role instead."
  type        = list(string)
  default     = null

  validation {
    condition     = var.karpenter_role_arns == null || alltrue([for arn in coalesce(var.karpenter_role_arns, []) : can(regex("^arn:[a-z-]+:iam::[0-9]{12}:role/.+$", arn))])
    error_message = "karpenter_role_arns lists IAM role ARNs, arn:<partition>:iam::<account>:role/<name>."
  }
}

variable "marketplace_metering" {
  description = "Attaches AWSMarketplaceMeteringFullAccess, for the paid EKS add-on, which meters with the role it is given. IRSA only."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.marketplace_metering || var.irsa_oidc_issuer_url != null
    error_message = "marketplace_metering needs IRSA: the paid EKS add-on meters with the role it is given as its service account role, so set irsa_oidc_issuer_url too."
  }
}

variable "role_name" {
  description = "Name of the agent's role. Defaults to zoorik-agent-<cluster>, cut to 64 characters as zoorikctl does. A second cluster of the same name in this account takes zoorik-agent-<cluster>-<region>, the name zoorikctl uses then."
  type        = string
  default     = null
}
