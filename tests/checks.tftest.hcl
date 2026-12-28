mock_provider "aws" {
  source = "./tests/mocks"
}

mock_provider "helm" {}

variables {
  cluster_name   = "shop"
  connect_token  = "zoorik_v1_AAAAAAAAAAAAAAAAAAAAAA_BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"
  app_registries = ["123456789012.dkr.ecr.ap-south-1.amazonaws.com", "210987654321.dkr.ecr.us-east-1.amazonaws.com"]
  guard_registry = "123456789012.dkr.ecr.ap-south-1.amazonaws.com"
}

run "a_guard_registry_of_another_cloud_stops_the_plan" {
  command = plan

  variables {
    guard_registry = "shopacr.azurecr.io"
  }

  expect_failures = [var.guard_registry]
}

run "a_guard_registry_outside_the_app_registries_stops_the_plan" {
  command = plan

  variables {
    guard_registry = "123456789012.dkr.ecr.eu-west-1.amazonaws.com/team"
  }

  expect_failures = [var.guard_registry]
}

run "a_guard_registry_with_guard_off_stops_the_plan" {
  command = plan

  variables {
    guard_enabled = false
  }

  expect_failures = [var.guard_registry]
}

run "a_guard_registry_with_patch_off_stops_the_plan" {
  command = plan

  variables {
    patch_enabled = false
  }

  expect_failures = [var.guard_registry]
}

run "an_irsa_issuer_with_a_trailing_slash_stops_the_plan" {
  command = plan

  variables {
    irsa_oidc_issuer_url = "https://oidc.eks.ap-south-1.amazonaws.com/id/0123456789ABCDEF0123456789ABCDEF/"
  }

  expect_failures = [var.irsa_oidc_issuer_url]
}

run "an_irsa_issuer_without_https_stops_the_plan" {
  command = plan

  variables {
    irsa_oidc_issuer_url = "oidc.eks.ap-south-1.amazonaws.com/id/0123456789ABCDEF0123456789ABCDEF"
  }

  expect_failures = [var.irsa_oidc_issuer_url]
}

run "a_guard_registry_of_another_account_stops_the_plan" {
  command = plan

  variables {
    guard_registry = "210987654321.dkr.ecr.us-east-1.amazonaws.com"
  }

  expect_failures = [data.aws_eks_cluster.this]
}

run "an_app_registry_with_a_path_stops_the_plan" {
  command = plan

  variables {
    app_registries = ["123456789012.dkr.ecr.ap-south-1.amazonaws.com/team"]
    guard_registry = null
  }

  expect_failures = [var.app_registries]
}

run "a_listing_registry_that_is_not_ecr_stops_the_plan" {
  command = plan

  variables {
    listing_registries = ["public.ecr.aws"]
  }

  expect_failures = [var.listing_registries]
}

run "a_karpenter_role_that_is_not_a_role_arn_stops_the_plan" {
  command = plan

  variables {
    karpenter_role_arns = ["KarpenterControllerRole-shop"]
  }

  expect_failures = [var.karpenter_role_arns]
}

run "metering_without_irsa_stops_the_plan" {
  command = plan

  variables {
    marketplace_metering = true
  }

  expect_failures = [var.marketplace_metering]
}

run "without_a_token_only_the_chart_install_stops_the_plan" {
  command = plan

  variables {
    connect_token = null
  }

  expect_failures = [helm_release.agent]
}

run "a_token_that_is_not_a_connect_token_stops_the_plan" {
  command = plan

  variables {
    connect_token = "not-a-token"
  }

  expect_failures = [var.connect_token]
}

run "a_token_revision_below_one_stops_the_plan" {
  command = plan

  variables {
    connect_token_revision = 0
  }

  expect_failures = [var.connect_token_revision]
}

run "a_control_plane_with_a_path_stops_the_plan" {
  command = plan

  variables {
    control_plane_url = "https://app.zoorik.com/"
  }

  expect_failures = [var.control_plane_url]
}

run "threats_with_guard_off_stops_the_plan" {
  command = plan

  variables {
    guard_enabled   = false
    guard_registry  = null
    threats_enabled = true
  }

  expect_failures = [var.threats_enabled]
}
