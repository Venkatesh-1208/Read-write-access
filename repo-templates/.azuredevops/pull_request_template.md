## Change Traceability (Mandatory - FR-09 / FR-10)
- **ServiceNow (SNOW) Ticket ID:** `CHGxxxxxxx` <!-- Paste your approved ServiceNow Change/Request ID -->
- **Target Environment(s):** <!-- e.g., dev / acc / prod -->

> **Important Governance Rules:**
> - **Branch Naming:** Source branch must follow `feature/<short-description-or-ticket>` (e.g., `feature/CHG0012345-add-subnet`).
> - **One Ticket = One Pull Request:** Do not reuse a ServiceNow ticket already associated with another active or completed PR. MCP RUN verifies the ServiceNow ticket before approval.
> - **Abandonment:** If you abandon this PR, ensure the corresponding ServiceNow request is cancelled (notify MCP RUN / cancel matching SNOW request).
> - **Approvals & Merge:** Only **MCP RUN** can approve this PR, and merges use **Squash merge**. Any new commit pushed after approval automatically resets all existing approvals.
> - **Pipeline / Checkov Files:** Modifying pipeline YAML or Checkov config files triggers mandatory **MCP Platform** review.

## Summary of Infrastructure Changes
<!-- Describe what Azure/IaC resources are added, modified, or removed and why -->

## Contributor Pre-Flight Checklist
- [ ] Branch follows standard naming: `feature/<ticket-or-short-description>`.
- [ ] Approved ServiceNow (SNOW) ticket ID is referenced above and has not been used for another PR.
- [ ] Validated locally with `terraform validate` / `bicep build` (if applicable).
- [ ] Confirmed Checkov security validation passes on the PR.
- [ ] Confirmed this PR does **not** alter pipeline YAML, Checkov config, branch policies, or access permissions without MCP Platform approval.
