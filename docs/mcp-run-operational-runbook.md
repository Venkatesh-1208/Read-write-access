# MCP RUN & Platform Operational Runbook

## 1. Purpose
Operational guidance for **MCP RUN** (PR review, Checkov & ServiceNow verification, and approval) and **MCP Platform** (onboarding teams and repositories, starting with **1–2 LIMA pilot repos**, and extending easily via Terraform).

---

## 2. Automated Onboarding of Teams & Repositories (MCP Platform)
1. **Define the Team once (`teams` in `terraform.tfvars`):**
   - One Entra ID security group & Omada role per team, following `App-MCP-CO-ADO_PRJ_<projectname>_<role>` (e.g., `App-MCP-CO-ADO_PRJ_de-lima_LIMA_Contributor`).
2. **Add onboarded repository location(s) (`repositories` in `terraform.tfvars`):**
   - Provide `repo_name`, `authorized_teams`, `protected_branches`, and `checkov_build_definition_id`.
   - Ensure the onboarded repository has Checkov active in its validation pipeline (if missing, add the Checkov scan step to that repo's pipeline before onboarding).
3. Run `terraform plan` / `terraform apply` — this automatically grants repo-level contributor access, applies branch policies (`Squash merge`, `MCP RUN` mandatory reviewer, vote reset, `MCP Platform` path-filtered reviewer on `/.azuredevops/*`), and isolates unrelated repos.
4. Commit `.azuredevops/pull_request_template.md` to the onboarded repo's `main` branch.
5. Share `terraform output -json omada_team_entitlements` with the **Omada/IAM Team** (only needed once per team; extending to additional repos later reuses the same team group!).

---

## 3. Pull Request Review, Checkov & ServiceNow Process (MCP RUN)
*(In Q1, ServiceNow verification is a manual RUN procedure; automated webhook linking is planned for Q2.)*

1. Confirm the source branch follows `feature/...` (**FR-12**).
2. **Verify Checkov is Active & Green (FR-07):**
   - Confirm the Checkov pipeline check ran on this PR and actually executed Checkov (not skipped or bypassed).
3. **Verify ServiceNow (SNOW) Ticket (FR-09, FR-10):**
   - Locate the ServiceNow Ticket ID in the PR title/description.
   - Verify in ServiceNow that the change is **Approved** and has **not** already been used for another PR (1 ticket = 1 PR).
   - **Do not approve** any PR that lacks a valid, unused ServiceNow ticket or an active passing Checkov check.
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
  - Confirm user is in the team's Entra ID group (`App-MCP-CO-ADO_PRJ_<projectname>_<role>`) and wait for Entra-to-ADO group sync.
  - Confirm the target repo is listed under `repositories` in `terraform.tfvars` with that team in `authorized_teams`.
- **PR blocked waiting for MCP Platform approval:**
  - The PR modified a file matching `pipeline_protected_path_filters` (e.g., `/.azuredevops/*`, `/*.yml`, `.checkov.yaml`). MCP Platform must review and approve that change.
