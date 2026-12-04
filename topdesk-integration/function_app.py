"""Azure Functions app enforcing TOPdesk change control on Azure DevOps PRs.

Implements:
- FR-09 / AC-06: Every PR must reference a valid, approved TOPdesk/ServiceNow ID.
- FR-10 / AC-07: Single-use ticket control (1 ticket -> at most 1 PR).
- FR-11 / AC-08: Abandoned PR automatically cancels its associated ticket.
"""

from __future__ import annotations

import hmac
import json
import logging
import os
import re
from dataclasses import dataclass
from typing import Any, Optional

import azure.functions as func
import requests
from azure.core.exceptions import ResourceExistsError, ResourceNotFoundError
from azure.data.tables import TableClient

app = func.FunctionApp(http_auth_level=func.AuthLevel.FUNCTION)

DEFAULT_TICKET_REGEX = r"\b(TD-\d{4,10}|CHG\d{6,10})\b"
STATUS_GENRE = "topdesk-change-control"
STATUS_NAME = "ticket-validation"


@dataclass(frozen=True)
class Settings:
    """Runtime configuration loaded from Azure Function App Settings / Key Vault."""

    ado_org_url: str
    ado_pat: str
    topdesk_base_url: str
    topdesk_user: str
    topdesk_app_password: str
    table_conn_str: str
    table_name: str = "TopdeskPrBindings"
    webhook_secret: str = ""
    ticket_regex: str = DEFAULT_TICKET_REGEX
    approved_statuses: tuple[str, ...] = ("approved", "in progress", "authorized", "scheduled")
    topdesk_cancel_status: str = "Cancelled"

    @classmethod
    def from_env(cls) -> "Settings":
        raw_statuses = os.environ.get(
            "TOPDESK_APPROVED_STATUSES", "approved,in progress,authorized,scheduled"
        )
        return cls(
            ado_org_url=os.environ["ADO_ORG_URL"].rstrip("/"),
            ado_pat=os.environ["ADO_PAT"],
            topdesk_base_url=os.environ["TOPDESK_BASE_URL"].rstrip("/"),
            topdesk_user=os.environ["TOPDESK_USER"],
            topdesk_app_password=os.environ["TOPDESK_APP_PASSWORD"],
            table_conn_str=os.environ["TICKET_LOCK_STORAGE_CONN"],
            table_name=os.environ.get("TICKET_LOCK_TABLE_NAME", "TopdeskPrBindings"),
            webhook_secret=os.environ.get("ADO_WEBHOOK_SECRET", ""),
            ticket_regex=os.environ.get("TICKET_ID_REGEX", DEFAULT_TICKET_REGEX),
            approved_statuses=tuple(s.strip().lower() for s in raw_statuses.split(",") if s.strip()),
            topdesk_cancel_status=os.environ.get("TOPDESK_CANCEL_STATUS", "Cancelled"),
        )


def extract_ticket_id(pr_resource: dict[str, Any], pattern: str = DEFAULT_TICKET_REGEX) -> Optional[str]:
    """Extract the first matching Ticket ID from PR title, source branch, or description."""
    candidates = [
        pr_resource.get("title") or "",
        pr_resource.get("sourceRefName") or "",
        pr_resource.get("description") or "",
    ]
    compiled = re.compile(pattern, re.IGNORECASE)
    for text in candidates:
        match = compiled.search(text)
        if match:
            return match.group(1).upper()
    return None


def verify_webhook_secret(req: func.HttpRequest, expected_secret: str) -> bool:
    """Validate optional shared secret header sent by Azure DevOps Service Hook."""
    if not expected_secret:
        return True
    provided = req.headers.get("X-MCP-Webhook-Secret", "")
    return hmac.compare_digest(provided, expected_secret)


class TopdeskClient:
    """Client for TOPdesk Change/Incident verification and cancellation."""

    def __init__(self, base_url: str, username: str, app_password: str, timeout: int = 15) -> None:
        self.base_url = base_url.rstrip("/")
        self.auth = (username, app_password)
        self.timeout = timeout

    def get_ticket(self, ticket_id: str) -> Optional[dict[str, Any]]:
        """Fetch ticket details from TOPdesk API (Change endpoint first, Incident fallback)."""
        headers = {"Accept": "application/json"}
        for endpoint in (
            f"{self.base_url}/tas/api/changes/number/{ticket_id}",
            f"{self.base_url}/tas/api/incidents/number/{ticket_id}",
        ):
            resp = requests.get(endpoint, auth=self.auth, headers=headers, timeout=self.timeout)
            if resp.status_code == 200:
                return resp.json()
            if resp.status_code != 404:
                resp.raise_for_status()
        return None

    def is_ticket_approved(self, ticket: dict[str, Any], allowed_statuses: tuple[str, ...]) -> bool:
        """Check whether the TOPdesk ticket is in an approved/actionable state."""
        status_obj = ticket.get("processingStatus") or ticket.get("status") or {}
        if isinstance(status_obj, dict):
            status_name = str(status_obj.get("name", "")).strip().lower()
        else:
            status_name = str(status_obj).strip().lower()
        return status_name in allowed_statuses

    def cancel_ticket(self, ticket_id: str, cancel_status: str, reason: str) -> None:
        """Cancel a TOPdesk ticket and record an audit action note."""
        ticket = self.get_ticket(ticket_id)
        if not ticket:
            logging.warning("Ticket %s not found in TOPdesk during cancellation.", ticket_id)
            return

        ticket_uuid = ticket["id"]
        is_change = "changeType" in ticket or "briefDescription" in ticket
        endpoint = (
            f"{self.base_url}/tas/api/changes/{ticket_uuid}"
            if is_change
            else f"{self.base_url}/tas/api/incidents/id/{ticket_uuid}"
        )
        payload = {
            "processingStatus": {"name": cancel_status},
            "action": reason,
        }
        resp = requests.patch(
            endpoint,
            auth=self.auth,
            headers={"Content-Type": "application/json", "Accept": "application/json"},
            json=payload,
            timeout=self.timeout,
        )
        resp.raise_for_status()


class AdoClient:
    """Client for posting PR Status checks to Azure DevOps."""

    def __init__(self, org_url: str, pat: str, timeout: int = 15) -> None:
        self.org_url = org_url.rstrip("/")
        self.auth = ("", pat)
        self.timeout = timeout

    def post_pr_status(
        self,
        project_id: str,
        repo_id: str,
        pr_id: int,
        state: str,
        description: str,
        target_url: Optional[str] = None,
    ) -> None:
        """Publish PR status check ('succeeded', 'failed', or 'pending') to ADO."""
        url = (
            f"{self.org_url}/{project_id}/_apis/git/repositories/{repo_id}"
            f"/pullRequests/{pr_id}/statuses?api-version=7.1"
        )
        body: dict[str, Any] = {
            "state": state,
            "description": description[:400],
            "context": {
                "name": STATUS_NAME,
                "genre": STATUS_GENRE,
            },
        }
        if target_url:
            body["targetUrl"] = target_url

        resp = requests.post(
            url,
            auth=self.auth,
            headers={"Content-Type": "application/json"},
            json=body,
            timeout=self.timeout,
        )
        resp.raise_for_status()


class TicketLockStore:
    """Atomic Azure Table Storage lock ensuring 1 ticket <-> at most 1 PR (FR-10)."""

    def __init__(self, table_client: TableClient) -> None:
        self.table = table_client

    @classmethod
    def from_connection_string(cls, conn_str: str, table_name: str) -> "TicketLockStore":
        client = TableClient.from_connection_string(conn_str=conn_str, table_name=table_name)
        try:
            client.create_table()
        except ResourceExistsError:
            pass
        return cls(client)

    def claim_ticket_for_pr(self, ticket_id: str, repo_id: str, pr_id: int) -> tuple[bool, str]:
        """Atomically bind ticket_id to (repo_id, pr_id).

        Returns (True, message) if claimed or already bound to this exact PR and active.
        Returns (False, reason) if already bound to a different PR or cancelled.
        """
        pk = "TICKET"
        rk = ticket_id.upper()
        entity = {
            "PartitionKey": pk,
            "RowKey": rk,
            "RepoId": repo_id,
            "PullRequestId": int(pr_id),
            "LifecycleState": "Bound",
        }
        try:
            self.table.create_entity(entity=entity)
            return True, f"Ticket {rk} validated and bound to PR #{pr_id}."
        except ResourceExistsError:
            existing = self.table.get_entity(partition_key=pk, row_key=rk)
            if existing.get("LifecycleState") == "Cancelled":
                return False, f"Ticket {rk} was cancelled after a previous PR was abandoned."
            bound_repo = existing.get("RepoId")
            bound_pr = int(existing.get("PullRequestId", -1))
            if bound_repo == repo_id and bound_pr == int(pr_id):
                return True, f"Ticket {rk} verified for PR #{pr_id}."
            return (
                False,
                f"Single-use violation (FR-10): Ticket {rk} is already bound to PR #{bound_pr}.",
            )

    def mark_ticket_cancelled(self, ticket_id: str, repo_id: str, pr_id: int) -> bool:
        """Mark a ticket binding as Cancelled when its bound PR is abandoned."""
        pk = "TICKET"
        rk = ticket_id.upper()
        try:
            existing = self.table.get_entity(partition_key=pk, row_key=rk)
        except ResourceNotFoundError:
            return False

        if existing.get("RepoId") != repo_id or int(existing.get("PullRequestId", -1)) != int(pr_id):
            return False

        existing["LifecycleState"] = "Cancelled"
        self.table.update_entity(entity=existing)
        return True


def evaluate_pr_ticket(
    payload: dict[str, Any],
    settings: Settings,
    topdesk: TopdeskClient,
    ado: AdoClient,
    lock_store: TicketLockStore,
) -> tuple[int, dict[str, str]]:
    """Core handler logic for PR creation/update ticket validation."""
    resource = payload.get("resource") or {}
    repo = resource.get("repository") or {}
    project = repo.get("project") or {}

    project_id = project.get("id", "")
    repo_id = repo.get("id", "")
    pr_id = resource.get("pullRequestId")

    if not (project_id and repo_id and pr_id):
        return 400, {"error": "Missing required ADO pullRequestId, repository.id, or project.id"}

    if resource.get("status") == "abandoned":
        return 200, {"status": "ignored_abandoned"}

    ticket_id = extract_ticket_id(resource, settings.ticket_regex)
    if not ticket_id:
        msg = "Missing valid TOPdesk/ServiceNow Ticket ID in PR title, branch, or description (FR-09)."
        ado.post_pr_status(project_id, repo_id, int(pr_id), "failed", msg)
        return 200, {"status": "failed", "reason": msg}

    ticket = topdesk.get_ticket(ticket_id)
    if not ticket:
        msg = f"Ticket {ticket_id} was not found in TOPdesk."
        ado.post_pr_status(project_id, repo_id, int(pr_id), "failed", msg)
        return 200, {"status": "failed", "reason": msg}

    if not topdesk.is_ticket_approved(ticket, settings.approved_statuses):
        msg = f"Ticket {ticket_id} is not in an approved state for implementation."
        ado.post_pr_status(project_id, repo_id, int(pr_id), "failed", msg)
        return 200, {"status": "failed", "reason": msg}

    claimed, claim_msg = lock_store.claim_ticket_for_pr(ticket_id, repo_id, int(pr_id))
    if not claimed:
        ado.post_pr_status(project_id, repo_id, int(pr_id), "failed", claim_msg)
        return 200, {"status": "failed", "reason": claim_msg}

    ticket_url = f"{settings.topdesk_base_url}/tas/secure/mango/window/0?id={ticket.get('id', '')}"
    ado.post_pr_status(project_id, repo_id, int(pr_id), "succeeded", claim_msg, target_url=ticket_url)
    return 200, {"status": "succeeded", "ticket_id": ticket_id, "message": claim_msg}


def handle_pr_abandoned(
    payload: dict[str, Any],
    settings: Settings,
    topdesk: TopdeskClient,
    lock_store: TicketLockStore,
) -> tuple[int, dict[str, str]]:
    """Core handler logic for cancelling the bound TOPdesk ticket on PR abandonment."""
    resource = payload.get("resource") or {}
    if resource.get("status") != "abandoned":
        return 200, {"status": "ignored_not_abandoned"}

    repo = resource.get("repository") or {}
    repo_id = repo.get("id", "")
    pr_id = resource.get("pullRequestId")
    if not (repo_id and pr_id):
        return 400, {"error": "Missing repository.id or pullRequestId"}

    ticket_id = extract_ticket_id(resource, settings.ticket_regex)
    if not ticket_id:
        return 200, {"status": "no_ticket_referenced"}

    cancelled_binding = lock_store.mark_ticket_cancelled(ticket_id, repo_id, int(pr_id))
    if not cancelled_binding:
        return 200, {"status": "ignored_unbound_ticket", "ticket_id": ticket_id}

    reason = (
        f"Automatically cancelled because Azure DevOps Pull Request #{pr_id} "
        f"(repo {repo.get('name', repo_id)}) was abandoned (FR-11)."
    )
    topdesk.cancel_ticket(ticket_id, settings.topdesk_cancel_status, reason)
    return 200, {"status": "ticket_cancelled", "ticket_id": ticket_id}


@app.route(route="pr-ticket-check", methods=["POST"])
def pr_ticket_check(req: func.HttpRequest) -> func.HttpResponse:
    """HTTP trigger for ADO PR created/updated events to validate TOPdesk ticket."""
    settings = Settings.from_env()
    if not verify_webhook_secret(req, settings.webhook_secret):
        return func.HttpResponse("Unauthorized", status_code=401)

    try:
        payload = req.get_json()
    except ValueError:
        return func.HttpResponse("Invalid JSON payload", status_code=400)

    topdesk = TopdeskClient(settings.topdesk_base_url, settings.topdesk_user, settings.topdesk_app_password)
    ado = AdoClient(settings.ado_org_url, settings.ado_pat)
    lock_store = TicketLockStore.from_connection_string(settings.table_conn_str, settings.table_name)

    code, body = evaluate_pr_ticket(payload, settings, topdesk, ado, lock_store)
    return func.HttpResponse(json.dumps(body), status_code=code, mimetype="application/json")


@app.route(route="pr-abandoned", methods=["POST"])
def pr_abandoned(req: func.HttpRequest) -> func.HttpResponse:
    """HTTP trigger for ADO PR updated events to cancel ticket when PR is abandoned."""
    settings = Settings.from_env()
    if not verify_webhook_secret(req, settings.webhook_secret):
        return func.HttpResponse("Unauthorized", status_code=401)

    try:
        payload = req.get_json()
    except ValueError:
        return func.HttpResponse("Invalid JSON payload", status_code=400)

    topdesk = TopdeskClient(settings.topdesk_base_url, settings.topdesk_user, settings.topdesk_app_password)
    lock_store = TicketLockStore.from_connection_string(settings.table_conn_str, settings.table_name)

    code, body = handle_pr_abandoned(payload, settings, topdesk, lock_store)
    return func.HttpResponse(json.dumps(body), status_code=code, mimetype="application/json")
