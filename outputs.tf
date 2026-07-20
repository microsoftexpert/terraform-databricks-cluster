output "id" {
 description = "Cluster ID (databricks_cluster.this.id). Primary output — consumed by terraform-databricks-job (task cluster targeting) and terraform-databricks-permissions."
 value = databricks_cluster.this.id
}

output "library_ids" {
 description = "Map of library key (from var.libraries) to the corresponding databricks_library.this[key].id. Consumed by auditing / drift-detection tooling."
 value = { for k, v in databricks_library.this: k => v.id }
}
