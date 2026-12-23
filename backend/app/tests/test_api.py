from unittest.mock import AsyncMock, patch
from fastapi.testclient import TestClient
from app.main import app

client = TestClient(app)


def test_health_endpoint():
    resp = client.get("/health")
    assert resp.status_code == 200
    assert resp.json()["status"] == "ok"


def test_api_status_endpoint():
    resp = client.get("/api/v1/status")
    assert resp.status_code == 200
    body = resp.json()
    assert body["status"] == "ok"
    assert body["api_version"] == "v1"
    assert "supabase_configured" in body


def test_nearby_shelters_validates_coordinates():
    resp = client.post(
        "/api/v1/shelters/nearby",
        headers={"Authorization": "Bearer fake-jwt"},
        json={"lat": 120.0, "lng": 76.0, "radius_km": 10},
    )
    assert resp.status_code == 422


def test_protected_endpoints_reject_missing_jwt():
    paths = [
        ("GET", "/api/v1/auth/me"),
        ("GET", "/api/v1/shelters"),
        ("GET", "/api/v1/shelters/sh-1"),
        ("POST", "/api/v1/shelters"),
        ("PATCH", "/api/v1/shelters/sh-1"),
        ("POST", "/api/v1/shelters/sh-1/occupancy"),
        ("POST", "/api/v1/shelters/sh-1/toggle-active"),
        ("GET", "/api/v1/volunteers/tasks"),
        ("GET", "/api/v1/ngos/organizations"),
        ("GET", "/api/v1/ngos/campaigns"),
        ("GET", "/api/v1/ngos/inventory"),
        ("GET", "/api/v1/ngos/distributions"),
        ("GET", "/api/v1/incidents"),
        ("GET", "/api/v1/alerts"),
        ("GET", "/api/v1/sos"),
        ("GET", "/api/v1/gis/flood-risk-zones"),
    ]
    for method, path in paths:
        resp = client.request(method, path)
        assert resp.status_code == 401, f"{method} {path} returned {resp.status_code}"


def test_get_shelter_not_found():
    with patch(
        "app.api.v1.shelters.SupabaseProxyClient.request",
        new_callable=AsyncMock,
        return_value=[],
    ):
        resp = client.get(
            "/api/v1/shelters/missing-id",
            headers={"Authorization": "Bearer fake-jwt"},
        )
    assert resp.status_code == 404


def test_shelter_rpcs_forward_exact_names_and_params():
    mock_rpc = AsyncMock(return_value={"id": "sh-1", "name": "Test Camp"})
    with patch("app.api.v1.shelters.SupabaseProxyClient.rpc", mock_rpc):
        # Create
        r1 = client.post(
            "/api/v1/shelters",
            headers={"Authorization": "Bearer fake-jwt"},
            json={
                "name": "Test Camp",
                "address": "Kollam",
                "latitude": 8.89,
                "longitude": 76.61,
                "max_capacity": 100,
            },
        )
        assert r1.status_code == 201
        assert mock_rpc.call_args.args[0] == "create_shelter"
        assert mock_rpc.call_args.args[1]["p_max_capacity"] == 100

        # Update (calls RPC, not raw table PATCH)
        r2 = client.patch(
            "/api/v1/shelters/sh-1",
            headers={"Authorization": "Bearer fake-jwt"},
            json={"name": "Updated Camp"},
        )
        assert r2.status_code == 200
        assert mock_rpc.call_args.args[0] == "update_shelter"
        assert mock_rpc.call_args.args[1]["p_shelter_id"] == "sh-1"

        # Occupancy
        r3 = client.post(
            "/api/v1/shelters/sh-1/occupancy",
            headers={"Authorization": "Bearer fake-jwt"},
            json={"current_occupancy": 25},
        )
        assert r3.status_code == 200
        assert mock_rpc.call_args.args[0] == "update_shelter_occupancy"
        assert mock_rpc.call_args.args[1]["p_current_occupancy"] == 25

        # Toggle active
        r4 = client.post(
            "/api/v1/shelters/sh-1/toggle-active",
            headers={"Authorization": "Bearer fake-jwt"},
            json={"is_active": False},
        )
        assert r4.status_code == 200
        assert mock_rpc.call_args.args[0] == "toggle_shelter_active"
        assert mock_rpc.call_args.args[1]["p_is_active"] is False


def test_volunteer_claim_validates_payload():
    resp = client.post(
        "/api/v1/volunteers/tasks/task-1/claim",
        headers={"Authorization": "Bearer fake-jwt"},
        json={"client_request_id": ""},
    )
    assert resp.status_code == 422


def test_ngo_distribution_rejects_non_positive_quantity():
    resp = client.post(
        "/api/v1/ngos/distributions",
        headers={"Authorization": "Bearer fake-jwt"},
        json={"inventory_item_id": "item-1", "quantity": 0},
    )
    assert resp.status_code == 422


def test_incident_list_includes_reporter_join():
    mock_req = AsyncMock(return_value=[])
    with patch("app.api.v1.incidents.SupabaseProxyClient.request", mock_req):
        resp = client.get(
            "/api/v1/incidents", headers={"Authorization": "Bearer fake-jwt"}
        )
    assert resp.status_code == 200
    params = mock_req.call_args.kwargs["params"]
    assert "reporter:profiles!incidents_reporter_id_fkey" in params["select"]


def test_incident_submit_and_review_use_rpcs():
    mock_rpc = AsyncMock(return_value={"id": "inc-1", "status": "pending"})
    with patch("app.api.v1.incidents.SupabaseProxyClient.rpc", mock_rpc):
        r_sub = client.post(
            "/api/v1/incidents",
            headers={"Authorization": "Bearer fake-jwt"},
            json={
                "client_request_id": "req-inc-1",
                "type": "flood",
                "title": "Road flooded",
                "area": "Karicode",
                "description": "Knee deep water",
                "latitude": 8.91,
                "longitude": 76.63,
            },
        )
        assert r_sub.status_code == 201
        assert mock_rpc.call_args.args[0] == "submit_incident_report"
        assert mock_rpc.call_args.args[1]["p_client_request_id"] == "req-inc-1"

        r_rev = client.post(
            "/api/v1/incidents/inc-1/review",
            headers={"Authorization": "Bearer fake-jwt"},
            json={"action": "verify", "assigned_team": "Team A", "note": "Confirmed"},
        )
        assert r_rev.status_code == 200
        assert mock_rpc.call_args.args[0] == "review_incident_report"
        assert mock_rpc.call_args.args[1]["p_incident_id"] == "inc-1"


def test_alerts_active_validates_and_forwards_rpc():
    r_bad = client.post(
        "/api/v1/alerts/active",
        headers={"Authorization": "Bearer fake-jwt"},
        json={"lat": 999.0, "lng": 76.6},
    )
    assert r_bad.status_code == 422

    mock_rpc = AsyncMock(return_value=[{"id": "alert-1"}])
    with patch("app.api.v1.alerts.SupabaseProxyClient.rpc", mock_rpc):
        r_ok = client.post(
            "/api/v1/alerts/active",
            headers={"Authorization": "Bearer fake-jwt"},
            json={"lat": 8.89, "lng": 76.61, "district": "Kollam", "include_historical": False},
        )
    assert r_ok.status_code == 200
    assert mock_rpc.call_args.args[0] == "get_active_alerts_for_location"
    assert mock_rpc.call_args.args[1] == {
        "p_lat": 8.89,
        "p_lng": 76.61,
        "p_district": "Kollam",
        "p_include_historical": False,
    }


def test_alerts_outbox_uses_safe_projection():
    mock_req = AsyncMock(return_value=[])
    with patch("app.api.v1.alerts.SupabaseProxyClient.request", mock_req):
        resp = client.get(
            "/api/v1/alerts/outbox?limit=50",
            headers={"Authorization": "Bearer fake-jwt"},
        )
    assert resp.status_code == 200
    params = mock_req.call_args.kwargs["params"]
    assert params["select"] == (
        "id,alert_id,event_type,status,attempt_count,accepted_count,failed_count,last_error"
    )
    assert params["limit"] == "50"


def test_sos_list_includes_requester_join():
    mock_req = AsyncMock(return_value=[])
    with patch("app.api.v1.sos.SupabaseProxyClient.request", mock_req):
        resp = client.get("/api/v1/sos", headers={"Authorization": "Bearer fake-jwt"})
    assert resp.status_code == 200
    params = mock_req.call_args.kwargs["params"]
    assert "requester:profiles!sos_events_user_id_fkey" in params["select"]


def test_sos_submit_dispatch_and_cancel():
    mock_rpc = AsyncMock(return_value={"id": "sos-1", "status": "open"})
    with patch("app.api.v1.sos.SupabaseProxyClient.rpc", mock_rpc):
        r_sub = client.post(
            "/api/v1/sos",
            headers={"Authorization": "Bearer fake-jwt"},
            json={
                "client_request_id": "req-sos-1",
                "latitude": 8.89,
                "longitude": 76.61,
                "locality": "Karicode",
                "emergency_type": "flood",
                "details": "Water rising",
                "client_created_at": "2026-12-23T05:00:00Z",
            },
        )
        assert r_sub.status_code == 201
        assert mock_rpc.call_args.args[0] == "submit_sos_event"
        assert mock_rpc.call_args.args[1]["p_client_request_id"] == "req-sos-1"

        r_disp = client.post(
            "/api/v1/sos/sos-1/dispatch",
            headers={"Authorization": "Bearer fake-jwt"},
            json={"assigned_responder": "vol-1", "responder_label": "Boat Team A"},
        )
        assert r_disp.status_code == 200
        assert mock_rpc.call_args.args[0] == "dispatch_sos_event"
        assert mock_rpc.call_args.args[1] == {
            "p_sos_id": "sos-1",
            "p_assigned_responder": "vol-1",
            "p_responder_label": "Boat Team A",
        }

    mock_req = AsyncMock(return_value=[{"id": "sos-1", "status": "cancelled"}])
    with patch("app.api.v1.sos.SupabaseProxyClient.request", mock_req):
        r_can = client.post(
            "/api/v1/sos/sos-1/cancel",
            headers={"Authorization": "Bearer fake-jwt"},
        )
    assert r_can.status_code == 200
    assert mock_req.call_args.args[0] == "PATCH"
    assert mock_req.call_args.kwargs["json_body"] == {"status": "cancelled"}
