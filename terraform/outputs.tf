output "omada_team_entitlements" {
  description = "Mapping of each Team's Entra ID Group (for 1 Omada role per team) to its authorized repositories"
  value = {
    for team_key, team_cfg in var.teams : team_key => {
      entra_group_name      = team_cfg.entra_group_name
      entra_group_object_id = local.team_group_object_ids[team_key]
      ado_group_descriptor  = azuredevops_group.team_contributors[team_key].descriptor
      authorized_repositories = [
        for repo_key, repo_cfg in var.repositories : repo_cfg.repo_name
        if contains(repo_cfg.authorized_teams, team_key)
      ]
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
