locals {
  repo_branch_matrix = merge([
    for repo_key, cfg in var.repositories : {
      for branch in cfg.protected_branches :
      "${repo_key}::${branch}" => {
        repo_key                    = repo_key
        repo_id                     = data.azuredevops_git_repository.app_repos[repo_key].id
        branch                      = branch
        checkov_build_definition_id = cfg.checkov_build_definition_id
      }
    }
  ]...)

  team_repo_branch_matrix = merge([
    for repo_key, cfg in var.repositories : merge([
      for team_key in cfg.authorized_teams : {
        for branch in cfg.protected_branches :
        "${team_key}::${repo_key}::${branch}" => {
          repo_id  = data.azuredevops_git_repository.app_repos[repo_key].id
          branch   = branch
          group_id = azuredevops_group.team_contributors[team_key].id
        }
      }
    ]...)
  ]...)
}

# ---------------------------------------------------------------------------
# 1. Protected Branch Direct Push Block (FR-05, AC-09)
# ---------------------------------------------------------------------------
resource "azuredevops_git_permissions" "protected_branch_lock" {
  for_each      = local.team_repo_branch_matrix
  project_id    = data.azuredevops_project.iac.id
  repository_id = each.value.repo_id
  branch_name   = each.value.branch
  principal     = each.value.group_id
  replace       = false

  permissions = {
    ForcePush         = "Deny"
    PolicyExempt      = "Deny"
    EditPolicies      = "Deny"
    ManagePermissions = "Deny"
  }
}

# ---------------------------------------------------------------------------
# 2. Minimum Reviewers + Approval Reset on New Commits (FR-06, FR-08, AC-05)
# ---------------------------------------------------------------------------
resource "azuredevops_branch_policy_min_reviewers" "require_reviewers" {
  for_each   = local.repo_branch_matrix
  project_id = data.azuredevops_project.iac.id
  enabled    = true
  blocking   = true

  settings {
    reviewer_count                         = 1
    submitter_can_vote                     = false
    last_pusher_cannot_approve             = true
    allow_completion_with_rejects_or_waits = false
    on_push_reset_all_votes                = true

    scope {
      repository_id  = each.value.repo_id
      repository_ref = each.value.branch
      match_type     = "Exact"
    }
  }
}

# ---------------------------------------------------------------------------
# 3. Mandatory MCP RUN Approver Policy (FR-06, AC-03)
# ---------------------------------------------------------------------------
resource "azuredevops_branch_policy_auto_reviewers" "mcp_run_mandatory" {
  for_each   = local.repo_branch_matrix
  project_id = data.azuredevops_project.iac.id
  enabled    = true
  blocking   = true

  settings {
    auto_reviewer_ids      = [azuredevops_group.mcp_run.origin_id]
    minimum_approver_count = 1
    submitter_can_vote     = false
    message                = "Mandatory MCP RUN review: verify ServiceNow ticket & confirm Checkov ran actively (FR-06)"

    scope {
      repository_id  = each.value.repo_id
      repository_ref = each.value.branch
      match_type     = "Exact"
    }
  }
}

# ---------------------------------------------------------------------------
# 4. Pipeline & Checkov File Edit Protection (Architecture Answer - FR-13/15)
# ---------------------------------------------------------------------------
resource "azuredevops_branch_policy_auto_reviewers" "pipeline_yaml_protection" {
  for_each   = local.repo_branch_matrix
  project_id = data.azuredevops_project.iac.id
  enabled    = true
  blocking   = true

  settings {
    auto_reviewer_ids      = [azuredevops_group.mcp_platform.origin_id]
    minimum_approver_count = 1
    submitter_can_vote     = false
    path_filters           = var.pipeline_protected_path_filters
    message                = "WARNING: Pipeline YAML / Checkov file modified — MCP Platform approval required (FR-13, FR-15)"

    scope {
      repository_id  = each.value.repo_id
      repository_ref = each.value.branch
      match_type     = "Exact"
    }
  }
}

# ---------------------------------------------------------------------------
# 5. Squash Merge Only (Confirmed by Architecture)
# ---------------------------------------------------------------------------
resource "azuredevops_branch_policy_merge_types" "squash_only" {
  for_each   = local.repo_branch_matrix
  project_id = data.azuredevops_project.iac.id
  enabled    = true
  blocking   = true

  settings {
    allow_squash                  = true
    allow_rebase_and_fast_forward = false
    allow_basic_no_fast_forward   = false
    allow_rebase_with_merge       = false

    scope {
      repository_id  = each.value.repo_id
      repository_ref = each.value.branch
      match_type     = "Exact"
    }
  }
}

# ---------------------------------------------------------------------------
# 6. Mandatory Checkov Build Validation (FR-07, AC-04)
# ---------------------------------------------------------------------------
resource "azuredevops_branch_policy_build_validation" "checkov_pr_validation" {
  for_each = {
    for k, v in local.repo_branch_matrix : k => v
    if v.checkov_build_definition_id != null
  }
  project_id = data.azuredevops_project.iac.id
  enabled    = true
  blocking   = true

  settings {
    display_name                = "Checkov IaC Security Validation"
    build_definition_id         = each.value.checkov_build_definition_id
    queue_on_source_update_only = true
    manual_queue_only           = false
    valid_duration              = 720

    scope {
      repository_id  = each.value.repo_id
      repository_ref = each.value.branch
      match_type     = "Exact"
    }
  }
}

# ---------------------------------------------------------------------------
# 7. Comment Resolution Policy
# ---------------------------------------------------------------------------
resource "azuredevops_branch_policy_comment_resolution" "require_resolved_comments" {
  for_each   = local.repo_branch_matrix
  project_id = data.azuredevops_project.iac.id
  enabled    = true
  blocking   = true

  settings {
    scope {
      repository_id  = each.value.repo_id
      repository_ref = each.value.branch
      match_type     = "Exact"
    }
  }
}

# ---------------------------------------------------------------------------
# 8. Optional Q2: Automated ITSM Status Check (Disabled in Q1)
# ---------------------------------------------------------------------------
resource "azuredevops_branch_policy_status_check" "itsm_ticket_validation" {
  for_each   = var.enable_automated_snow_status_check ? local.repo_branch_matrix : {}
  project_id = data.azuredevops_project.iac.id
  enabled    = true
  blocking   = true

  settings {
    name                 = "ticket-validation"
    genre                = "topdesk-change-control"
    display_name         = "Automated Change Ticket Check (Q2)"
    author_id            = var.itsm_status_check_author_id
    invalidate_on_update = true
    applicability        = "default"

    scope {
      repository_id  = each.value.repo_id
      repository_ref = each.value.branch
      match_type     = "Exact"
    }
  }
}
