data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_caller_identity" "current" {}

locals {
  partition   = data.aws_partition.current.partition
  region      = data.aws_region.current.region
  account     = data.aws_caller_identity.current.account_id
  cluster_arn = "arn:${local.partition}:eks:${local.region}:${local.account}:cluster/${var.cluster_name}"

  bounded_role_name = "zoorik-agent-${substr(var.cluster_name, 0, 42)}-${substr(sha256(var.cluster_name), 0, 8)}"
  role_name         = coalesce(var.role_name, length("zoorik-agent-${var.cluster_name}") <= 64 ? "zoorik-agent-${var.cluster_name}" : local.bounded_role_name)
  policy_name       = "ZoorikNodeRemoval-${var.cluster_name}-${substr(sha256(lower(local.cluster_arn)), 0, 8)}"

  irsa        = var.irsa_oidc_issuer_url != null
  issuer_host = local.irsa ? trimprefix(var.irsa_oidc_issuer_url, "https://") : ""

  groups      = "arn:${local.partition}:autoscaling:${local.region}:${local.account}:autoScalingGroup:*:autoScalingGroupName/*"
  owned_group = { "autoscaling:ResourceTag/kubernetes.io/cluster/${var.cluster_name}" = "owned" }
  named_group = { "autoscaling:ResourceTag/eks:cluster-name" = var.cluster_name }

  statements = [
    {
      Sid      = "DescribeGroupsAndInstances"
      Effect   = "Allow"
      Action   = ["autoscaling:DescribeAutoScalingInstances", "autoscaling:DescribeAutoScalingGroups", "ec2:DescribeInstances", "ec2:DescribeVolumes"]
      Resource = "*"
    },
    {
      Sid      = "ConfirmOwnGrant"
      Effect   = "Allow"
      Action   = "iam:SimulatePrincipalPolicy"
      Resource = aws_iam_role.agent.arn
    },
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
  ]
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
  tags = {
    zoorik-cluster = local.cluster_arn
  }
}

resource "aws_iam_role_policy" "node_removal" {
  name = local.policy_name
  role = aws_iam_role.agent.name
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.statements
  })
}

resource "aws_eks_pod_identity_association" "agent" {
  count           = local.irsa ? 0 : 1
  cluster_name    = var.cluster_name
  namespace       = "zoorik-agent"
  service_account = "zoorik-agent"
  role_arn        = aws_iam_role.agent.arn
}
