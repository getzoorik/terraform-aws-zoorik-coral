override_data {
  target = data.aws_eks_cluster.this
  values = {
    arn            = "arn:aws:eks:ap-south-1:123456789012:cluster/shop"
    role_arn       = "arn:aws:iam::123456789012:role/shop-cluster-role"
    compute_config = []
  }
}

override_resource {
  target          = aws_iam_role.agent
  override_during = plan
  values = {
    arn = "arn:aws:iam::123456789012:role/zoorik-agent-shop"
  }
}
