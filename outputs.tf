output "role_arn" {
  description = "ARN of the agent's role: the paid EKS add-on's service account role, or the chart's eks.amazonaws.com/role-arn annotation with IRSA. With EKS Pod Identity the association hands it to the agent."
  value       = aws_iam_role.agent.arn
}
