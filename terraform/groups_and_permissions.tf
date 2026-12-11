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
  for_each   = var.application_repositories
  project_id = data.azuredevops_project.iac.id
  name       = each.value.repo_name
}

# ---------------------------------------------------------------------------
# Entra ID Security Groups (Created by MCP, Mapped to Omada) -> Bound to ADO
# ---------------------------------------------------------------------------
data "azuread_group" "mcp_run_existing" {
  count            = var.create_entra_groups ? 0 : 1
  display_name     = var.mcp_run_entra_group_name
  security_enabled = true
}

resource "azuread_group" "mcp_run_created" {
  count            = var.create_entra_groups ? 1 : 0
  display_name     = var.mcp_run_entra_group_name
  security_enabled = true
  description      = "MCP RUN team authorized to approve Application IaC pull requests."
}

data "azuread_group" "mcp_platform_existing" {
  count            = var.create_entra_groups ? 0 : 1
  display_name     = var.mcp_platform_entra_group_name
  security_enabled = true
}

resource "azuread_group" "mcp_platform_created" {
  count            = var.create_entra_groups ? 1 : 0
  display_name     = var.mcp_platform_entra_group_name
  security_enabled = true
  description      = "MCP Platform team required to approve edits to pipeline YAML or Checkov configs."
}

locals {
  mcp_run_object_id      = var.create_entra_groups ? azuread_group.mcp_run_created[0].object_id : data.azuread_group.mcp_run_existing[0].object_id
  mcp_platform_object_id = var.create_entra_groups ? azuread_group.mcp_platform_created[0].object_id : data.azuread_group.mcp_platform_existing[0].object_id
}

resource "azuredevops_group" "mcp_run" {
  origin_id = local.mcp_run_object_id
}

resource "azuredevops_group" "mcp_platform" {
  origin_id = local.mcp_platform_object_id
}

data "azuread_group" "app_existing" {
  for_each         = var.create_entra_groups ? {} : var.application_repositories
  display_name     = each.value.entra_group_name
  security_enabled = true
}

resource "azuread_group" "app_created" {
  for_each         = var.create_entra_groups ? var.application_repositories : {}
  display_name     = each.value.entra_group_name
  security_enabled = true
  description      = "Omada-managed contributor group scoped exclusively to ${each.value.repo_name}."
}

locals {
  app_group_object_ids = {
    for k, v in var.application_repositories :
    k => (var.create_entra_groups ? azuread_group.app_created[k].object_id : data.azuread_group.app_existing[k].object_id)
  }
}

resource "azuredevops_group" "app_contributors" {
  for_each  = var.application_repositories
  origin_id = local.app_group_object_ids[each.key]
}

# ---------------------------------------------------------------------------
# Project-Level Least Privilege (FR-01, FR-13, FR-14, FR-15)
# ---------------------------------------------------------------------------
resource "azuredevops_project_permissions" "app_project_read" {
  for_each   = var.application_repositories
  project_id = data.azuredevops_project.iac.id
  principal  = azuredevops_group.app_contributors[each.key].id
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
  for_each   = var.application_repositories
  project_id = data.azuredevops_project.iac.id
  principal  = azuredevops_group.app_contributors[each.key].id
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
  for_each      = var.application_repositories
  project_id    = data.azuredevops_project.iac.id
  repository_id = data.azuredevops_git_repository.app_repos[each.key].id
  principal     = azuredevops_group.app_contributors[each.key].id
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
  for_each      = var.enable_central_platform_repo ? var.application_repositories : {}
  project_id    = data.azuredevops_project.iac.id
  repository_id = data.azuredevops_git_repository.platform[0].id
  principal     = azuredevops_group.app_contributors[each.key].id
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
  for_each   = var.validation_pipeline_folder != null ? var.application_repositories : {}
  project_id = data.azuredevops_project.iac.id
  path       = var.validation_pipeline_folder
  principal  = azuredevops_group.app_contributors[each.key].id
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
