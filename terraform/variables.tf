variable "ado_org_service_url" {
  description = "Azure DevOps organization URL (e.g. https://dev.azure.com/MCP-TenneT)"
  type        = string
}

variable "ado_project_name" {
  description = "Name of the Azure DevOps project hosting application IaC repositories (e.g. de-lima)"
  type        = string
}

variable "enable_central_platform_repo" {
  description = "Set true when a central locked platform pipeline repository exists; false when Checkov pipelines live inside app repos"
  type        = bool
  default     = false
}

variable "platform_repo_name" {
  description = "Name of the central locked MCP Platform repository (used only if enable_central_platform_repo = true)"
  type        = string
  default     = "mcp-platform-pipelines"
}

variable "validation_pipeline_folder" {
  description = "Optional ADO pipeline folder path to lock from contributor edits (set null to skip folder lock)"
  type        = string
  default     = null
}

variable "create_mcp_run_group" {
  description = "False (safe default) uses an existing Entra ID group for MCP RUN; set true only if creating a new one"
  type        = bool
  default     = false
}

variable "mcp_run_entra_group_name" {
  description = "Entra ID security group for MCP RUN approvers (convention: App-MCP-CO-ADO_PRJ_<project>_<role>)"
  type        = string
  default     = "App-MCP-CO-ADO_PRJ_de-lima_RUN_Approvers"
}

variable "create_mcp_platform_group" {
  description = "False (safe default) uses an existing Entra ID group for MCP Platform; set true only if creating a new one"
  type        = bool
  default     = false
}

variable "mcp_platform_entra_group_name" {
  description = "Entra ID security group required to approve changes to pipeline YAML or Checkov files inside app repos"
  type        = string
  default     = "App-MCP-CO-ADO_PRJ_de-lima_Platform_Approvers"
}

variable "pipeline_protected_path_filters" {
  description = "File path filters inside app repos that trigger mandatory MCP Platform approval on PRs"
  type        = list(string)
  default = [
    "/*.yml",
    "/*.yaml",
    "/.pipelines/*",
    "/.azuredevops/*",
    "/.checkov.yaml",
    "/.checkov.yml"
  ]
}

variable "enable_automated_snow_status_check" {
  description = "Q1 = false (RUN verifies ServiceNow ticket manually). Set true in Q2 when automated ITSM webhook is deployed."
  type        = bool
  default     = false
}

variable "itsm_status_check_author_id" {
  description = "Optional ADO identity ID for automated ServiceNow/TOPdesk status check (Q2)"
  type        = string
  default     = null
}

variable "teams" {
  description = <<-EOT
    Map of application teams (one Entra ID group & Omada role per team, per Architecture decision).
    Key: short team identifier (e.g. "lima").
    entra_group_name: Entra ID group name following App-MCP-CO-ADO_PRJ_<projectname>_<role>.
    create_entra_group: false (safe default) looks up an existing Entra ID group; true creates it.
  EOT
  type = map(object({
    entra_group_name   = string
    create_entra_group = optional(bool, false)
  }))
}

variable "repositories" {
  description = <<-EOT
    Map of onboarded repositories (start with 1-2 pilot repos; extend by adding entries here).
    repo_name: exact Git repository name in Azure DevOps.
    authorized_teams: list of team keys from var.teams granted contributor access to this repo.
    protected_branches: protected branch refs (e.g. ["refs/heads/main"]).
    checkov_build_definition_id: numeric ID of the Checkov validation pipeline for this repo (optional).
  EOT
  type = map(object({
    repo_name                   = string
    authorized_teams            = list(string)
    protected_branches          = list(string)
    checkov_build_definition_id = optional(number)
  }))
}
