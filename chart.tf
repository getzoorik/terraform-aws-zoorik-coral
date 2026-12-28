resource "helm_release" "agent" {
  count     = var.chart_install ? 1 : 0
  name      = "coral-agent"
  namespace = "default"
  chart     = "oci://ghcr.io/getzoorik/charts/coral-agent"
  version   = var.chart_version
  wait      = true
  timeout   = 600

  values = [yamlencode(merge({
    controlPlaneUrl   = var.control_plane_url
    clusterName       = var.cluster_name
    clusterResourceId = local.cluster_arn
    installedBy       = "terraform"
    serviceAccount    = { annotations = local.irsa ? { "eks.amazonaws.com/role-arn" = aws_iam_role.agent.arn } : {} }
    guard             = { enabled = var.guard_enabled, patch = var.patch_enabled, threats = var.threats_enabled }
  }, var.node_optimization ? {} : { nodeOptimization = false }))]

  set_wo          = [{ name = "connectToken.value", value = var.connect_token }]
  set_wo_revision = var.connect_token_revision

  lifecycle {
    precondition {
      condition     = var.connect_token != null
      error_message = "connect_token is needed to install the chart: copy one from the Connect dialog in the Zoorik console, or set chart_install = false."
    }
  }

  depends_on = [
    aws_iam_role_policy.node_removal,
    aws_iam_role_policy.guard_registry,
    aws_iam_role_policy_attachment.metering,
    aws_eks_addon.pod_identity_agent,
    aws_eks_pod_identity_association.agent,
  ]
}
