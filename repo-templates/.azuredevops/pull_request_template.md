## Change Traceability (Mandatory - FR-09 / FR-10)
- **TOPdesk / ServiceNow Ticket ID:** `TD-XXXXX`
- **Target Environment(s):** <!-- e.g., dev / acc / prod -->

> **Important Rules:**
> - **One Ticket = One Pull Request:** Do not reuse a ticket ID already associated with another active or completed PR.
> - **Abandonment:** Abandoning this PR automatically cancels the linked ticket.
> - **Approvals:** Only the **MCP RUN Team** can approve this PR. Any new commit pushed after approval automatically resets all existing approvals.

## Summary of Infrastructure Changes
<!-- Describe what Azure/IaC resources are added, modified, or removed and why -->

## Contributor Pre-Flight Checklist
- [ ] Branch follows standard naming: `feature/TD-<id>-<short-description>` (or `fix/` / `hotfix/`).
- [ ] Validated locally with `terraform validate` / `bicep build` (if applicable).
- [ ] Checked for Checkov compliance locally (no hardcoded secrets, public storage, or unencrypted endpoints).
- [ ] Confirmed this PR does **not** alter pipelines, branch policies, or access permissions.
