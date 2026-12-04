"""Unit tests for TOPdesk PR ticket validation, single-use lock, and abandonment cancellation."""

import sys
import types
import unittest
from unittest.mock import MagicMock

# Allow running unit tests locally without installing Azure Function runtime packages.
if "azure.functions" not in sys.modules:
    azure_mod = types.ModuleType("azure")
    func_mod = types.ModuleType("azure.functions")
    func_mod.AuthLevel = types.SimpleNamespace(FUNCTION="FUNCTION")
    func_mod.HttpRequest = object
    func_mod.HttpResponse = object

    class _DummyFunctionApp:
        def __init__(self, *args, **kwargs):
            pass

        def route(self, *args, **kwargs):
            return lambda fn: fn

    func_mod.FunctionApp = _DummyFunctionApp
    core_mod = types.ModuleType("azure.core")
    exc_mod = types.ModuleType("azure.core.exceptions")

    class ResourceExistsError(Exception):
        pass

    class ResourceNotFoundError(Exception):
        pass

    exc_mod.ResourceExistsError = ResourceExistsError
    exc_mod.ResourceNotFoundError = ResourceNotFoundError
    data_mod = types.ModuleType("azure.data")
    tables_mod = types.ModuleType("azure.data.tables")
    tables_mod.TableClient = MagicMock()

    sys.modules.setdefault("azure", azure_mod)
    sys.modules["azure.functions"] = func_mod
    sys.modules.setdefault("azure.core", core_mod)
    sys.modules["azure.core.exceptions"] = exc_mod
    sys.modules.setdefault("azure.data", data_mod)
    sys.modules["azure.data.tables"] = tables_mod

if "requests" not in sys.modules:
    sys.modules["requests"] = MagicMock()

from azure.core.exceptions import ResourceExistsError, ResourceNotFoundError

from function_app import (
    Settings,
    TicketLockStore,
    evaluate_pr_ticket,
    extract_ticket_id,
    handle_pr_abandoned,
)


class FakeTableClient:
    """In-memory TableClient test double."""

    def __init__(self) -> None:
        self.rows: dict[tuple[str, str], dict] = {}

    def create_entity(self, entity: dict) -> None:
        key = (entity["PartitionKey"], entity["RowKey"])
        if key in self.rows:
            raise ResourceExistsError("Entity already exists")
        self.rows[key] = dict(entity)

    def get_entity(self, partition_key: str, row_key: str) -> dict:
        key = (partition_key, row_key)
        if key not in self.rows:
            raise ResourceNotFoundError("Not found")
        return dict(self.rows[key])

    def update_entity(self, entity: dict) -> None:
        key = (entity["PartitionKey"], entity["RowKey"])
        self.rows[key] = dict(entity)


def make_settings() -> Settings:
    return Settings(
        ado_org_url="https://dev.azure.com/tennet-mcp",
        ado_pat="fake-pat",
        topdesk_base_url="https://topdesk.example.internal",
        topdesk_user="svc-mcp",
        topdesk_app_password="secret",
        table_conn_str="UseDevelopmentStorage=true",
    )


def make_pr_payload(pr_id: int = 101, title: str = "TD-12345 Add subnet", status: str = "active") -> dict:
    return {
        "resource": {
            "pullRequestId": pr_id,
            "status": status,
            "title": title,
            "sourceRefName": "refs/heads/feature/TD-12345-add-subnet",
            "description": "Implements approved subnet change.",
            "repository": {
                "id": "repo-uuid-1",
                "name": "app-billing-portal-iac",
                "project": {"id": "proj-uuid-1"},
            },
        }
    }


class TestTopdeskPrControl(unittest.TestCase):
    def test_extract_ticket_id_from_title_or_branch(self) -> None:
        pr = {"title": "Update NSG", "sourceRefName": "refs/heads/feature/td-98765-nsg"}
        self.assertEqual(extract_ticket_id(pr), "TD-98765")

    def test_missing_ticket_id_posts_failed_status(self) -> None:
        settings = make_settings()
        topdesk = MagicMock()
        ado = MagicMock()
        store = TicketLockStore(FakeTableClient())

        payload = make_pr_payload(title="Update storage", pr_id=50)
        payload["resource"]["sourceRefName"] = "refs/heads/feature/no-ticket"

        code, body = evaluate_pr_ticket(payload, settings, topdesk, ado, store)
        self.assertEqual(code, 200)
        self.assertEqual(body["status"], "failed")
        ado.post_pr_status.assert_called_once()
        self.assertEqual(ado.post_pr_status.call_args.args[3], "failed")

    def test_valid_ticket_succeeds_and_blocks_second_pr(self) -> None:
        settings = make_settings()
        topdesk = MagicMock()
        topdesk.get_ticket.return_value = {"id": "uuid-td-1", "processingStatus": {"name": "Approved"}}
        topdesk.is_ticket_approved.return_value = True
        ado = MagicMock()
        store = TicketLockStore(FakeTableClient())

        # First PR claims TD-12345
        code1, body1 = evaluate_pr_ticket(make_pr_payload(pr_id=101), settings, topdesk, ado, store)
        self.assertEqual(code1, 200)
        self.assertEqual(body1["status"], "succeeded")

        # Re-evaluating the SAME PR #101 remains valid (idempotent on new commits)
        code_same, body_same = evaluate_pr_ticket(make_pr_payload(pr_id=101), settings, topdesk, ado, store)
        self.assertEqual(code_same, 200)
        self.assertEqual(body_same["status"], "succeeded")

        # Second PR #102 reusing TD-12345 MUST fail (FR-10 / AC-07)
        code2, body2 = evaluate_pr_ticket(make_pr_payload(pr_id=102), settings, topdesk, ado, store)
        self.assertEqual(code2, 200)
        self.assertEqual(body2["status"], "failed")
        self.assertIn("Single-use violation", body2["reason"])

    def test_abandoned_pr_cancels_bound_ticket_and_blocks_reuse(self) -> None:
        settings = make_settings()
        topdesk = MagicMock()
        topdesk.get_ticket.return_value = {"id": "uuid-td-1", "processingStatus": {"name": "Approved"}}
        topdesk.is_ticket_approved.return_value = True
        ado = MagicMock()
        store = TicketLockStore(FakeTableClient())

        # Bind PR #101
        evaluate_pr_ticket(make_pr_payload(pr_id=101), settings, topdesk, ado, store)

        # Abandon PR #101 (FR-11 / AC-08)
        abandoned_payload = make_pr_payload(pr_id=101, status="abandoned")
        code, body = handle_pr_abandoned(abandoned_payload, settings, topdesk, store)
        self.assertEqual(code, 200)
        self.assertEqual(body["status"], "ticket_cancelled")
        topdesk.cancel_ticket.assert_called_once()

        # Subsequent PR attempting to reuse cancelled ticket fails
        code_reuse, body_reuse = evaluate_pr_ticket(make_pr_payload(pr_id=103), settings, topdesk, ado, store)
        self.assertEqual(code_reuse, 200)
        self.assertEqual(body_reuse["status"], "failed")


if __name__ == "__main__":
    unittest.main()
