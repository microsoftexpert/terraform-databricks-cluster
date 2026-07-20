terraform {
 required_version = ">= 1.12.0"

 required_providers {
 databricks = {
 source = "databricks/databricks"
 version = "~> 1.117.0"
 }
 }
}

# Stub provider block — this example is a runnable root module, unlike the module itself, which
# never declares a provider block. The caller's real root module configures actual authentication
# (PAT, OAuth M2M, Azure AD, CLI profile, or GitHub OIDC) per this library's Authentication model.
provider "databricks" {
 host = "https://example.azuredatabricks.net"
}

module "example_cluster" {
 source = "../.."

 cluster_name = "casey-example-cluster"
 spark_version = "15.4.x-scala2.12"
 node_type_id = "Standard_DS3_v2"

 libraries = {
 databricks-cli = {
 pypi = {
 package = "databricks-cli"
 }
 }
 }
}

output "cluster_id" {
 value = module.example_cluster.id
}
