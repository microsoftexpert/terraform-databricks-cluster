# SCOPE.md — terraform-databricks-cluster

## Design intent
Provisions a single Databricks compute cluster with its attached library dependencies as one unit,
so a cluster is never created without its required libraries already declared, and library drift is
caught at plan time rather than discovered at job-run time.

## In scope
- `databricks_cluster.this` (single, keystone)
- `databricks_library.this` (for_each over `var.libraries`, keyed by library identifier)

## Out of scope / consumed by id
- `policy_id` — owned by `terraform-databricks-cluster-policy`, consumed here only by reference.
- `instance_pool_id` — owned by `terraform-databricks-instance-pool`, consumed here only by reference.

## Consumes
| Input | Type | Source module |
|---|---|---|
| `policy_id` | `optional(string)` | `terraform-databricks-cluster-policy` output `id` |
| `instance_pool_id` | `optional(string)` | `terraform-databricks-instance-pool` output `id` |

## 🔑 Required Databricks Permissions & Scopes
- Workspace-level: cluster creation permission (`CAN_MANAGE` at the workspace level, or the
  unrestricted cluster-creation entitlement, depending on the workspace's cluster-creation policy
  configuration — sourced from Databricks' access-control documentation for clusters, not the raw
  provider schema, which does not encode permission requirements).
- If `policy_id` is set: `CAN_USE` on the referenced cluster policy.
- Attaching a `databricks_library` requires the same cluster-management permission as the parent
  cluster; the provider does not expose a separate library-level permission.

## Databricks Prerequisites
- Workspace-level provider context (not account-level) — `databricks_cluster` and `databricks_library`
  are both workspace-plane resources per the live schema.
- If `instance_pool_id` is set, the referenced pool must already exist in the same workspace.
- If `policy_id` is set, the referenced cluster policy must already exist in the same workspace.

## Emits
| Output | Description | Consumed by |
|---|---|---|
| `id` | Cluster ID (`databricks_cluster.this.id`) | `terraform-databricks-job` (task cluster targeting), `terraform-databricks-permissions` |
| `library_ids` | Map of library key → `databricks_library.this[key].id` | Auditing / drift-detection tooling |

## Provider gotchas
- The live schema (`schema.json`, provider `~> 1.117.0`) exposes **two** ways to attach libraries to
  a cluster: an inline `library` nested block directly on `databricks_cluster` (`nesting_mode: set`),
  and a fully separate `databricks_library` resource type keyed by `cluster_id`. This module
  deliberately uses the separate `databricks_library` resource via `for_each`, per this library's
  keystone/for_each discipline — the inline block cannot be keyed by a stable identifier the way a
  separate resource can, and mixing both in the same module would create two divergent ways to attach
  the same library. Document this choice in Design decisions, not just here.
- `databricks_library`'s `jar` argument is a plain **string attribute** in this pinned provider
  version (`~> 1.117.0`), not a nested block — confirmed directly against `schema.json`. Do not model
  it as a `dynamic "jar"` block; it is `jar = each.value.jar_path` (or similar) at the attribute level.
  `pypi`, `maven`, and `cran` remain nested blocks (`max_items = 1` each) and do need `dynamic` blocks.
- `terraform providers schema -json` does not surface ForceNew/"requires replace" metadata — that
  information lives only in the provider's own documentation and SDK, not in the schema dump. Any
  force-new claim about `node_type_id`, `spark_version`, or similar cluster arguments in this module's
  README/Architecture Notes must cite the provider docs explicitly rather than the schema.json file,
  and should be re-verified at authoring time rather than assumed from this SCOPE.md.
- `autoscale` and `num_workers` are mutually exclusive at the API level, but this module does not
  enforce that via a hard `validation {}` block — a cluster policy can legitimately supply sizing,
  making both variables absent valid.
- `custom_tags` (map(string)) and `spark_conf` (map(string)) are both confirmed top-level optional
  attributes on `databricks_cluster` in the live schema — the module exposes both as typed escape
  hatches per this library's catalog notes, rather than inventing a single generic "tags" variable that
  the provider doesn't otherwise support as a universal tail.
- **Correction found during initial authoring (confirmed against the live provider schema for `databricks_cluster`)**: this library's
  Secure-by-default convention previously named the `data_security_mode` opt-out values as `"SINGLE_USER"` or
  `"LEGACY_SINGLE_USER_STANDARD"`. `LEGACY_SINGLE_USER_STANDARD` does not exist anywhere in the live
  provider schema or docs for `~> 1.117.0` — the real legacy enum values are `LEGACY_PASSTHROUGH` and
  `LEGACY_TABLE_ACL` (plus `NONE`/`NO_ISOLATION` for security-disabled/no-isolation clusters). This
  module's `variables.tf` validates against the confirmed live values, not that convention's
  literal string — flagged here as a correction candidate rather than silently diverging.
- `node_type_id` is Required by the API **unless** `instance_pool_id` is set (or a referenced
  `policy_id` presets it) — confirmed in the live provider docs' argument reference ("Required -
  optional if instance_pool_id is given"). This module types `node_type_id` as `optional(string)`
  rather than hard-validating the either/or relationship, for the same policy-driven-defaults
  reasoning as the `autoscale`/`num_workers` precedence rule.
- `autotermination_minutes` accepts `0` (disable) or an integer strictly between `10` and `10000`
  per the live provider docs — this module validates that exact range via `validation {}`, since the
  type system can't express a bounded numeric range natively.
- `databricks_library` requires **exactly one** of `jar`, `whl`, `requirements`, `pypi`, `maven`, or
  `cran` per entry (confirmed in the live provider docs: "It's possible to set only one type of
  library within one resource. Otherwise, the plan will fail with an error."). This module enforces
  "exactly one" via a `validation {}` block on `var.libraries` rather than letting a
  multi-type/zero-type entry reach `terraform plan` against a live workspace only to fail there.
- `databricks_library` import is **not currently supported** per the live provider docs — a fact
  worth surfacing in the module's Troubleshooting table, since a caller attempting
  `terraform import` on a library resource will hit a hard provider-level wall, not a usage error.
- `cluster_name` is Optional in the live schema (an unnamed cluster is a valid API call), but this
  module requires it as a non-empty string — a deliberate house decision (an unlabeled cluster is
  not auditable), not a schema fact. Documented as a design decision below, not a provider gotcha.

## Design decisions
Kept `databricks_library` as a for_each child rather than a separate standalone module, because a
cluster's library set has no independent lifecycle or identity outside its parent cluster — a library
attachment cannot exist without a cluster to attach to, which is the defining trait of a for_each
child rather than a sibling module. Chose the separate `databricks_library` resource over the cluster
resource's inline `library` block for the same reason this library's conventions mandate `for_each` over `count`
everywhere else in this library: a keyed map of separate resources survives a library being removed
from the middle of the set without re-indexing every other library, which an inline `dynamic "library"`
block driven by a list would not guarantee as cleanly.

Made `cluster_name` a required, non-empty string at this module's boundary even though the provider
schema itself treats it as Optional — an anonymous cluster defeats cost-attribution and audit
requirements this library operates under, and the one-line stricter-than-schema requirement costs a
caller nothing since every real cluster needs a name in practice anyway.
