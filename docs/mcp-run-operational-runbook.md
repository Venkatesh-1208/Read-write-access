# MCP RUN & Platform Operational Runbook

## 1. Purpose
Operational guidance for **MCP RUN** (PR review & approval) and **MCP Platform** (onboarding new monorepos, Checkov governance, and troubleshooting).

---

## 2. Onboarding a New Application IaC Monorepo (MCP Platform)
1. Verify monorepo eligibility (**FR-16**): all application infrastructure resides in a single Git repository.
2. Ensure Omada/IAM has created the repository-scoped Entra ID group:
   `AZDO-MCP-IAC-<AppName>-Contributors`
3. Add the repository entry to `terraform/terraform.tfvars` and run `terraform plan` / `terraform apply`.
4. Commit `.azuredevops/pull_request_template.md` to the target monorepo's `main` branch.
5. Run `topdesk-integration/setup-service-hooks.ps1` for the new repository ID.
6. Provide the `omada_entitlement_mapping` Terraform output to the Omada/IAM team to publish in the catalog.

---

## 3. Pull Request Review Procedure (MCP RUN)
1. Confirm **Checkov & Branch Naming Validation** is green.
2. Confirm **TOPdesk Approved & Single-Use Ticket Check** is green; open the linked TOPdesk ticket URL to verify technical scope matches the approved change type.
3. Review the IaC diff for correctness, blast radius, naming, and operational readiness.
4. Approve only when satisfied with the latest commit. Remember: any subsequent push resets your approval automatically (**FR-08**).
5. Complete merge using the controlled merge strategy (Squash / No-fast-forward).

---

## 4. Troubleshooting Common Issues
- **User granted Omada access but gets 403/404 in ADO:**
  - Verify user is in the Entra ID group `AZDO-MCP-IAC-<AppName>-Contributors`.
  - Confirm `terraform apply` mapped that group to the specific repo and project-level Limited Reader permissions.
- **TOPdesk check fails with "Single-use violation":**
  - Inspect `TopdeskPrBindings` table in Azure Storage to see which PR ID claimed the ticket. If the earlier PR was abandoned and API cancellation failed, verify TOPdesk ticket status and resolve via Service Manager / Platform admin.
- **Checkov false positive:**
  - Contributors cannot add inline ignores if disabled/monitored or alter `.checkov.yaml`. MCP Platform reviews exception requests and updates the central `.checkov.yaml` or approved inline suppression policy with an audit reference.
