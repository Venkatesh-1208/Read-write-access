# ---------------------------------------------------------------------------
# Project & Repository Lookups
# ---------------------------------------------------------------------------
data "azuredevops_project" "iac" {
  name = var.ado_project_name
}

data "azuredevops_git_repository" "platform" {
  count      = var.enable_central_platform_repo ? 1 : 0
  project_id = data.azuredevops_project.iac.id
  name       = var.platform_repo_name
}

data "azuredevops_git_repository" "app_repos" {
  for_each   = var.repositories
  project_id = data.azuredevops_project.iac.id
  name       = each.value.repo_name
}

# ---------------------------------------------------------------------------
# Entra ID Security Groups (Safe Per-Group Read or Create) -> Bound to ADO
# ---------------------------------------------------------------------------
data "azuread_group" "mcp_run_existing" {
  count            = var.create_mcp_run_group ? 0 : 1
  display_name     = var.mcp_run_entra_group_name
  security_enabled = true
}

resource "azuread_group" "mcp_run_created" {
  count            = var.create_mcp_run_group ? 1 : 0
  display_name     = var.mcp_run_entra_group_name
  security_enabled = true
  description      = "MCP RUN team authorized to approve Application IaC pull requests."
}

data "azuread_group" "mcp_platform_existing" {
  count            = var.create_mcp_platform_group ? 0 : 1
  display_name     = var.mcp_platform_entra_group_name
  security_enabled = true
}

resource "azuread_group" "mcp_platform_created" {
  count            = var.create_mcp_platform_group ? 1 : 0
  display_name     = var.mcp_platform_entra_group_name
  security_enabled = true
  description      = "MCP Platform team required to approve edits to pipeline YAML or Checkov configs."
}

locals {
  mcp_run_object_id      = var.create_mcp_run_group ? azuread_group.mcp_run_created[0].object_id : data.azuread_group.mcp_run_existing[0].object_id
  mcp_platform_object_id = var.create_mcp_platform_group ? azuread_group.mcp_platform_created[0].object_id : data.azuread_group.mcp_platform_existing[0].object_id
}

resource "azuredevops_group" "mcp_run" {
  origin_id = local.mcp_run_object_id
}

resource "azuredevops_group" "mcp_platform" {
  origin_id = local.mcp_platform_object_id
}

data "azuread_group" "team_existing" {
  for_each         = { for k, v in var.teams : k => v if !v.create_entra_group }
  display_name     = each.value.entra_group_name
  security_enabled = true
}

resource "azuread_group" "team_created" {
  for_each         = { for k, v in var.teams : k => v if v.create_entra_group }
  display_name     = each.value.entra_group_name
  security_enabled = true
  description      = "Omada-managed contributor group for team '${each.key}' (scoped to explicitly onboarded repositories)."
}

locals {
  team_group_object_ids = {
    for k, v in var.teams :
    k => (v.create_entra_group ? azuread_group.team_created[k].object_id : data.azuread_group.team_existing[k].object_id)
  }

  # Flatten (team_key, repo_key) pairs for repository-level isolation
  team_repo_matrix = merge([
    for repo_key, repo_cfg in var.repositories : {
      for team_key in repo_cfg.authorized_teams :
      "${team_key}::${repo_key}" => {
        team_key = team_key
        repo_key = repo_key
        repo_id  = data.azuredevops_git_repository.app_repos[repo_key].id
        group_id = azuredevops_group.team_contributors[team_key].id
      }
    }
  ]...)
}

resource "azuredevops_group" "team_contributors" {
  for_each  = var.teams
  origin_id = local.team_group_object_ids[each.key]
}

# ---------------------------------------------------------------------------
# Project-Level Least Privilege (FR-01, FR-13, FR-14, FR-15)
# ---------------------------------------------------------------------------
resource "azuredevops_project_permissions" "team_project_read" {
  for_each   = var.teams
  project_id = data.azuredevops_project.iac.id
  principal  = azuredevops_group.team_contributors[each.key].id
  replace    = false

  permissions = {
    GENERIC_READ      = "Allow"
    GENERIC_WRITE     = "Deny"
    DELETE            = "Deny"
    ADMINISTER_BUILD  = "Deny"
    EDIT_BUILD_STATUS = "Deny"
    MANAGE_PROPERTIES = "Deny"
    WORK_ITEM_READ    = "Allow"
  }
}

resource "azuredevops_git_permissions" "project_git_guardrails" {
  for_each   = var.teams
  project_id = data.azuredevops_project.iac.id
  principal  = azuredevops_group.team_contributors[each.key].id
  replace    = false

  permissions = {
    GenericRead       = "NotSet"
    CreateRepository  = "Deny"
    DeleteRepository  = "Deny"
    RenameRepository  = "Deny"
    ManagePermissions = "Deny"
    EditPolicies      = "Deny"
    PolicyExempt      = "Deny"
  }
}

# ---------------------------------------------------------------------------
# Repository-Level Isolation & Contributor Profile (FR-01, FR-04, AC-01, AC-02)
# ---------------------------------------------------------------------------
resource "azuredevops_git_permissions" "app_repo_contributor" {
  for_each      = local.team_repo_matrix
  project_id    = data.azuredevops_project.iac.id
  repository_id = each.value.repo_id
  principal     = each.value.group_id
  replace       = false

  permissions = {
    GenericRead           = "Allow"
    CreateBranch          = "Allow"
    GenericContribute     = "Allow"
    PullRequestContribute = "Allow"

    # Prohibited capabilities (FR-05, FR-14, FR-15, AC-09)
    CreateTag         = "Deny"
    ForcePush         = "Deny"
    PolicyExempt      = "Deny"
    ManagePermissions = "Deny"
    EditPolicies      = "Deny"
    RemoveOthersLocks = "Deny"
    DeleteRepository  = "Deny"
    RenameRepository  = "Deny"
  }
}

# Optional: Lock central platform repo when enable_central_platform_repo = true
resource "azuredevops_git_permissions" "platform_repo_locked" {
  for_each      = var.enable_central_platform_repo ? var.teams : {}
  project_id    = data.azuredevops_project.iac.id
  repository_id = data.azuredevops_git_repository.platform[0].id
  principal     = azuredevops_group.team_contributors[each.key].id
  replace       = false

  permissions = {
    GenericRead           = "Allow"
    GenericContribute     = "Deny"
    CreateBranch          = "Deny"
    PullRequestContribute = "Deny"
    ManagePermissions     = "Deny"
    EditPolicies          = "Deny"
    PolicyExempt          = "Deny"
  }
}

# Optional: Lock validation pipeline folder when validation_pipeline_folder is set
resource "azuredevops_build_folder_permissions" "validation_folder_locked" {
  for_each   = var.validation_pipeline_folder != null ? var.teams : {}
  project_id = data.azuredevops_project.iac.id
  path       = var.validation_pipeline_folder
  principal  = azuredevops_group.team_contributors[each.key].id
  replace    = false

  permissions = {
    ViewBuilds                 = "Allow"
    ViewBuildDefinition        = "Allow"
    EditBuildDefinition        = "Deny"
    DeleteBuildDefinition      = "Deny"
    DeleteBuilds               = "Deny"
    EditBuildQuality           = "Deny"
    AdministerBuildPermissions = "Deny"
    QueueBuilds                = "NotSet"
    StopBuilds                 = "Deny"
  }
}
