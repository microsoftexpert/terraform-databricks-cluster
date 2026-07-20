# Keystone: one Databricks compute cluster. `for_each`-driven `databricks_library` children are
# attached below via the separate resource type (never the inline `library` block) — see
# SCOPE.md's Provider gotchas and this module's README "Schema notes that bite" for why.
resource "databricks_cluster" "this" {
 cluster_name = var.cluster_name
 spark_version = var.spark_version
 node_type_id = var.node_type_id
 instance_pool_id = var.instance_pool_id
 policy_id = var.policy_id
 data_security_mode = var.data_security_mode
 autotermination_minutes = var.autotermination_minutes
 spark_conf = var.spark_conf
 custom_tags = var.custom_tags

 dynamic "autoscale" {
 for_each = var.autoscale != null ? [var.autoscale]: []
 content {
 min_workers = autoscale.value.min_workers
 max_workers = autoscale.value.max_workers
 }
 }

 # num_workers is only rendered when autoscale is absent. This is a precedence rule, not a
 # mutual-exclusivity validation — a policy_id-scoped cluster can legitimately leave both null
 # and rely on the referenced cluster policy for sizing. See README Architecture Notes.
 num_workers = var.autoscale == null ? var.num_workers: null
}

# Child collection: one databricks_library per var.libraries entry, keyed by the caller's stable
# identifier. Referenced back to the parent purely via databricks_cluster.this.id — callers never
# pass a cluster_id back into a library entry, because the keystone resource already produces it.
resource "databricks_library" "this" {
 for_each = var.libraries
 cluster_id = databricks_cluster.this.id

 # jar/whl/requirements are plain string attributes in the pinned provider version (~> 1.117.0),
 # not nested blocks — confirmed against schema.json. Do not wrap these in `dynamic` blocks.
 jar = try(each.value.jar, null)
 whl = try(each.value.whl, null)
 requirements = try(each.value.requirements, null)

 dynamic "pypi" {
 for_each = each.value.pypi != null ? [each.value.pypi]: []
 content {
 package = pypi.value.package
 repo = try(pypi.value.repo, null)
 }
 }

 dynamic "maven" {
 for_each = each.value.maven != null ? [each.value.maven]: []
 content {
 coordinates = maven.value.coordinates
 repo = try(maven.value.repo, null)
 exclusions = try(maven.value.exclusions, null)
 }
 }

 dynamic "cran" {
 for_each = each.value.cran != null ? [each.value.cran]: []
 content {
 package = cran.value.package
 repo = try(cran.value.repo, null)
 }
 }
}
