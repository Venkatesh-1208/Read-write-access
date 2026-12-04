# Controlled Application Team Access to IaC Repositories

End-to-end reference implementation for controlled self-service IaC contributions in Azure DevOps with Omada IAM, Checkov, TOPdesk change control, and MCP RUN exclusive approval.

## Directory Structure
- `terraform/` — Azure DevOps + Entra ID RBAC, repository isolation, pipeline protection, and branch policies.
- `pipelines/` — Locked MCP Platform PR validation pipeline (branch naming check + Checkov scan).
- `topdesk-integration/` — Python Azure Function enforcing TOPdesk approval, 1-ticket-to-1-PR lock, and automatic ticket cancellation on PR abandonment, plus ADO Service Hook setup script.
- `repo-templates/` — Standardized `.azuredevops/pull_request_template.md` for onboarded monorepos.
- `docs/` — Application Team Contribution Guide (FR-17) and MCP RUN / Platform Operational Runbook.

## Deployment Order
1. Deploy `pipelines/` into your locked MCP Platform repository and create the ADO pipeline inside folder `\MCP-Validation`.
2. Deploy `topdesk-integration/` to an Azure Function App + Azure Storage Account.
3. Update `terraform/terraform.tfvars` and run `terraform init && terraform apply`.
4. Run `topdesk-integration/setup-service-hooks.ps1` for each onboarded repository.
5. Publish `docs/application-team-contribution-guide.md` and hand `omada_entitlement_mapping` output to Omada/IAM.
