# Flatten (repo_key, branch_ref) pairs so every protected branch in every
# onboarded monorepo receives the full governance policy suite.
locals {
  repo_branch_matrix = merge([
    for repo_key, cfg in var.application_repositories : {
      for branch in cfg.protected_branches :
      "${repo_key}::${branch}" => {
        repo_key = repo_key
        repo_id  = data.azuredevops_git_repository.app_repos[repo_key].id
        branch   = branch
        group_id = azuredevops_group.app_contributors[repo_key].id
      }
    }
  ]...)
}

# ---------------------------------------------------------------------------
# 1. Protected Branch Direct Push Block (FR-05, AC-09)
# ---------------------------------------------------------------------------
# Even contributors with GenericContribute on the repo cannot push directly
# to protected branches when branch policies are active and ForcePush/PolicyExempt
# are denied. Setting branch-level PolicyExempt/ForcePush Deny reinforces it.
resource "azuredevops_git_permissions" "protected_branch_lock" {
  for_each      = local.repo_branch_matrix
  project_id    = data.azuredevops_project.iac.id
  repository_id = each.value.repo_id
  branch_name   = each.value.branch # Must be refs/heads/<branch> format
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
    on_push_reset_all_votes                = true # FR-08 / AC-05: Reset approvals on new commit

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
# Only members of MCP RUN can satisfy this required reviewer policy.
resource "azuredevops_branch_policy_auto_reviewers" "mcp_run_mandatory" {
  for_each   = local.repo_branch_matrix
  project_id = data.azuredevops_project.iac.id
  enabled    = true
  blocking   = true

  settings {
    auto_reviewer_ids      = [azuredevops_group.mcp_run.origin_id]
    minimum_approver_count = 1
    submitter_can_vote     = false
    message                = "Mandatory MCP RUN technical implementation approval (FR-06)"

    scope {
      repository_id  = each.value.repo_id
      repository_ref = each.value.branch
      match_type     = "Exact"
    }
  }
}

# ---------------------------------------------------------------------------
# 4. Mandatory Checkov + Branch Naming PR Validation (FR-07, FR-12, AC-04)
# ---------------------------------------------------------------------------
resource "azuredevops_branch_policy_build_validation" "checkov_pr_validation" {
  for_each   = local.repo_branch_matrix
  project_id = data.azuredevops_project.iac.id
  enabled    = true
  blocking   = true

  settings {
    display_name                = "Checkov & Branch Naming Validation"
    build_definition_id         = var.checkov_build_definition_id
    queue_on_source_update_only = true
    manual_queue_only           = false
    valid_duration              = 720 # Expires after 12 hours or immediately on target update

    scope {
      repository_id  = each.value.repo_id
      repository_ref = each.value.branch
      match_type     = "Exact"
    }
  }
}

# ---------------------------------------------------------------------------
# 5. Mandatory TOPdesk Change ID & Single-Use Check (FR-09, FR-10, AC-06, AC-07)
# ---------------------------------------------------------------------------
resource "azuredevops_branch_policy_status_check" "topdesk_ticket_validation" {
  for_each   = local.repo_branch_matrix
  project_id = data.azuredevops_project.iac.id
  enabled    = true
  blocking   = true

  settings {
    name                 = "ticket-validation"
    genre                = "topdesk-change-control"
    display_name         = "TOPdesk Approved & Single-Use Ticket Check"
    author_id            = var.topdesk_status_check_author_id
    invalidate_on_update = true
    applicability        = "default"

    scope {
      repository_id  = each.value.repo_id
      repository_ref = each.value.branch
      match_type     = "Exact"
    }
  }
}

# ---------------------------------------------------------------------------
# 6. Comment Resolution Policy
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
