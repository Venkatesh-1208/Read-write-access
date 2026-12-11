output "omada_entitlement_mapping" {
  description = "Mapping of application monorepos to Entra ID Group Object IDs for Omada IAM role configuration"
  value = {
    for k, v in var.application_repositories : k => {
      repository_name       = v.repo_name
      repository_id         = data.azuredevops_git_repository.app_repos[k].id
      entra_group_name      = v.entra_group_name
      entra_group_object_id = local.app_group_object_ids[k]
      ado_group_descriptor  = azuredevops_group.app_contributors[k].descriptor
    }
  }
}

output "mcp_run_group" {
  description = "MCP RUN approver group details"
  value = {
    entra_group_name      = var.mcp_run_entra_group_name
    entra_group_object_id = local.mcp_run_object_id
    ado_group_descriptor  = azuredevops_group.mcp_run.descriptor
  }
}

output "mcp_platform_group" {
  description = "MCP Platform group details (required approver if pipeline YAML is edited)"
  value = {
    entra_group_name      = var.mcp_platform_entra_group_name
    entra_group_object_id = local.mcp_platform_object_id
    ado_group_descriptor  = azuredevops_group.mcp_platform.descriptor
  }
}
