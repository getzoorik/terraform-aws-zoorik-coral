<p align="center">
  <img alt="Zoorik. Unified Kubernetes Infrastructure Optimization." src=".github/brand/zoorik-banner-2560x640.jpg" width="100%">
</p>

# terraform-aws-zoorik-coral

Installs Coral, with Guard, on one EKS cluster in one `terraform apply`. The module makes the agent's IAM role and gives it every right `zoorikctl cluster connect` gives it, with the same names and the same policy documents, then installs the coral-agent chart.

```hcl
module "zoorik_coral" {
  source  = "getzoorik/zoorik-coral/aws"
  version = "~> 0.3"

  cluster_name   = aws_eks_cluster.shop.name
  connect_token  = var.connect_token
  guard_registry = "123456789012.dkr.ecr.ap-south-1.amazonaws.com"
  app_registries = ["123456789012.dkr.ecr.ap-south-1.amazonaws.com", "210987654321.dkr.ecr.us-east-1.amazonaws.com"]
}
```

That call plans the role, its Pod Identity association, node removal, read on its own cluster and on both registries, push under `guard/` in the first, and the chart. Pick the first registry in Coral's console after the apply, and Patch turns on once the agent may push there. `examples/basic` also configures the two providers.

## What it makes

1. The IAM role `zoorik-agent-<cluster>`, cut to 64 characters as zoorikctl cuts it, tagged `zoorik-cluster=<cluster ARN>` and `zoorik-created-by=terraform`. Only EKS Pod Identity may assume it, and only for `zoorik-agent/zoorik-agent` on this cluster: the trust checks the session tags. With `irsa_oidc_issuer_url` set, it trusts that service account through the cluster's IAM OIDC provider instead.
2. The inline policy `ZoorikNodeRemoval-<cluster>-<hash>`. It describes Auto Scaling groups, instances and their EBS volumes; reads the instance types on offer, the zones, spot placement scores and the region's vCPU quotas; simulates its own policy and that of the role that starts the machines; and terminates instances only in this cluster's groups, those tagged `kubernetes.io/cluster/<cluster>=owned` or `eks:cluster-name=<cluster>`. It cannot launch a machine or change a group's sizes. The role that starts the machines is the cluster role on EKS Auto Mode, else `karpenter_role_arns`, else `KarpenterControllerRole-<cluster>`, the one connect creates.
3. With Guard on, the inline policy `ZoorikGuardRegistry-<cluster>-<hash>`. It signs in to ECR (`SignInToRegistries`), describes this cluster only (`ReadOwnCluster`), reads each of `app_registries` and `listing_registries` (`ReadAppImages`), and pushes patched images under `guard/` in the Guard registry, or `<path>/guard/` when the registry names a path (`PushPatchedImages`). It cannot delete an image or a repository.
4. The EKS Pod Identity association for `zoorik-agent/zoorik-agent`, unless IRSA.
5. When asked: the `eks-pod-identity-agent` add-on, and `AWSMarketplaceMeteringFullAccess` on the role.
6. Last, unless `chart_install = false`: the coral-agent chart from `oci://ghcr.io/getzoorik/charts/coral-agent`, release `coral-agent` in namespace `default`, at `chart_version`. It sets `controlPlaneUrl`, `clusterName`, `clusterResourceId`, `installedBy=terraform`, `guard.enabled`, `guard.patch`, `guard.threats`, `nodeOptimization=false` while `node_optimization` is false, and, with IRSA, the annotation `eks.amazonaws.com/role-arn`, and passes the token write-only. The apply waits up to 10 minutes for the agent, at least 2, and fails with Helm's error if the agent is not ready.

## Before you apply

- Terraform 1.11 or later.
- The aws provider pointed at the cluster's account and region, and the helm provider pointed at the cluster, as in `examples/basic`. The module configures neither.
- For EKS Pod Identity, the `eks-pod-identity-agent` add-on, unless EKS Auto Mode is on. `pod_identity_agent = true` adds it.
- For IRSA, the cluster's IAM OIDC provider.

## What stops the plan

Before any change, the plan stops with the reason when:

- the Guard registry is set with Guard off;
- the Guard registry is set with Patch off;
- the Guard registry is not an ECR registry;
- the Guard registry is not one of `app_registries`;
- the Guard registry is in another account than the cluster;
- `marketplace_metering` is set without IRSA;
- `app_registries`, `listing_registries`, `karpenter_role_arns`, `irsa_oidc_issuer_url`, `connect_token` or `control_plane_url` is not in its form;
- the chart is to be installed with no token.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `cluster_name` | string | | The EKS cluster's name. |
| `connect_token` | string | `null` | The connect token from the Connect dialog. Sensitive and ephemeral. Needed when `chart_install` is true. |
| `connect_token_revision` | number | `1` | Raise it by one with each new `connect_token`. |
| `node_optimization` | bool | `true` | Installs live migration, which Node optimization uses to move a pod without a restart: the privileged DaemonSet `zoorik-lm-daemon` on each Linux node. `false` when Node optimization is off in the Connect dialog. |
| `guard_enabled` | bool | `true` | Installs Guard and gives the role its registry rights. |
| `guard_registry` | string | `null` | The registry Guard pushes patched images to, `<account>.dkr.ecr.<region>.amazonaws.com[/path]`. One of `app_registries`, in the cluster's account. |
| `patch_enabled` | bool | `true` | With Guard, installs Patch, whose BuildKit runs privileged in `zoorik-guard`. `false` scans only, and needs `guard_registry` left out. |
| `threats_enabled` | bool | `false` | Runs Threats with Guard: a sensor on each Linux node that shows an attack while it happens. |
| `app_registries` | list(string) | `[]` | The ECR registries the apps pull from. |
| `listing_registries` | list(string) | `[]` | The EKS add-on's AWS Marketplace ECR registry in the cluster's region, where its images and Guard's helpers come from. |
| `chart_install` | bool | `true` | Installs the chart. `false` when the EKS add-on installs it. |
| `chart_version` | string | the Zoorik release's chart | The coral-agent chart version. See [The chart version](#the-chart-version). |
| `control_plane_url` | string | `https://app.zoorik.com` | The control plane origin the console names. |
| `irsa_oidc_issuer_url` | string | `null` | The cluster's OIDC issuer URL, `https://` and no trailing slash. Set it to use IRSA instead of EKS Pod Identity. |
| `pod_identity_agent` | bool | `false` | Adds the `eks-pod-identity-agent` add-on. |
| `karpenter_role_arns` | list(string) | `null` | The roles your own Karpenter controllers run as. Null means `KarpenterControllerRole-<cluster>`. Not read on EKS Auto Mode. |
| `marketplace_metering` | bool | `false` | Attaches `AWSMarketplaceMeteringFullAccess`, for the paid EKS add-on. IRSA only. |
| `role_name` | string | `null` | Overrides the role name. A second cluster with the same name in this account uses `zoorik-agent-<cluster>-<region>`, the name zoorikctl picks then. |

## Outputs

| Name | Description |
|---|---|
| `role_arn` | The ARN of the agent's role. |

## The chart version

Each Zoorik release publishes a new patch version of this module whose `chart_version` default is that release's coral-agent chart, the one Zoorik runs in production. Taking a new module version upgrades the chart, so raise `connect_token_revision` with it. The values the module sets, `installedBy`, `guard.enabled`, `guard.patch` and `guard.threats`, need chart `20261224.162850.0` or later. `node_optimization = false` sets `nodeOptimization`, which needs a chart newer than `20261228.155415.0`: an older chart refuses the value.

## The connect token

A token works once, within an hour of being issued. The module hands it to the chart through Helm's write-only `set_wo`, so neither the plan nor the state holds it. Declare the variable you pass it from as `ephemeral = true`, as `examples/basic` does.

The release gets the token only when `connect_token_revision` rises, and the chart needs it on every change. So any later change to the release, such as a new `chart_version`, needs `connect_token_revision` raised by one with a token passed: the same token works, as the agent keeps its own credential after the first connect, and a new one connects the cluster again.

## With the EKS add-on

The add-on installs the chart itself and cannot make IAM rights, so apply the module first, with `chart_install = false`. Put the add-on's AWS Marketplace ECR registry in the cluster's region, where its images come from, in `listing_registries`: for example `709825985650.dkr.ecr.us-east-1.amazonaws.com` in us-east-1. `connect_token` is then not needed.

- Paid add-on: set `irsa_oidc_issuer_url` and `marketplace_metering = true`. The one role holds the metering right, node removal and Guard's rights. Give the `role_arn` output to the add-on as its service account role (`--service-account-role-arn`).
- Free add-on: leave IRSA off. The module's Pod Identity association hands the agent its role, and the add-on is given no role.

## Running the machines

Coral sizes pods from the first apply. To run the machines too, run `zoorikctl cluster connect` once, which needs your AWS credentials. Connect checks the cluster, then:

- turns Karpenter on, unless EKS Auto Mode runs it;
- sets the minimum size of each node group and Auto Scaling group to 0; a node group that runs Karpenter keeps its minimum;
- scales the cluster autoscaler to 0 and from then on refuses one with replicas, so a cluster autoscaler your code deploys must go;
- on EKS Auto Mode, switches off the built-in NodePools. EKS takes the node role out with the last one.

Coral then empties the groups onto its NodePool `zoorik`, one machine at a time, and each machine it removes lowers its group's desired size.

If Terraform manages the cluster, ignore those changes, or each apply undoes them. One line on the cluster for the built-in NodePools, and one on each group for its sizes:

```hcl
resource "aws_eks_cluster" "shop" {
  # ...

  lifecycle {
    ignore_changes = [compute_config[0].node_pools, compute_config[0].node_role_arn]
  }
}

resource "aws_eks_node_group" "apps" {
  # ...

  lifecycle {
    ignore_changes = [scaling_config[0].min_size, scaling_config[0].desired_size]
  }
}

resource "aws_autoscaling_group" "apps" {
  # ...

  lifecycle {
    ignore_changes = [min_size, desired_capacity]
  }
}
```

Connect also tags the node subnets and the cluster security group `karpenter.sh/discovery=<cluster>`, and may switch the cluster's authentication mode to `API_AND_CONFIG_MAP`. Code that manages those tags or that mode must allow them.

## Removing Coral

Run `zoorikctl cluster disconnect --kube-context <context>`, then `terraform destroy`, which needs no `connect_token`. Disconnect tells Zoorik, moves your apps off the machines Coral added, hands back what Coral changed, and uninstalls the chart last. Never destroy first: it deletes the agent's key, so Zoorik is never told and Coral's changes and machines stay behind. Patched images stay in your registry.

---

<p align="center"><sub><a href="https://zoorik.com">zoorik.com</a> · <a href="https://zoorik.com/docs">Docs</a> · <a href="https://zoorik.com/security">Security</a> · <a href="https://github.com/getzoorik">Zoorik on GitHub</a></sub></p>
<p align="center"><sub>The Zoorik name and logo belong to Zoorik Private Limited.</sub></p>
