# Controlled Application Team Access to IaC Repositories

Automated Terraform + governance solution for controlled self-service IaC contributions in Azure DevOps (pilot: **1–2 LIMA repos** in `de-lima`, easily extensible to additional repositories).

## Scope & Architecture Alignment
- **1 Entra ID Group per Team (`terraform/`):** Created by MCP following `App-MCP-CO-ADO_PRJ_<projectname>_<role>` (`teams` map), mapped once into **Omada**, and granted repo-level contributor access only to explicitly onboarded repositories (`repositories` map).
- **Easy Automated Extension:** Adding another repository only requires adding one entry in `repositories` (`repo_name`, `authorized_teams`, `protected_branches`, `checkov_build_definition_id`) and running `terraform apply` — no new Entra ID groups or Omada roles needed.
- **Repo Isolation & Branch Policies (`terraform/`):**
  - Contributors get `Read`, `CreateBranch`, `GenericContribute`, and `PullRequestContribute` **only** on onboarded repositories.
  - Direct pushes to `main` and permission/policy edits are denied.
  - **MCP RUN** is the mandatory PR reviewer (and validates Checkov + ServiceNow ticket); votes reset on new commits.
  - **Pipeline YAML Protection:** Edits to pipeline YAML or Checkov configs inside the repo trigger mandatory **MCP Platform** approval via path-filtered auto-reviewers (`/.azuredevops/*`).
  - **Squash Merge Only** enforced.
- **Checkov:** Uses the onboarded repo's Checkov pipeline as required Build Validation (Checkov is added only to onboarded repos that lack it; MCP RUN confirms Checkov is active).
- **ServiceNow Traceability (Q1 Manual / Q2 Automated):**
  - In Q1, MCP RUN manually verifies the **ServiceNow (SNOW)** ticket before approving, closes it after merge, and cancels matching SNOW requests if a PR is abandoned.
  - `topdesk-integration/` and `pipelines/` are retained as optional reference scaffolding for Q2 automation / central pipeline migration.
- **Documentation (`docs/` & `repo-templates/`):** Contribution Guide ready to publish to **Inner Source**, plus the MCP RUN operational runbook and PR template.
