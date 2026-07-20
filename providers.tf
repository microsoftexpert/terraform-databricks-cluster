terraform {
 required_version = ">= 1.12.0"

 required_providers {
 databricks = {
 source = "databricks/databricks"
 version = "~> 1.117.0"
 }
 }
}
