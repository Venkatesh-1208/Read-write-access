# MCP RUN & Platform Operational Runbook

## 1. Purpose
Operational guidance for **MCP RUN** (PR review, ServiceNow verification & approval) and **MCP Platform** (onboarding monorepos such as the **LIMA** pilot, Entra ID group creation, pipeline protection, and troubleshooting).

---

## 2. Onboarding a New Application IaC Monorepo (MCP Platform)
1. Confirm monorepo eligibility (**FR-16**): application infrastructure resides in a single Git repository.
2. Check existing Checkov pipeline ID in the target repository (`az pipelines list`).
3. Add the repository entry to `terraform/terraform.tfvars` following the Entra ID naming convention:
   `App-MCP-CO-ADO_PRJ_<projectname>_<role>`
   *(Pilot example: `App-MCP-CO-ADO_PRJ_LIMA_Contributor`)*
4. Run `terraform plan` / `terraform apply` (`create_entra_groups = true` creates the Entra ID groups, binds them into ADO, applies repo isolation, pipeline YAML path-filter approval, Squash-only merge, Checkov validation, and MCP RUN mandatory reviewer).
5. Commit `.azuredevops/pull_request_template.md` to the repository's `main` branch.
6. Share the `omada_entitlement_mapping` Terraform output with the **Omada/IAM Team** so they link the Entra ID group to an Omada role.

---

## 3. Pull Request Review & ServiceNow Process (MCP RUN)
*(In Q1, ServiceNow verification is a manual RUN procedure; automated webhook linking is planned for Q2.)*

1. Confirm the source branch follows `feature/...` (**FR-12**).
2. Confirm the **Checkov IaC Security Validation** pipeline check is green (**FR-07**).
3. **Verify ServiceNow (SNOW) Ticket (FR-09, FR-10):**
   - Locate the ServiceNow Ticket ID in the PR title/description.
   - Verify in ServiceNow that the change is **Approved** and has **not** already been used for another PR (1 ticket = 1 PR).
   - **Do not approve** any PR that lacks a valid, unused ServiceNow ticket.
4. Review the IaC diff for technical correctness, blast radius, and compliance.
5. Check whether pipeline YAML or Checkov files were modified (if so, **MCP Platform** approval is also required automatically via path filter).
6. Approve only when satisfied with the latest commit (new commits reset all votes automatically, **FR-08**).
7. Complete the PR using **Squash merge**.
8. **Close / Cancel ServiceNow Ticket:**
   - Once the PR is merged and processed, **close** the corresponding ServiceNow change.
   - If the PR is **abandoned** (**FR-11**), **cancel** the matching ServiceNow request (if one exists).

---

## 4. Troubleshooting Common Issues
- **User granted Omada access but gets 403/404 in ADO:**
  - Confirm user is in `App-MCP-CO-ADO_PRJ_<projectname>_<role>` in Entra ID and wait for Entra-to-ADO group sync.
  - Confirm `terraform apply` granted repo permissions on that specific repo and removed project-wide `Contributors` membership.
- **PR blocked waiting for MCP Platform approval:**
  - The PR modified a file matching `pipeline_protected_path_filters` (e.g., `/*.yml`, `/.pipelines/*`, `.checkov.yaml`). MCP Platform must review and approve that change.
