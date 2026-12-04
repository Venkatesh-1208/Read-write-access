# Application Infrastructure Contribution Guide

> **Scope (FR-16):** This guide applies to authorized Application Team members contributing to **monorepo** application Infrastructure-as-Code (IaC) repositories inside the MCP Azure DevOps project.

---

## 1. Requesting Repository Access via Omada (FR-02)
1. Log in to the **Omada Identity Portal**.
2. Search for the repository entitlement matching your application, e.g.:
   `AZDO-MCP-IAC-<ApplicationName>-Contributors`
3. Submit the access request with business justification.
4. Wait for the Omada approval workflow to complete. Once approved, access is automatically provisioned to your **specific application repository only** (typically within 15–30 minutes via Entra ID sync).
5. **Deprovisioning:** Access is revoked via Omada when you leave the team or during periodic access reviews.

---

## 2. Granted vs. Prohibited Permissions (FR-04, FR-05, FR-13, FR-14, FR-15, AC-11)

| Permitted Actions | Prohibited Actions |
|---|---|
| Read and clone your authorized IaC repository | Access unrelated application IaC repositories |
| Create working branches following the naming standard | Push directly to protected branches (`main`, `prod`) |
| Commit and push code to your working branch | Force-push or bypass branch/PR policies |
| Create Pull Requests & view Checkov build logs | Approve Pull Requests (including your own) |
| Resolve PR review comments | Modify Azure DevOps access rights or permissions |
| | Modify or delete validation/deployment pipelines or `.checkov.yaml` |

---

## 3. Step-by-Step Contribution Workflow

### Step 1: Ensure You Have an Approved TOPdesk Ticket
Before creating a PR, an approved TenneT **TOPdesk/ServiceNow** request must exist for the change.
- **One-Ticket-to-One-PR Rule (FR-10):** A ticket ID can authorize **only one** Pull Request. Reusing a ticket ID from another PR will automatically fail PR validation.

### Step 2: Clone the Authorized Repository
```bash
git clone https://dev.azure.com/<org>/<project>/_git/<your-app-iac-repo>
cd <your-app-iac-repo>
git checkout main
git pull origin main
```

### Step 3: Create a Standardized Working Branch (FR-12)
Branches **must** match the following naming convention:
```text
^(feature|fix|hotfix)/TD-<ticket-digits>-<lowercase-kebab-description>$
```
Example:
```bash
git checkout -b feature/TD-12345-add-keyvault-access
```

### Step 4: Implement, Commit, and Push Changes
```bash
# Make your Terraform/Bicep changes, then:
git add .
git commit -m "TD-12345: Add Key Vault private endpoint configuration"
git push -u origin feature/TD-12345-add-keyvault-access
```

### Step 5: Create a Pull Request & Reference the Ticket ID (FR-09)
1. In Azure DevOps, open **Repos → Pull Requests → New Pull Request**.
2. Select your working branch as source and `main` (or target protected branch) as target.
3. Include the exact Ticket ID (e.g. `TD-12345`) in the **PR Title** and complete the PR template.

---

## 4. Automated Validations & Handling Checkov Findings (FR-07)
Every PR automatically runs:
1. **Branch Naming & Governance Guardrail:** Confirms branch name format and verifies no pipeline/governance files were altered.
2. **Checkov Security Scan:** Scans IaC files against MCP security policies.
   - If Checkov fails, inspect the **Checks / Tests** tab on your PR.
   - Fix the non-compliant configuration on your local branch, commit, and push again.
   - A PR **cannot** be merged while Checkov validation is failing.
3. **TOPdesk Ticket Validation:** Confirms the referenced ticket exists, is approved, and is not bound to another PR.

---

## 5. Review, Approval Reset & PR Abandonment (FR-06, FR-08, FR-11)
- **Exclusive Approval Authority:** Only the **MCP RUN Team** is automatically added as a required reviewer and authorized to approve your PR.
- **Approval Reset:** If you push any new commit after MCP RUN approves your PR, **all existing approvals are automatically reset**, and MCP RUN must re-review and re-approve the latest revision.
- **Abandoned Pull Requests:** If you **Abandon** a Pull Request, the associated TOPdesk ticket is **automatically cancelled**. You must raise a new approved TOPdesk request for any subsequent PR.

---

## 6. Support & Escalation
If you encounter access issues, blocked pipeline runs, or believe a Checkov finding is a false positive:
- **Access requests / provisioning issues:** Contact the **Omada / IAM Support Desk**.
- **PR review / technical questions:** Tag **MCP RUN** in the Pull Request comments.
- **Checkov policy exceptions, pipeline errors, or TOPdesk webhook issues:** Raise a request to the **MCP Platform Team** via the standard support channel.
