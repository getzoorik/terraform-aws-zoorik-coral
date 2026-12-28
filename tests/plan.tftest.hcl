mock_provider "aws" {
  source = "./tests/mocks"
}

mock_provider "helm" {}

variables {
  cluster_name  = "shop"
  connect_token = "zoorik_v1_AAAAAAAAAAAAAAAAAAAAAA_BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"
}

run "pod_identity_role_is_trusted_only_by_the_agent_and_tagged_terraform" {
  command = plan

  assert {
    condition     = aws_iam_role.agent.name == "zoorik-agent-shop"
    error_message = "The role is zoorik-agent-<cluster>."
  }

  assert {
    condition = aws_iam_role.agent.assume_role_policy == trimspace(<<-EOT
      {"Statement":[{"Action":["sts:AssumeRole","sts:TagSession"],"Condition":{"StringEquals":{"aws:RequestTag/eks-cluster-arn":"arn:aws:eks:ap-south-1:123456789012:cluster/shop","aws:RequestTag/kubernetes-namespace":"zoorik-agent","aws:RequestTag/kubernetes-service-account":"zoorik-agent","aws:SourceAccount":"123456789012"}},"Effect":"Allow","Principal":{"Service":"pods.eks.amazonaws.com"}}],"Version":"2012-10-17"}
    EOT
    )
    error_message = "The trust is the Pod Identity trust connect writes, byte for byte."
  }

  assert {
    condition     = aws_iam_role.agent.tags == tomap({ zoorik-cluster = "arn:aws:eks:ap-south-1:123456789012:cluster/shop", zoorik-created-by = "terraform" })
    error_message = "The role is tagged zoorik-cluster=<cluster ARN> and zoorik-created-by=terraform."
  }

  assert {
    condition = (length(aws_eks_pod_identity_association.agent) == 1 &&
      aws_eks_pod_identity_association.agent[0].cluster_name == "shop" &&
      aws_eks_pod_identity_association.agent[0].namespace == "zoorik-agent" &&
      aws_eks_pod_identity_association.agent[0].service_account == "zoorik-agent" &&
      aws_eks_pod_identity_association.agent[0].role_arn == "arn:aws:iam::123456789012:role/zoorik-agent-shop" &&
    aws_eks_pod_identity_association.agent[0].target_role_arn == null)
    error_message = "The association hands zoorik-agent/zoorik-agent the role, with no target role, as connect counts it bound."
  }

  assert {
    condition     = length(aws_eks_addon.pod_identity_agent) == 0 && length(aws_iam_role_policy_attachment.metering) == 0
    error_message = "Unasked, the module adds no add-on and no metering right."
  }
}

run "node_removal_is_written_as_connect_writes_it" {
  command = plan

  assert {
    condition     = aws_iam_role_policy.node_removal.name == "ZoorikNodeRemoval-shop-95dbba81" && aws_iam_role_policy.node_removal.role == "zoorik-agent-shop"
    error_message = "The policy is ZoorikNodeRemoval-<cluster>-<hash> on the agent's role."
  }

  assert {
    condition = aws_iam_role_policy.node_removal.policy == trimspace(<<-EOT
      {"Statement":[{"Action":["autoscaling:DescribeAutoScalingInstances","autoscaling:DescribeAutoScalingGroups","ec2:DescribeInstances","ec2:DescribeVolumes"],"Effect":"Allow","Resource":"*","Sid":"DescribeGroupsAndInstances"},{"Action":["ec2:DescribeInstanceTypeOfferings","ec2:DescribeInstanceTypes","ec2:GetSpotPlacementScores","ec2:DescribeAvailabilityZones"],"Effect":"Allow","Resource":"*","Sid":"ReadMachineOffers"},{"Action":"iam:SimulatePrincipalPolicy","Effect":"Allow","Resource":"arn:aws:iam::123456789012:role/zoorik-agent-shop","Sid":"ConfirmOwnGrant"},{"Action":"iam:SimulatePrincipalPolicy","Effect":"Allow","Resource":["arn:aws:iam::123456789012:role/KarpenterControllerRole-shop"],"Sid":"CheckKarpenterRole"},{"Action":"autoscaling:TerminateInstanceInAutoScalingGroup","Condition":{"StringEquals":{"autoscaling:ResourceTag/kubernetes.io/cluster/shop":"owned"}},"Effect":"Allow","Resource":"arn:aws:autoscaling:ap-south-1:123456789012:autoScalingGroup:*:autoScalingGroupName/*","Sid":"TerminateInThisClustersGroups"},{"Action":"autoscaling:TerminateInstanceInAutoScalingGroup","Condition":{"StringEquals":{"autoscaling:ResourceTag/eks:cluster-name":"shop"}},"Effect":"Allow","Resource":"arn:aws:autoscaling:ap-south-1:123456789012:autoScalingGroup:*:autoScalingGroupName/*","Sid":"TerminateInThisClustersNodeGroups"},{"Action":"servicequotas:GetServiceQuota","Effect":"Allow","Resource":["arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-1216C47A","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-43DA4232","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-6E869C2A","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-74FC7D96","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-DB2E81BA","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-F7808C92","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-1945791B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-417A185B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-2C3B7624","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-7295265B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-34B43A08","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-85EED4F7","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-88CF9481","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-3819A6DF","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-B5D1601B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-7212CCBC","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-6B0D517C","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-E3A00192"],"Sid":"ReadVCPUQuotas"}],"Version":"2012-10-17"}
    EOT
    )
    error_message = "Without Auto Mode the policy names connect's Karpenter role, byte for byte as connect writes it."
  }
}

run "auto_mode_names_the_cluster_role_that_starts_machines" {
  command = plan

  override_data {
    target = data.aws_eks_cluster.this
    values = {
      arn            = "arn:aws:eks:ap-south-1:123456789012:cluster/shop"
      role_arn       = "arn:aws:iam::123456789012:role/shop-cluster-role"
      compute_config = [{ enabled = true, node_pools = ["general-purpose", "system"], node_role_arn = "arn:aws:iam::123456789012:role/shop-node-role" }]
    }
  }

  variables {
    karpenter_role_arns = ["arn:aws:iam::123456789012:role/team-karpenter"]
  }

  assert {
    condition = aws_iam_role_policy.node_removal.policy == trimspace(<<-EOT
      {"Statement":[{"Action":["autoscaling:DescribeAutoScalingInstances","autoscaling:DescribeAutoScalingGroups","ec2:DescribeInstances","ec2:DescribeVolumes"],"Effect":"Allow","Resource":"*","Sid":"DescribeGroupsAndInstances"},{"Action":["ec2:DescribeInstanceTypeOfferings","ec2:DescribeInstanceTypes","ec2:GetSpotPlacementScores","ec2:DescribeAvailabilityZones"],"Effect":"Allow","Resource":"*","Sid":"ReadMachineOffers"},{"Action":"iam:SimulatePrincipalPolicy","Effect":"Allow","Resource":"arn:aws:iam::123456789012:role/zoorik-agent-shop","Sid":"ConfirmOwnGrant"},{"Action":"iam:SimulatePrincipalPolicy","Effect":"Allow","Resource":["arn:aws:iam::123456789012:role/shop-cluster-role"],"Sid":"CheckKarpenterRole"},{"Action":"autoscaling:TerminateInstanceInAutoScalingGroup","Condition":{"StringEquals":{"autoscaling:ResourceTag/kubernetes.io/cluster/shop":"owned"}},"Effect":"Allow","Resource":"arn:aws:autoscaling:ap-south-1:123456789012:autoScalingGroup:*:autoScalingGroupName/*","Sid":"TerminateInThisClustersGroups"},{"Action":"autoscaling:TerminateInstanceInAutoScalingGroup","Condition":{"StringEquals":{"autoscaling:ResourceTag/eks:cluster-name":"shop"}},"Effect":"Allow","Resource":"arn:aws:autoscaling:ap-south-1:123456789012:autoScalingGroup:*:autoScalingGroupName/*","Sid":"TerminateInThisClustersNodeGroups"},{"Action":"servicequotas:GetServiceQuota","Effect":"Allow","Resource":["arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-1216C47A","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-43DA4232","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-6E869C2A","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-74FC7D96","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-DB2E81BA","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-F7808C92","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-1945791B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-417A185B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-2C3B7624","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-7295265B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-34B43A08","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-85EED4F7","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-88CF9481","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-3819A6DF","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-B5D1601B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-7212CCBC","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-6B0D517C","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-E3A00192"],"Sid":"ReadVCPUQuotas"}],"Version":"2012-10-17"}
    EOT
    )
    error_message = "On Auto Mode the policy names the cluster role, as connect writes it."
  }
}

run "the_teams_own_karpenter_roles_are_named" {
  command = plan

  variables {
    karpenter_role_arns = ["arn:aws:iam::123456789012:role/team-karpenter", "arn:aws:iam::123456789012:role/team-karpenter-2"]
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.node_removal.policy).Statement[3] == { Sid = "CheckKarpenterRole", Effect = "Allow", Action = "iam:SimulatePrincipalPolicy", Resource = ["arn:aws:iam::123456789012:role/team-karpenter", "arn:aws:iam::123456789012:role/team-karpenter-2"] }
    error_message = "CheckKarpenterRole names the team's own Karpenter roles."
  }
}

run "no_karpenter_role_leaves_out_its_check" {
  command = plan

  variables {
    karpenter_role_arns = []
  }

  assert {
    condition = aws_iam_role_policy.node_removal.policy == trimspace(<<-EOT
      {"Statement":[{"Action":["autoscaling:DescribeAutoScalingInstances","autoscaling:DescribeAutoScalingGroups","ec2:DescribeInstances","ec2:DescribeVolumes"],"Effect":"Allow","Resource":"*","Sid":"DescribeGroupsAndInstances"},{"Action":["ec2:DescribeInstanceTypeOfferings","ec2:DescribeInstanceTypes","ec2:GetSpotPlacementScores","ec2:DescribeAvailabilityZones"],"Effect":"Allow","Resource":"*","Sid":"ReadMachineOffers"},{"Action":"iam:SimulatePrincipalPolicy","Effect":"Allow","Resource":"arn:aws:iam::123456789012:role/zoorik-agent-shop","Sid":"ConfirmOwnGrant"},{"Action":"autoscaling:TerminateInstanceInAutoScalingGroup","Condition":{"StringEquals":{"autoscaling:ResourceTag/kubernetes.io/cluster/shop":"owned"}},"Effect":"Allow","Resource":"arn:aws:autoscaling:ap-south-1:123456789012:autoScalingGroup:*:autoScalingGroupName/*","Sid":"TerminateInThisClustersGroups"},{"Action":"autoscaling:TerminateInstanceInAutoScalingGroup","Condition":{"StringEquals":{"autoscaling:ResourceTag/eks:cluster-name":"shop"}},"Effect":"Allow","Resource":"arn:aws:autoscaling:ap-south-1:123456789012:autoScalingGroup:*:autoScalingGroupName/*","Sid":"TerminateInThisClustersNodeGroups"},{"Action":"servicequotas:GetServiceQuota","Effect":"Allow","Resource":["arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-1216C47A","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-43DA4232","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-6E869C2A","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-74FC7D96","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-DB2E81BA","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-F7808C92","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-1945791B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-417A185B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-2C3B7624","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-7295265B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-34B43A08","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-85EED4F7","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-88CF9481","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-3819A6DF","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-B5D1601B","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-7212CCBC","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-6B0D517C","arn:aws:servicequotas:ap-south-1:123456789012:ec2/L-E3A00192"],"Sid":"ReadVCPUQuotas"}],"Version":"2012-10-17"}
    EOT
    )
    error_message = "With no Karpenter role the policy has no CheckKarpenterRole, as connect writes it."
  }
}

run "guard_reads_the_app_and_listing_registries_and_pushes_under_guard" {
  command = plan

  variables {
    app_registries     = ["210987654321.dkr.ecr.us-east-1.amazonaws.com", "123456789012.dkr.ecr.ap-south-1.amazonaws.com"]
    listing_registries = ["709825985650.dkr.ecr.ap-south-1.amazonaws.com"]
    guard_registry     = "123456789012.dkr.ecr.ap-south-1.amazonaws.com/team"
  }

  assert {
    condition     = aws_iam_role_policy.guard_registry[0].name == "ZoorikGuardRegistry-shop-95dbba81" && aws_iam_role_policy.guard_registry[0].role == "zoorik-agent-shop"
    error_message = "The policy is ZoorikGuardRegistry-<cluster>-<hash> on the agent's role."
  }

  assert {
    condition = aws_iam_role_policy.guard_registry[0].policy == trimspace(<<-EOT
      {"Statement":[{"Action":"ecr:GetAuthorizationToken","Effect":"Allow","Resource":"*","Sid":"SignInToRegistries"},{"Action":"eks:DescribeCluster","Effect":"Allow","Resource":"arn:aws:eks:ap-south-1:123456789012:cluster/shop","Sid":"ReadOwnCluster"},{"Action":["ecr:BatchGetImage","ecr:GetDownloadUrlForLayer","ecr:BatchCheckLayerAvailability"],"Effect":"Allow","Resource":["arn:aws:ecr:ap-south-1:123456789012:repository/*","arn:aws:ecr:us-east-1:210987654321:repository/*","arn:aws:ecr:ap-south-1:709825985650:repository/*"],"Sid":"ReadAppImages"},{"Action":["ecr:InitiateLayerUpload","ecr:UploadLayerPart","ecr:CompleteLayerUpload","ecr:PutImage","ecr:CreateRepository","ecr:DescribeRepositories","ecr:DescribeImages","ecr:BatchCheckLayerAvailability","ecr:BatchGetImage","ecr:GetDownloadUrlForLayer"],"Effect":"Allow","Resource":"arn:aws:ecr:ap-south-1:123456789012:repository/team/guard/*","Sid":"PushPatchedImages"}],"Version":"2012-10-17"}
    EOT
    )
    error_message = "The Guard policy is SignInToRegistries, ReadOwnCluster, ReadAppImages and PushPatchedImages, byte for byte as connect writes it."
  }
}

run "a_guard_registry_at_its_root_pushes_under_guard" {
  command = plan

  variables {
    app_registries = ["123456789012.dkr.ecr.ap-south-1.amazonaws.com"]
    guard_registry = "123456789012.dkr.ecr.ap-south-1.amazonaws.com"
  }

  assert {
    condition = aws_iam_role_policy.guard_registry[0].policy == trimspace(<<-EOT
      {"Statement":[{"Action":"ecr:GetAuthorizationToken","Effect":"Allow","Resource":"*","Sid":"SignInToRegistries"},{"Action":"eks:DescribeCluster","Effect":"Allow","Resource":"arn:aws:eks:ap-south-1:123456789012:cluster/shop","Sid":"ReadOwnCluster"},{"Action":["ecr:BatchGetImage","ecr:GetDownloadUrlForLayer","ecr:BatchCheckLayerAvailability"],"Effect":"Allow","Resource":["arn:aws:ecr:ap-south-1:123456789012:repository/*"],"Sid":"ReadAppImages"},{"Action":["ecr:InitiateLayerUpload","ecr:UploadLayerPart","ecr:CompleteLayerUpload","ecr:PutImage","ecr:CreateRepository","ecr:DescribeRepositories","ecr:DescribeImages","ecr:BatchCheckLayerAvailability","ecr:BatchGetImage","ecr:GetDownloadUrlForLayer"],"Effect":"Allow","Resource":"arn:aws:ecr:ap-south-1:123456789012:repository/guard/*","Sid":"PushPatchedImages"}],"Version":"2012-10-17"}
    EOT
    )
    error_message = "With no path, patched images go under guard/, as connect writes it."
  }
}

run "guard_without_a_registry_only_reads" {
  command = plan

  variables {
    app_registries = ["210987654321.dkr.ecr.us-east-1.amazonaws.com", "123456789012.dkr.ecr.ap-south-1.amazonaws.com"]
  }

  assert {
    condition = aws_iam_role_policy.guard_registry[0].policy == trimspace(<<-EOT
      {"Statement":[{"Action":"ecr:GetAuthorizationToken","Effect":"Allow","Resource":"*","Sid":"SignInToRegistries"},{"Action":"eks:DescribeCluster","Effect":"Allow","Resource":"arn:aws:eks:ap-south-1:123456789012:cluster/shop","Sid":"ReadOwnCluster"},{"Action":["ecr:BatchGetImage","ecr:GetDownloadUrlForLayer","ecr:BatchCheckLayerAvailability"],"Effect":"Allow","Resource":["arn:aws:ecr:ap-south-1:123456789012:repository/*","arn:aws:ecr:us-east-1:210987654321:repository/*"],"Sid":"ReadAppImages"}],"Version":"2012-10-17"}
    EOT
    )
    error_message = "With no Guard registry the role signs in and reads, as connect writes it."
  }
}

run "guard_with_no_registry_reads_its_own_cluster" {
  command = plan

  assert {
    condition = aws_iam_role_policy.guard_registry[0].policy == trimspace(<<-EOT
      {"Statement":[{"Action":"ecr:GetAuthorizationToken","Effect":"Allow","Resource":"*","Sid":"SignInToRegistries"},{"Action":"eks:DescribeCluster","Effect":"Allow","Resource":"arn:aws:eks:ap-south-1:123456789012:cluster/shop","Sid":"ReadOwnCluster"}],"Version":"2012-10-17"}
    EOT
    )
    error_message = "With no registry given, Guard's policy signs in to ECR and reads the cluster's own description, on that cluster only."
  }
}

run "guard_off_gives_no_registry_right" {
  command = plan

  variables {
    guard_enabled  = false
    app_registries = ["123456789012.dkr.ecr.ap-south-1.amazonaws.com"]
  }

  assert {
    condition     = length(aws_iam_role_policy.guard_registry) == 0
    error_message = "With Guard off the role holds no registry right."
  }

  assert {
    condition     = yamldecode(helm_release.agent[0].values[0]).guard == { enabled = false, patch = true, threats = false }
    error_message = "With Guard off the chart gets guard.enabled=false."
  }
}

run "patch_off_leaves_patch_out_of_the_chart" {
  command = plan

  variables {
    patch_enabled = false
  }

  assert {
    condition     = yamldecode(helm_release.agent[0].values[0]).guard == { enabled = true, patch = false, threats = false }
    error_message = "With Patch off the chart gets guard.patch=false."
  }
}

run "node_optimization_off_leaves_live_migration_out_of_the_chart" {
  command = plan

  variables {
    node_optimization = false
  }

  assert {
    condition     = yamldecode(helm_release.agent[0].values[0]).nodeOptimization == false
    error_message = "With Node optimization off the chart gets nodeOptimization=false, so it leaves live migration out."
  }
}

run "chart_is_pinned_and_gets_guard_values_with_no_token_in_the_plan" {
  command = plan

  assert {
    condition = (helm_release.agent[0].chart == "oci://ghcr.io/getzoorik/charts/coral-agent" &&
      helm_release.agent[0].version == var.chart_version &&
      helm_release.agent[0].name == "coral-agent" &&
      helm_release.agent[0].namespace == "default" &&
      helm_release.agent[0].wait == true &&
    helm_release.agent[0].timeout == 600)
    error_message = "The chart is coral-agent from GHCR at the default chart_version, waited on for up to 600 seconds."
  }

  assert {
    condition = yamldecode(helm_release.agent[0].values[0]) == {
      controlPlaneUrl   = "https://app.zoorik.com"
      clusterName       = "shop"
      clusterResourceId = "arn:aws:eks:ap-south-1:123456789012:cluster/shop"
      installedBy       = "terraform"
      serviceAccount    = { annotations = {} }
      guard             = { enabled = true, patch = true, threats = false }
    }
    error_message = "With Pod Identity the chart gets the control plane, the cluster, installedBy=terraform, Guard and Patch on, no role annotation, and no nodeOptimization, which the chart takes as on."
  }

  assert {
    condition     = helm_release.agent[0].set_wo == null && helm_release.agent[0].set_wo_revision == 1
    error_message = "The token reaches the chart only through the write-only set_wo, so the plan holds none of it."
  }

  assert {
    condition     = !strcontains(helm_release.agent[0].values[0], "zoorik_v1_")
    error_message = "The token is in no chart value Terraform keeps."
  }
}

run "irsa_trusts_the_clusters_oidc_provider_and_annotates_the_chart" {
  command = plan

  variables {
    irsa_oidc_issuer_url = "https://oidc.eks.ap-south-1.amazonaws.com/id/0123456789ABCDEF0123456789ABCDEF"
  }

  assert {
    condition = aws_iam_role.agent.assume_role_policy == trimspace(<<-EOT
      {"Statement":[{"Action":"sts:AssumeRoleWithWebIdentity","Condition":{"StringEquals":{"oidc.eks.ap-south-1.amazonaws.com/id/0123456789ABCDEF0123456789ABCDEF:aud":"sts.amazonaws.com","oidc.eks.ap-south-1.amazonaws.com/id/0123456789ABCDEF0123456789ABCDEF:sub":"system:serviceaccount:zoorik-agent:zoorik-agent"}},"Effect":"Allow","Principal":{"Federated":"arn:aws:iam::123456789012:oidc-provider/oidc.eks.ap-south-1.amazonaws.com/id/0123456789ABCDEF0123456789ABCDEF"}}],"Version":"2012-10-17"}
    EOT
    )
    error_message = "With IRSA the role trusts only zoorik-agent/zoorik-agent through the cluster's IAM OIDC provider, a trust connect accepts as the agent's own."
  }

  assert {
    condition     = length(aws_eks_pod_identity_association.agent) == 0
    error_message = "With IRSA there is no Pod Identity association."
  }

  assert {
    condition     = yamldecode(helm_release.agent[0].values[0]).serviceAccount == { annotations = { "eks.amazonaws.com/role-arn" = "arn:aws:iam::123456789012:role/zoorik-agent-shop" } }
    error_message = "With IRSA the chart gets the role annotation."
  }
}

run "the_paid_add_on_gets_one_irsa_role_with_the_metering_right" {
  command = plan

  variables {
    irsa_oidc_issuer_url = "https://oidc.eks.ap-south-1.amazonaws.com/id/0123456789ABCDEF0123456789ABCDEF"
    marketplace_metering = true
    chart_install        = false
    connect_token        = null
    app_registries       = ["123456789012.dkr.ecr.ap-south-1.amazonaws.com"]
    listing_registries   = ["709825985650.dkr.ecr.ap-south-1.amazonaws.com"]
  }

  assert {
    condition = (length(aws_iam_role_policy_attachment.metering) == 1 &&
      aws_iam_role_policy_attachment.metering[0].policy_arn == "arn:aws:iam::aws:policy/AWSMarketplaceMeteringFullAccess" &&
    aws_iam_role_policy_attachment.metering[0].role == "zoorik-agent-shop")
    error_message = "The paid add-on's role holds AWSMarketplaceMeteringFullAccess."
  }

  assert {
    condition     = length(helm_release.agent) == 0 && length(aws_eks_pod_identity_association.agent) == 0 && length(aws_iam_role_policy.guard_registry) == 1
    error_message = "The add-on installs the chart; the module makes the role, node removal and Guard's rights, and no association."
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::123456789012:role/zoorik-agent-shop"
    error_message = "role_arn is the role to give the add-on."
  }
}

run "the_free_add_on_gets_its_role_through_pod_identity" {
  command = plan

  variables {
    chart_install      = false
    connect_token      = null
    pod_identity_agent = true
  }

  assert {
    condition     = length(helm_release.agent) == 0 && length(aws_eks_pod_identity_association.agent) == 1 && length(aws_iam_role_policy_attachment.metering) == 0
    error_message = "For the free add-on the module makes the role and its association, and installs no chart."
  }

  assert {
    condition = (aws_eks_addon.pod_identity_agent[0].addon_name == "eks-pod-identity-agent" &&
      aws_eks_addon.pod_identity_agent[0].cluster_name == "shop" &&
    aws_eks_addon.pod_identity_agent[0].tags == tomap({ zoorik-cluster = "arn:aws:eks:ap-south-1:123456789012:cluster/shop", zoorik-created-by = "terraform" }))
    error_message = "Asked, the module adds the eks-pod-identity-agent add-on, tagged as made by Terraform."
  }
}

run "a_long_cluster_name_is_cut_as_connect_cuts_it" {
  command = plan

  override_data {
    target = data.aws_eks_cluster.this
    values = {
      arn            = "arn:aws:eks:ap-south-1:123456789012:cluster/a-very-long-cluster-name-that-goes-past-the-role-limit-of-iam"
      role_arn       = "arn:aws:iam::123456789012:role/shop-cluster-role"
      compute_config = []
    }
  }

  variables {
    cluster_name   = "a-very-long-cluster-name-that-goes-past-the-role-limit-of-iam"
    app_registries = ["123456789012.dkr.ecr.ap-south-1.amazonaws.com"]
  }

  assert {
    condition = (aws_iam_role.agent.name == "zoorik-agent-a-very-long-cluster-name-that-goes-past-th-2247d11f" &&
      aws_iam_role_policy.node_removal.name == "ZoorikNodeRemoval-a-very-long-cluster-name-that-goes-past-the-role-limit-of-iam-e4270d24" &&
    aws_iam_role_policy.guard_registry[0].name == "ZoorikGuardRegistry-a-very-long-cluster-name-that-goes-past-the-role-limit-of-iam-e4270d24")
    error_message = "The role and policy names are cut as connect cuts them."
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.node_removal.policy).Statement[3].Resource == ["arn:aws:iam::123456789012:role/KarpenterControllerRole-a-very-long-cluster-name-that-g-2247d11f"]
    error_message = "The Karpenter role name is cut as connect cuts it."
  }
}

run "a_100_character_cluster_name_is_cut_as_connect_cuts_it" {
  command = plan

  override_data {
    target = data.aws_eks_cluster.this
    values = {
      arn            = "arn:aws:eks:ap-south-1:123456789012:cluster/shop-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
      role_arn       = "arn:aws:iam::123456789012:role/shop-cluster-role"
      compute_config = []
    }
  }

  variables {
    cluster_name = "shop-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  assert {
    condition = (aws_iam_role.agent.name == "zoorik-agent-shop-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-a6a17c87" &&
      aws_iam_role_policy.node_removal.name == "ZoorikNodeRemoval-shop-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-dc13e9a5" &&
    aws_iam_role_policy.guard_registry[0].name == "ZoorikGuardRegistry-shop-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-b9fb68e0")
    error_message = "At 100 characters the role is cut to 64 and the Guard policy to 128, as connect cuts them."
  }

  assert {
    condition     = length(aws_iam_role_policy.guard_registry[0].name) == 128
    error_message = "The Guard policy name is 128 characters, IAM's limit."
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.node_removal.policy).Statement[3].Resource == ["arn:aws:iam::123456789012:role/KarpenterControllerRole-shop-aaaaaaaaaaaaaaaaaaaaaaaaaa-a6a17c87"]
    error_message = "The Karpenter role name is cut to 64, as connect cuts it."
  }
}

run "connect_token_revision_is_the_write_only_revision" {
  command = plan

  variables {
    connect_token_revision = 2
  }

  assert {
    condition     = helm_release.agent[0].set_wo_revision == 2
    error_message = "connect_token_revision is the write-only value's revision."
  }
}

run "threats_on_reaches_the_chart_with_guard" {
  command = plan

  variables {
    threats_enabled = true
  }

  assert {
    condition     = yamldecode(helm_release.agent[0].values[0]).guard == { enabled = true, patch = true, threats = true }
    error_message = "With Threats on the chart gets guard.enabled=true and guard.threats=true."
  }
}
