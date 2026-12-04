variable "ado_org_service_url" {
  description = "Azure DevOps organization URL (e.g. https://dev.azure.com/tennet-mcp)"
  type        = string
}

variable "ado_project_name" {
  description = "Name of the single Azure DevOps project hosting application IaC monorepos"
  type        = string
}

variable "platform_repo_name" {
  description = "Name of the locked MCP Platform repository hosting Checkov configs and validation pipelines"
  type        = string
  default     = "mcp-platform-pipelines"
}

variable "validation_pipeline_folder" {
  description = "Azure DevOps pipeline folder path for protected validation pipelines"
  type        = string
  default     = "\\MCP-Validation"
}

variable "checkov_build_definition_id" {
  description = "Numeric ID of the locked Checkov + branch-naming PR validation pipeline"
  type        = number
}

variable "topdesk_status_check_author_id" {
  description = "ADO user/service principal descriptor or ID that publishes the topdesk-change-control status check (optional)"
  type        = string
  default     = null
}

variable "mcp_run_entra_group_name" {
  description = "Display name of the Entra ID security group for the MCP RUN approval team"
  type        = string
  default     = "AZDO-MCP-IAC-RUN-Approvers"
}

variable "create_entra_groups" {
  description = "Set true if Terraform creates the Entra ID groups; false if Omada/IAM pre-creates them"
  type        = bool
  default     = false
}

variable "application_repositories" {
  description = <<-EOT
    Map of onboarded application IaC monorepos.
    Key: logical application short name (used for resource keys).
    repo_name: exact Git repository name in Azure DevOps.
    entra_group_name: Entra ID group managed by Omada for this repo's contributors.
    protected_branches: list of exact branch refs (e.g. refs/heads/main) or prefixes.
  EOT
  type = map(object({
    repo_name          = string
    entra_group_name   = string
    protected_branches = list(string)
  }))
}
