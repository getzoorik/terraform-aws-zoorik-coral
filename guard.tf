locals {
  ecr_host        = "^([0-9]{12})\\.dkr\\.ecr\\.([a-z0-9-]+)\\.amazonaws\\.com(\\.cn)?$"
  guard_target    = var.guard_registry == null ? null : trim(lower(trimspace(var.guard_registry)), "/")
  guard_host      = local.guard_target == null ? null : split("/", local.guard_target)[0]
  guard_path      = local.guard_target == null ? "" : trimprefix(trimprefix(local.guard_target, local.guard_host), "/")
  guard_account   = local.guard_host == null ? null : regex(local.ecr_host, local.guard_host)[0]
  guard_prefix    = local.guard_path == "" ? "guard/*" : "${local.guard_path}/guard/*"
  read_registries = sort(distinct(concat(var.app_registries, var.listing_registries)))
  guard_policy    = "${var.cluster_name}-${substr(sha256(lower(local.cluster_arn)), 0, 8)}"

  guard_statements = [for statement in [
    {
      Sid      = "SignInToRegistries"
      Effect   = "Allow"
      Action   = "ecr:GetAuthorizationToken"
      Resource = "*"
    },
    {
      Sid      = "ReadOwnCluster"
      Effect   = "Allow"
      Action   = "eks:DescribeCluster"
      Resource = local.cluster_arn
    },
    length(local.read_registries) > 0 ? {
      Sid      = "ReadAppImages"
      Effect   = "Allow"
      Action   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"]
      Resource = [for host in local.read_registries : "arn:${local.partition}:ecr:${regex(local.ecr_host, host)[1]}:${regex(local.ecr_host, host)[0]}:repository/*"]
    } : null,
    local.guard_host != null ? {
      Sid    = "PushPatchedImages"
      Effect = "Allow"
      Action = [
        "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:CreateRepository",
        "ecr:DescribeRepositories", "ecr:DescribeImages", "ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer",
      ]
      Resource = "arn:${local.partition}:ecr:${regex(local.ecr_host, local.guard_host)[1]}:${local.guard_account}:repository/${local.guard_prefix}"
    } : null,
  ] : statement if statement != null]
}

resource "aws_iam_role_policy" "guard_registry" {
  count = var.guard_enabled ? 1 : 0
  name  = length("ZoorikGuardRegistry-${local.guard_policy}") <= 128 ? "ZoorikGuardRegistry-${local.guard_policy}" : "ZoorikGuardRegistry-${substr(local.guard_policy, 0, 99)}-${substr(sha256(local.guard_policy), 0, 8)}"
  role  = aws_iam_role.agent.name
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.guard_statements
  })
}
