variable "ado_org_service_url" {
  description = "Azure DevOps organization URL (e.g. https://dev.azure.com/tennet-mcp)"
  type        = string
}

variable "ado_project_name" {
  description = "Name of the Azure DevOps project hosting application IaC monorepos"
  type        = string
}

variable "enable_central_platform_repo" {
  description = "Set true when a central locked platform pipeline repository exists; false when Checkov pipelines reside inside each app repo"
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

variable "create_entra_groups" {
  description = "True when MCP creates Entra ID security groups (confirmed by Architecture)"
  type        = bool
  default     = true
}

variable "mcp_run_entra_group_name" {
  description = "Entra ID security group for MCP RUN approvers (convention: App-MCP-CO-ADO_PRJ_<project>_<role>)"
  type        = string
  default     = "App-MCP-CO-ADO_PRJ_MCP_RUN_Approvers"
}

variable "mcp_platform_entra_group_name" {
  description = "Entra ID security group required to approve changes to pipeline YAML or Checkov files inside app repos"
  type        = string
  default     = "App-MCP-CO-ADO_PRJ_MCP_Platform_Approvers"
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

variable "application_repositories" {
  description = <<-EOT
    Map of onboarded application IaC monorepos (pilot: LIMA).
    repo_name: exact Git repository name in Azure DevOps.
    entra_group_name: Entra ID group following App-MCP-CO-ADO_PRJ_<projectname>_<role>.
    protected_branches: protected branch refs (e.g. ["refs/heads/main"]).
    checkov_build_definition_id: numeric ID of the existing Checkov validation pipeline for this repo (optional).
  EOT
  type = map(object({
    repo_name                   = string
    entra_group_name            = string
    protected_branches          = list(string)
    checkov_build_definition_id = optional(number)
  }))
}
