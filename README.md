# Controlled Application Team Access to IaC Repositories

Implementation for controlled self-service IaC contributions in Azure DevOps (pilot: **LIMA Team**), aligned with Architecture decisions.

## Scope & Architecture Alignment
- **Entra ID Groups (`terraform/`):** Created by MCP following `App-MCP-CO-ADO_PRJ_<projectname>_<role>`, then mapped into **Omada** roles for self-service requests.
- **Repo Isolation & Branch Policies (`terraform/`):**
  - Contributors get `Read`, `CreateBranch`, `GenericContribute`, and `PullRequestContribute` **only** on their authorized monorepo.
  - Direct pushes to `main` and permission/policy edits are denied.
  - **MCP RUN** is the sole mandatory PR reviewer; votes reset on new commits.
  - **Pipeline YAML Protection:** Edits to pipeline YAML or Checkov configs inside the repo trigger mandatory **MCP Platform** approval via path-filtered auto-reviewers.
  - **Squash Merge Only** enforced.
- **Checkov & Branch Naming:** Uses the repo's existing Checkov validation pipeline as a required PR Build Validation policy; `feature/...` branch naming is documented in the procedure.
- **ServiceNow Traceability (Q1 Manual / Q2 Automated):**
  - In Q1, MCP RUN manually verifies the **ServiceNow (SNOW)** ticket before approving, closes it after merge, and cancels matching SNOW requests if a PR is abandoned.
  - `topdesk-integration/` and `pipelines/` are retained as optional reference scaffolding for the planned Q2 ITSM automation / central platform repo story.
- **Documentation (`docs/` & `repo-templates/`):** Contribution Guide ready to publish to **Inner Source**, plus the MCP RUN operational runbook and PR template.
