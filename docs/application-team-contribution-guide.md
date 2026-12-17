# Application Infrastructure Contribution Guide (Inner Source)

> **Scope (FR-16):** This guide applies to authorized Application Team members (starting with the **LIMA Team** pilot) contributing to **monorepo** application Infrastructure-as-Code (IaC) repositories in Azure DevOps.

---

## 1. Requesting Repository Access via Omada (FR-02)
1. Log in to the **Omada Identity Portal**.
2. Request your team's Omada role mapped to its Entra ID group:
   `App-MCP-CO-ADO_PRJ_<projectname>_<role>`
   *(Pilot example for LIMA: `App-MCP-CO-ADO_PRJ_de-lima_LIMA_Contributor`)*
3. Submit the request with business justification and wait for approval.
4. Once approved, access is provisioned **only to your team's explicitly onboarded repositories** (typically within 15–30 minutes via Entra ID sync). Unrelated repositories remain inaccessible.
5. **Deprovisioning:** Access is revoked via Omada when you leave the team or during periodic access reviews.

---

## 2. Granted vs. Prohibited Permissions (FR-04, FR-05, FR-13, FR-14, FR-15, AC-11)

| Permitted Actions | Prohibited Actions |
|---|---|
| Read and clone your authorized IaC repository | Access unrelated application IaC repositories |
| Create `feature/...` working branches | Push directly to protected branches (`main`, `prod`) |
| Commit and push code to your working branch | Force-push or bypass branch/PR policies |
| Create Pull Requests & view Checkov build logs | Approve Pull Requests (including your own) |
| Resolve PR review comments | Modify Azure DevOps access rights or branch policies |
| | Modify pipeline YAML or Checkov configs without MCP Platform approval |

---

## 3. Step-by-Step Contribution Workflow

### Step 1: Ensure You Have an Approved ServiceNow (SNOW) Ticket
Before creating a PR, an approved **ServiceNow** request/change must exist for the infrastructure change.
- **One-Ticket-to-One-PR Rule (FR-10):** A ServiceNow ticket must be used for **only one** Pull Request. MCP RUN will verify the ticket before approving the PR.

### Step 2: Clone the Authorized Repository
```bash
git clone https://dev.azure.com/<org>/<project>/_git/<your-app-iac-repo>
cd <your-app-iac-repo>
git checkout main
git pull origin main
```

### Step 3: Create a `feature/...` Working Branch (FR-12)
All working branches for pull requests **must** start with `feature/`:
```bash
git checkout -b feature/<SNOW-ticket-or-short-description>
# Example:
git checkout -b feature/CHG0012345-add-keyvault-access
```

### Step 4: Implement, Commit, and Push Changes
```bash
git add .
git commit -m "CHG0012345: Add Key Vault private endpoint configuration"
git push -u origin feature/CHG0012345-add-keyvault-access
```

### Step 5: Create a Pull Request & Reference the ServiceNow ID (FR-09)
1. In Azure DevOps, open **Repos → Pull Requests → New Pull Request**.
2. Select your `feature/...` branch as source and `main` (or target protected branch) as target.
3. Enter your **ServiceNow Ticket ID** in the PR title and complete the PR template.

---

## 4. Automated Validations & Handling Checkov Findings (FR-07)
- **Checkov Security Scan:** Runs automatically on every PR.
  - If Checkov fails, open the PR **Checks / Pipeline logs**, fix the issue locally on your `feature/...` branch, commit, and push again.
  - A PR **cannot** be merged while Checkov fails.
- **Pipeline / Checkov File Protection:** If a PR edits any pipeline YAML (`.yml`/`.yaml`) or Checkov config file, Azure DevOps automatically requires **MCP Platform** approval before merge.

---

## 5. Review, Approval Reset, Squash Merge & PR Abandonment (FR-06, FR-08, FR-11)
- **Exclusive Approval Authority:** Only the **MCP RUN Team** is authorized to provide the mandatory PR approval (after verifying your ServiceNow ticket and reviewing the technical IaC diff).
- **Approval Reset:** Pushing any new commit after MCP RUN approves **automatically resets all existing approvals**, requiring a fresh MCP RUN review.
- **Merge Strategy:** All approved PRs are completed using **Squash merge** only.
- **Abandoned Pull Requests:** If you **Abandon** a Pull Request, notify MCP RUN / cancel the matching **ServiceNow** ticket so abandoned work does not leave an open change request.

---

## 6. Support & Escalation
- **Access requests / provisioning issues:** Contact the **Omada / IAM Support Desk**.
- **PR review, ServiceNow check, or merge questions:** Tag **MCP RUN** in the Pull Request comments.
- **Checkov policy exceptions or pipeline issues:** Contact the **MCP Platform Team** via the standard support channel.
