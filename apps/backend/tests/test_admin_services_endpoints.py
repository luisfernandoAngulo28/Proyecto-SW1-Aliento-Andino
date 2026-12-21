"""Cobertura de los endpoints admin cuyas consultas viven en `services/`."""

import uuid
from datetime import UTC, datetime, timedelta

import pytest
from httpx import AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.user import User
from app.services import user_service
from app.utils.security import hash_password

ANALYTICS = "/api/admin/analytics"

# `users-over-time` no se prueba aquí: agrupa por CAST(created_at AS DATE) y SQLite
# (la BD de tests) devuelve un número en vez de una fecha; en PostgreSQL funciona.
LIST_ENDPOINTS = [
    "practice-over-time",
    "lessons-by-category",
    "lessons-by-difficulty",
    "reports-by-status",
    "reports-over-time",
    "top-lessons",
    "premium-over-time",
    "lesson-performance",
    "ai-usage-over-time",
]


@pytest.mark.asyncio
async def test_admin_analytics_requires_admin(client: AsyncClient, auth_headers):
    res = await client.get(f"{ANALYTICS}/overview", headers=auth_headers)
    assert res.status_code == 403


@pytest.mark.asyncio
async def test_overview_counts_real_users(client: AsyncClient, admin_headers, admin_user):
    res = await client.get(f"{ANALYTICS}/overview", headers=admin_headers)
    assert res.status_code == 200
    body = res.json()
    assert body["total_users"] >= 1
    assert body["active_users"] >= 1
    assert body["banned_users"] == 0
    assert set(body) >= {"total_lessons", "total_sessions", "total_posts", "pending_reports"}


@pytest.mark.asyncio
@pytest.mark.parametrize("name", LIST_ENDPOINTS)
async def test_admin_analytics_list_endpoints(client: AsyncClient, admin_headers, name):
    res = await client.get(f"{ANALYTICS}/{name}", headers=admin_headers)
    assert res.status_code == 200, res.text
    assert isinstance(res.json(), list)


@pytest.mark.asyncio
async def test_social_over_time_shape(client: AsyncClient, admin_headers):
    res = await client.get(f"{ANALYTICS}/social-over-time", headers=admin_headers)
    assert res.status_code == 200
    assert set(res.json()) == {"posts", "comments", "likes"}


@pytest.mark.asyncio
async def test_funnel_and_retention(client: AsyncClient, admin_headers):
    funnel = (await client.get(f"{ANALYTICS}/funnel", headers=admin_headers)).json()
    assert funnel["registered"] >= 1
    assert funnel["practiced"] == 0
    assert funnel["premium_pct"] == 0.0

    retention = (await client.get(f"{ANALYTICS}/retention", headers=admin_headers)).json()
    assert retention["total_users"] >= 1
    assert retention["active_7d"] == 0
    assert retention["expired_premium"] == 0


@pytest.mark.asyncio
async def test_ai_usage_reports_model_and_assumptions(client: AsyncClient, admin_headers):
    res = await client.get(f"{ANALYTICS}/ai-usage", headers=admin_headers)
    assert res.status_code == 200
    body = res.json()
    assert body["total_feedback_calls"] == 0
    assert body["has_real"] is False
    assert "avg_input_tokens" in body["assumptions"]


async def _make_user(db: AsyncSession, email: str, **kwargs) -> User:
    user = User(
        email=email,
        username=email.split("@")[0],
        full_name=email.split("@")[0],
        hashed_password=hash_password("Passw0rd!"),
        **kwargs,
    )
    db.add(user)
    await db.commit()
    return user


@pytest.mark.asyncio
async def test_announcement_segments_pick_the_right_recipients(db_session: AsyncSession):
    future = datetime.now(UTC) + timedelta(days=10)
    past = datetime.now(UTC) - timedelta(days=10)
    premium = await _make_user(
        db_session, "premium@x.com", subscription_status="premium", subscription_expires_at=future
    )
    expired = await _make_user(
        db_session, "expired@x.com", subscription_status="premium", subscription_expires_at=past
    )
    free = await _make_user(db_session, "free@x.com")
    banned = await _make_user(db_session, "banned@x.com", is_banned=True)

    everyone = await user_service.list_announcement_recipient_ids(db_session, "all")
    premium_ids = await user_service.list_announcement_recipient_ids(db_session, "premium")
    free_ids = await user_service.list_announcement_recipient_ids(db_session, "free")

    assert banned.id not in everyone
    assert {premium.id, expired.id, free.id} <= set(everyone)
    assert premium_ids == [premium.id]
    assert premium.id not in free_ids
    assert {expired.id, free.id} <= set(free_ids)


@pytest.mark.asyncio
async def test_send_announcement_endpoint(client: AsyncClient, admin_headers, test_user):
    res = await client.post(
        "/api/admin/announcements",
        json={"title": "Hola", "body": "Novedades", "segment": "all"},
        headers=admin_headers,
    )
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["segment"] == "all"
    assert body["recipients"] >= 2


@pytest.mark.asyncio
async def test_get_user_by_id(db_session: AsyncSession):
    user = await _make_user(db_session, "byid@x.com")
    assert (await user_service.get_user_by_id(db_session, user.id)).email == "byid@x.com"
    assert await user_service.get_user_by_id(db_session, uuid.uuid4()) is None


@pytest.mark.asyncio
async def test_admin_reset_password_unknown_user_is_404(client: AsyncClient, admin_headers):
    res = await client.post(
        f"/api/admin/users/{uuid.uuid4()}/reset-password", headers=admin_headers
    )
    assert res.status_code == 404
