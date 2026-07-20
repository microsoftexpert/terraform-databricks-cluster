variable "cluster_name" {
 type = string
 description = <<-DESCRIPTION
 Name of the cluster. The live provider schema marks `cluster_name` Optional (an unnamed
 cluster is a valid API call), but this module requires it — an unlabeled cluster is not
 auditable in a regulated environment, and every cost/usage report keys off this field.
 DESCRIPTION

 validation {
 condition = length(var.cluster_name) > 0
 error_message = "cluster_name must not be empty."
 }
}

variable "spark_version" {
 type = string
 description = <<-DESCRIPTION
 Databricks Runtime version id for this cluster (e.g. `15.4.x-scala2.12`). Any value returned
 by the `databricks_spark_version` data source is valid. Required by the provider — there is no
 default this module can safely apply on the caller's behalf.
 DESCRIPTION

 validation {
 condition = length(var.spark_version) > 0
 error_message = "spark_version must not be empty."
 }
}

variable "node_type_id" {
 type = string
 default = null
 description = <<-DESCRIPTION
 Node type id (e.g. `Standard_DS3_v2`) for both driver and worker nodes. Required by the
 Databricks API **unless** `instance_pool_id` is set (the pool then supplies the node type) or
 a referenced `policy_id` presets one — this module does not hard-enforce that either/or
 relationship via a `validation {}` block, for the same reason the `autoscale`/`num_workers`
 precedence is left undocumented-but-unenforced (see Architecture Notes): a cluster policy can
 legitimately supply this value, making the variable correctly absent here.

 Leave null when `instance_pool_id` is set or a `policy_id` presets the node type.
 DESCRIPTION
}

variable "instance_pool_id" {
 type = string
 default = null
 description = <<-DESCRIPTION
 ID of an existing instance pool this cluster allocates its driver and worker nodes from (see
 `terraform-databricks-instance-pool` output `id`). Owned by, and consumed by reference only from,
 that sibling module — this module never creates an instance pool itself.

 Leave null to allocate nodes directly rather than from a pool (then `node_type_id` is
 required).
 DESCRIPTION
}

variable "policy_id" {
 type = string
 default = null
 description = <<-DESCRIPTION
 ID of an existing cluster policy this cluster is scoped to (see
 `terraform-databricks-cluster-policy` output `id`). Owned by, and consumed by reference only
 from, that sibling module — this module never creates a cluster policy itself.

 Per this library's Secure-by-default convention ("Cluster policy enforcement"), omitting `policy_id`
 is allowed but not recommended in a regulated environment — an unconstrained cluster can pick
 any instance type/size the calling identity's entitlements allow.
 DESCRIPTION
}

variable "data_security_mode" {
 type = string
 default = "USER_ISOLATION"
 description = <<-DESCRIPTION
 Cluster access mode. Defaults to `USER_ISOLATION` per this library's Secure-by-default convention —
 Unity Catalog's documented multi-tenant-safe mode. Legal values, confirmed against the live
 provider docs' `data_security_mode` argument reference:
 - `USER_ISOLATION` — multi-user, Unity-Catalog-safe. This module's default.
 - `SINGLE_USER` — Unity-Catalog-safe but scoped to one principal (`single_user_name` required
 by the API when this is set; this module does not expose `single_user_name` as a separate
 variable — set it out of band if you opt into `SINGLE_USER`). Explicit opt-in required.
 - `LEGACY_PASSTHROUGH` — legacy credential-passthrough cluster. Explicit opt-in required.
 - `LEGACY_TABLE_ACL` — legacy Table ACL cluster. Explicit opt-in required.
 - `NONE` / `NO_ISOLATION` — security features disabled/no isolation. Explicit opt-in required;
 not Unity-Catalog-compatible.

 Note: this library's Secure-by-default convention previously named the opt-out values as `"SINGLE_USER"`
 or `"LEGACY_SINGLE_USER_STANDARD"`. `LEGACY_SINGLE_USER_STANDARD` does not appear anywhere in
 the live `databricks/databricks` provider schema or docs for this pinned version — the actual
 legacy enum values are `LEGACY_PASSTHROUGH` and `LEGACY_TABLE_ACL`. This module's validation
 uses the confirmed, live values; see this module's README "Schema notes that bite" for the
 full discrepancy note.
 DESCRIPTION

 validation {
 condition = contains(["USER_ISOLATION", "SINGLE_USER", "LEGACY_PASSTHROUGH", "LEGACY_TABLE_ACL", "NONE", "NO_ISOLATION"],
 var.data_security_mode)
 error_message = "data_security_mode must be one of: USER_ISOLATION, SINGLE_USER, LEGACY_PASSTHROUGH, LEGACY_TABLE_ACL, NONE, NO_ISOLATION."
 }
}

variable "autotermination_minutes" {
 type = number
 default = 30
 description = <<-DESCRIPTION
 Minutes of inactivity before the cluster auto-terminates. Defaults to `30` per this library's
 Secure-by-default convention — tighter than the Databricks API's own documented default of `60`,
 because idle regulated-environment compute should not bill indefinitely.

 Per the live provider docs, the legal values are `0` (disables auto-termination entirely) or
 an integer between `10` and `10000` inclusive.

 > ⚠️ Setting this to `0` disables auto-termination. An always-on cluster incurs continuous
 > compute cost until manually terminated — only disable this for a deliberate, reviewed
 > workload (e.g. a shared interactive cluster with its own separate cost-governance process).
 DESCRIPTION

 validation {
 condition = var.autotermination_minutes == 0 || (var.autotermination_minutes >= 10 && var.autotermination_minutes <= 10000)
 error_message = "autotermination_minutes must be 0 (disabled) or between 10 and 10000 inclusive."
 }
}

variable "autoscale" {
 type = object({
 min_workers = number
 max_workers = number
 })
 default = null
 description = <<-DESCRIPTION
 Autoscaling range, e.g. `{ min_workers = 1, max_workers = 8 }`. Per this library's
 Secure-by-default convention, this module prefers `autoscale` over a fixed `num_workers` when the
 caller supplies one — set this instead of `num_workers` for the common case.

 Nullable at the top level; when non-null, both `min_workers` and `max_workers` are required —
 Terraform's type system enforces that automatically once the object type declares them as
 non-optional fields. The provider requires `max_workers` strictly greater than `min_workers`;
 this module does not re-validate that client-side (the type system can't express strict
 inequality cheaply and the API is the authoritative check).
 DESCRIPTION
}

variable "num_workers" {
 type = number
 default = null
 description = <<-DESCRIPTION
 Fixed worker count for a non-autoscaling cluster. Mutually exclusive with `autoscale` at the
 Databricks API level. This module does **not** enforce that mutual exclusivity via a hard
 `validation {}` block — see this module's README Architecture Notes for the full reasoning
 (a `policy_id`-scoped cluster can legitimately leave both `autoscale` and `num_workers` unset,
 relying entirely on the referenced cluster policy for sizing).

 When `autoscale` is set, this module renders `num_workers` as `null` regardless of what is
 passed here — `autoscale` wins. Leave this null unless you specifically want a fixed-size
 cluster.
 DESCRIPTION
}

variable "spark_conf" {
 type = map(string)
 default = {}
 description = <<-DESCRIPTION
 Free-form Spark configuration properties (`spark_conf` on `databricks_cluster`), e.g.
 `{ "spark.databricks.io.cache.enabled" = "true" }`. A bounded escape hatch for the long tail
 of Spark configuration this module does not model as first-class typed fields — see
 this library's catalog notes on `terraform-databricks-cluster`'s typed-contract-vs-coverage
 tradeoff. Defaults to an empty map so `main.tf` needs no null guard.
 DESCRIPTION
}

variable "custom_tags" {
 type = map(string)
 default = {}
 description = <<-DESCRIPTION
 Additional tags applied to this cluster's underlying cloud resources (e.g. AWS EC2 instances
 and EBS volumes), in addition to Databricks' own `default_tags`. Confirmed as a real top-level
 optional attribute on `databricks_cluster` in the live schema — a per-resource argument, not
 an invented universal "tags" tail (per this library's house convention). Defaults to an empty
 map so `main.tf` needs no null guard.
 DESCRIPTION
}

variable "libraries" {
 type = map(object({
 jar = optional(string)
 whl = optional(string)
 requirements = optional(string)
 pypi = optional(object({
 package = string
 repo = optional(string)
 }))
 maven = optional(object({
 coordinates = string
 repo = optional(string)
 exclusions = optional(list(string))
 }))
 cran = optional(object({
 package = string
 repo = optional(string)
 }))
 }))
 default = {}
 description = <<-DESCRIPTION
 Libraries to attach to this cluster, keyed by a caller-chosen stable identifier (e.g.
 `"databricks-cli"`, `"deequ"`) — never a list index. Each entry renders as its own
 `databricks_library` resource (a genuinely separate resource type in the pinned provider
 version, not this module's inline `library` block — see README "Schema notes that bite" for
 why). Per the live provider docs, each entry must set **exactly one** of `jar`, `whl`,
 `requirements`, `pypi`, `maven`, or `cran` — setting zero or more than one causes the API call
 to fail, so this module enforces "exactly one" at plan time via `validation {}` below.

 Shape per entry:
 - `jar` — path to a JAR (Workspace path, Unity Catalog Volumes path, or S3 URI).
 - `whl` — path to a Python wheel (same path types as `jar`).
 - `requirements` — path to a `requirements.txt` (Workspace or Unity Catalog Volumes path
 only; requires DBR 15.0+).
 - `pypi` — `{ package = "simplejson==3.8.0", repo = optional }`.
 - `maven` — `{ coordinates = "com.amazon.deequ:deequ:1.0.4", repo = optional,
 exclusions = optional list }`.
 - `cran` — `{ package = "rkeops", repo = optional }`.

 This module deliberately omits the deprecated `egg` library type (provider docs: "Installing
 Python egg files is deprecated and is not supported in Databricks Runtime 14.0 and above. Use
 `whl` or `pypi` instead.") — there is no typed field for it in this module.

 Defaults to an empty map — a cluster with no libraries is a valid, common configuration.
 DESCRIPTION

 validation {
 condition = alltrue([
 for k, v in var.libraries: length(compact([
 v.jar != null ? "1": "",
 v.whl != null ? "1": "",
 v.requirements != null ? "1": "",
 v.pypi != null ? "1": "",
 v.maven != null ? "1": "",
 v.cran != null ? "1": "",
 ])) == 1
 ])
 error_message = "Each entry in libraries must set exactly one of: jar, whl, requirements, pypi, maven, cran."
 }
}
