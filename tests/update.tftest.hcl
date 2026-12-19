mock_provider "aws" {
  override_data {
    target = data.aws_eks_cluster.this
    values = {
      arn            = "arn:aws:eks:ap-south-1:123456789012:cluster/shop"
      role_arn       = "arn:aws:iam::123456789012:role/shop-cluster-role"
      compute_config = []
    }
  }

  override_resource {
    target = aws_iam_role.agent
    values = {
      arn = "arn:aws:iam::123456789012:role/zoorik-agent-shop"
    }
  }
}

mock_provider "helm" {}

variables {
  cluster_name  = "shop"
  connect_token = "zoorik_v1_AAAAAAAAAAAAAAAAAAAAAA_BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"
}

run "install" {
  command = apply

  assert {
    condition     = helm_release.agent[0].set_wo_revision == 1 && helm_release.agent[0].set_wo == null
    error_message = "The install sends the token write-only, at revision 1, and keeps none of it."
  }
}

run "a_later_change_raises_the_revision_to_send_the_token_again" {
  command = plan

  variables {
    chart_version          = "20270101.000000.0"
    connect_token_revision = 2
  }

  assert {
    condition     = helm_release.agent[0].version == "20270101.000000.0" && helm_release.agent[0].set_wo_revision == 2
    error_message = "The upgrade carries a revision above the installed 1, so the provider sends the token again."
  }

  assert {
    condition     = helm_release.agent[0].set_wo == null
    error_message = "The token sent again stays out of the plan."
  }
}
