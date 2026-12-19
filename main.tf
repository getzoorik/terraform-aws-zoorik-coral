data "aws_eks_cluster" "this" {
  name = var.cluster_name

  lifecycle {
    postcondition {
      condition     = local.guard_account == null || local.guard_account == split(":", self.arn)[4]
      error_message = "The Guard registry ${coalesce(var.guard_registry, "-")} is in account ${coalesce(local.guard_account, "-")}, and the cluster ${var.cluster_name} is in account ${split(":", self.arn)[4]}: give an ECR registry of the cluster's account that the cluster pulls from."
    }
  }
}

locals {
  cluster_arn = data.aws_eks_cluster.this.arn
  partition   = split(":", local.cluster_arn)[1]
  region      = split(":", local.cluster_arn)[3]
  account     = split(":", local.cluster_arn)[4]

  bounded_role_name = "zoorik-agent-${substr(var.cluster_name, 0, 42)}-${substr(sha256(var.cluster_name), 0, 8)}"
  role_name         = coalesce(var.role_name, length("zoorik-agent-${var.cluster_name}") <= 64 ? "zoorik-agent-${var.cluster_name}" : local.bounded_role_name)
  role_arn          = "arn:${local.partition}:iam::${local.account}:role/${local.role_name}"
  policy_name       = "ZoorikNodeRemoval-${var.cluster_name}-${substr(sha256(lower(local.cluster_arn)), 0, 8)}"
  tags = {
    zoorik-cluster    = local.cluster_arn
    zoorik-created-by = "terraform"
  }

  irsa        = var.irsa_oidc_issuer_url != null
  issuer_host = local.irsa ? trimprefix(var.irsa_oidc_issuer_url, "https://") : ""

  auto_mode           = try(data.aws_eks_cluster.this.compute_config[0].enabled, false) == true
  bounded_karpenter   = "KarpenterControllerRole-${substr(var.cluster_name, 0, 31)}-${substr(sha256(var.cluster_name), 0, 8)}"
  karpenter_role_name = length("KarpenterControllerRole-${var.cluster_name}") <= 64 ? "KarpenterControllerRole-${var.cluster_name}" : local.bounded_karpenter
  karpenter_roles     = var.karpenter_role_arns != null ? var.karpenter_role_arns : ["arn:${local.partition}:iam::${local.account}:role/${local.karpenter_role_name}"]
  machine_roles       = local.auto_mode ? compact([data.aws_eks_cluster.this.role_arn]) : local.karpenter_roles

  groups      = "arn:${local.partition}:autoscaling:${local.region}:${local.account}:autoScalingGroup:*:autoScalingGroupName/*"
  owned_group = { "autoscaling:ResourceTag/kubernetes.io/cluster/${var.cluster_name}" = "owned" }
  named_group = { "autoscaling:ResourceTag/eks:cluster-name" = var.cluster_name }
  vcpu_quota_codes = [
    "L-1216C47A", "L-43DA4232", "L-6E869C2A", "L-74FC7D96", "L-DB2E81BA",
    "L-F7808C92", "L-1945791B", "L-417A185B", "L-2C3B7624", "L-7295265B",
    "L-34B43A08", "L-85EED4F7", "L-88CF9481", "L-3819A6DF", "L-B5D1601B",
    "L-7212CCBC", "L-6B0D517C", "L-E3A00192",
  ]

  statements = [for statement in [
    {
      Sid      = "DescribeGroupsAndInstances"
      Effect   = "Allow"
      Action   = ["autoscaling:DescribeAutoScalingInstances", "autoscaling:DescribeAutoScalingGroups", "ec2:DescribeInstances", "ec2:DescribeVolumes"]
      Resource = "*"
    },
    {
      Sid      = "ReadMachineOffers"
      Effect   = "Allow"
      Action   = ["ec2:DescribeInstanceTypeOfferings", "ec2:DescribeInstanceTypes", "ec2:GetSpotPlacementScores", "ec2:DescribeAvailabilityZones"]
      Resource = "*"
    },
    {
      Sid      = "ConfirmOwnGrant"
      Effect   = "Allow"
      Action   = "iam:SimulatePrincipalPolicy"
      Resource = local.role_arn
    },
    length(local.machine_roles) > 0 ? {
      Sid      = "CheckKarpenterRole"
      Effect   = "Allow"
      Action   = "iam:SimulatePrincipalPolicy"
      Resource = local.machine_roles
    } : null,
    {
      Sid       = "TerminateInThisClustersGroups"
      Effect    = "Allow"
      Action    = "autoscaling:TerminateInstanceInAutoScalingGroup"
      Resource  = local.groups
      Condition = { StringEquals = local.owned_group }
    },
    {
      Sid       = "TerminateInThisClustersNodeGroups"
      Effect    = "Allow"
      Action    = "autoscaling:TerminateInstanceInAutoScalingGroup"
      Resource  = local.groups
      Condition = { StringEquals = local.named_group }
    },
    {
      Sid      = "ReadVCPUQuotas"
      Effect   = "Allow"
      Action   = "servicequotas:GetServiceQuota"
      Resource = [for code in local.vcpu_quota_codes : "arn:${local.partition}:servicequotas:${local.region}:${local.account}:ec2/${code}"]
    },
  ] : statement if statement != null]
}

resource "aws_iam_role" "agent" {
  name = local.role_name
  assume_role_policy = local.irsa ? jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = "arn:${local.partition}:iam::${local.account}:oidc-provider/${local.issuer_host}" }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = { StringEquals = {
        "${local.issuer_host}:sub" = "system:serviceaccount:zoorik-agent:zoorik-agent"
        "${local.issuer_host}:aud" = "sts.amazonaws.com"
      } }
    }]
    }) : jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
      Condition = { StringEquals = {
        "aws:SourceAccount"                         = local.account
        "aws:RequestTag/eks-cluster-arn"            = local.cluster_arn
        "aws:RequestTag/kubernetes-namespace"       = "zoorik-agent"
        "aws:RequestTag/kubernetes-service-account" = "zoorik-agent"
      } }
    }]
  })
  tags = local.tags
}

resource "aws_iam_role_policy" "node_removal" {
  name = local.policy_name
  role = aws_iam_role.agent.name
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.statements
  })
}

resource "aws_iam_role_policy_attachment" "metering" {
  count      = var.marketplace_metering ? 1 : 0
  role       = aws_iam_role.agent.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AWSMarketplaceMeteringFullAccess"
}

resource "aws_eks_addon" "pod_identity_agent" {
  count        = var.pod_identity_agent ? 1 : 0
  cluster_name = var.cluster_name
  addon_name   = "eks-pod-identity-agent"
  tags         = local.tags
}

resource "aws_eks_pod_identity_association" "agent" {
  count           = local.irsa ? 0 : 1
  cluster_name    = var.cluster_name
  namespace       = "zoorik-agent"
  service_account = "zoorik-agent"
  role_arn        = aws_iam_role.agent.arn
  tags            = local.tags
}
