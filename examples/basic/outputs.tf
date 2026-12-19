output "agent_role_arn" {
  description = "ARN of the agent's role, handed to it by EKS Pod Identity."
  value       = module.zoorik_coral.role_arn
}
