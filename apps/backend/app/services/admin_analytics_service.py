"""Consultas de analítica del panel admin: KPIs, series temporales, embudo,
retención y uso de IA. Los routers solo validan parámetros y delegan aquí."""

from datetime import UTC, date, datetime, timedelta

from sqlalchemy import Date, cast, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import settings
from app.models.lesson import Category, Lesson, PracticeSession
from app.models.social import Comment, Like, Post, Report
from app.models.user import User
from app.services import ai_usage_service

# Supuestos editables para estimar el costo del feedback con Gemini Flash.
_AI_AVG_INPUT_TOKENS = 450
_AI_AVG_OUTPUT_TOKENS = 100
_AI_PRICE_INPUT_PER_1M = 0.30  # USD / 1M tokens de entrada (Gemini 2.5 Flash, aprox)
_AI_PRICE_OUTPUT_PER_1M = 2.50  # USD / 1M tokens de salida (aprox)


def _pct(a: int, b: int) -> float:
    return round(a * 100 / b, 1) if b else 0.0


def _ai_cost_per_call() -> float:
    return (
        _AI_AVG_INPUT_TOKENS * _AI_PRICE_INPUT_PER_1M / 1_000_000
        + _AI_AVG_OUTPUT_TOKENS * _AI_PRICE_OUTPUT_PER_1M / 1_000_000
    )


async def _count(db: AsyncSession, model, *conditions) -> int:
    stmt = select(func.count()).select_from(model)
    if conditions:
        stmt = stmt.where(*conditions)
    return (await db.execute(stmt)).scalar() or 0


async def _daily_counts(db: AsyncSession, column, since, *conditions) -> list[dict]:
    """Conteo de filas por día de [column] desde [since], en formato de gráfico."""
    rows = (
        await db.execute(
            select(cast(column, Date).label("day"), func.count().label("count"))
            .where(column >= since, *conditions)
            .group_by("day")
            .order_by("day")
        )
    ).all()
    return [{"name": str(r.day), "value": r.count} for r in rows]


async def get_overview(db: AsyncSession) -> dict:
    """KPIs globales del sistema."""
    return {
        "total_users": await _count(db, User),
        "active_users": await _count(db, User, User.is_active.is_(True), User.is_banned.is_(False)),
        "banned_users": await _count(db, User, User.is_banned.is_(True)),
        "total_lessons": await _count(db, Lesson),
        "total_sessions": await _count(db, PracticeSession),
        "total_posts": await _count(db, Post),
        "total_comments": await _count(db, Comment),
        "total_likes": await _count(db, Like),
        "pending_reports": await _count(db, Report, Report.status == "pending"),
    }


async def get_users_over_time(db: AsyncSession, days: int) -> list[dict]:
    """Usuarios registrados agrupados por día."""
    since = date.today() - timedelta(days=days)
    return await _daily_counts(db, User.created_at, since)


async def get_practice_over_time(db: AsyncSession, days: int) -> list[dict]:
    """Sesiones de práctica por día."""
    since = date.today() - timedelta(days=days)
    return await _daily_counts(db, PracticeSession.created_at, since)


async def get_social_over_time(db: AsyncSession, days: int) -> dict:
    """Actividad social (posts, comentarios, likes) por día."""
    since = date.today() - timedelta(days=days)
    return {
        "posts": await _daily_counts(db, Post.created_at, since),
        "comments": await _daily_counts(db, Comment.created_at, since),
        "likes": await _daily_counts(db, Like.created_at, since),
    }


async def get_lessons_by_category(db: AsyncSession) -> list[dict]:
    """Lecciones agrupadas por categoría (para pie chart)."""
    rows = (
        await db.execute(
            select(Category.name, func.count(Lesson.id).label("count"))
            .join(Lesson, Lesson.category_id == Category.id)
            .group_by(Category.name)
            .order_by(func.count(Lesson.id).desc())
        )
    ).all()
    return [{"name": r.name, "value": r.count} for r in rows]


async def get_lessons_by_difficulty(db: AsyncSession) -> list[dict]:
    """Lecciones agrupadas por dificultad."""
    rows = (
        await db.execute(
            select(Lesson.difficulty, func.count().label("count")).group_by(Lesson.difficulty)
        )
    ).all()
    return [{"name": r.difficulty, "value": r.count} for r in rows]


async def get_reports_by_status(db: AsyncSession) -> list[dict]:
    """Reportes agrupados por estado (pie chart)."""
    rows = (
        await db.execute(select(Report.status, func.count().label("count")).group_by(Report.status))
    ).all()
    return [{"name": r.status, "value": r.count} for r in rows]


async def get_reports_over_time(db: AsyncSession, days: int) -> list[dict]:
    """Reportes creados por día."""
    since = date.today() - timedelta(days=days)
    return await _daily_counts(db, Report.created_at, since)


async def get_top_lessons(db: AsyncSession, limit: int) -> list[dict]:
    """Lecciones más practicadas."""
    rows = (
        await db.execute(
            select(Lesson.title, Lesson.total_plays)
            .where(Lesson.total_plays > 0)
            .order_by(Lesson.total_plays.desc())
            .limit(limit)
        )
    ).all()
    return [{"name": r.title, "value": r.total_plays} for r in rows]


async def _active_premium_count(db: AsyncSession, now: datetime) -> int:
    return await _count(
        db,
        User,
        User.subscription_status == "premium",
        User.subscription_expires_at > now,
    )


async def get_funnel(db: AsyncSession) -> dict:
    """Embudo de conversión: registrados → practicaron → premium."""
    now = datetime.now(UTC)
    registered = await _count(db, User)
    practiced = (
        await db.execute(select(func.count(func.distinct(PracticeSession.user_id))))
    ).scalar() or 0
    premium = await _active_premium_count(db, now)
    return {
        "registered": registered,
        "practiced": practiced,
        "premium": premium,
        "practiced_pct": _pct(practiced, registered),
        "premium_pct": _pct(premium, registered),
        "premium_of_practiced_pct": _pct(premium, practiced),
    }


async def _active_users_since(db: AsyncSession, since: datetime) -> int:
    return (
        await db.execute(
            select(func.count(func.distinct(PracticeSession.user_id))).where(
                PracticeSession.created_at >= since
            )
        )
    ).scalar() or 0


async def get_retention(db: AsyncSession) -> dict:
    """Usuarios activos (con práctica) en los últimos 7 y 30 días + premium."""
    now = datetime.now(UTC)
    total = await _count(db, User)
    active7 = await _active_users_since(db, now - timedelta(days=7))
    active30 = await _active_users_since(db, now - timedelta(days=30))
    return {
        "total_users": total,
        "active_7d": active7,
        "active_30d": active30,
        "active_7d_pct": _pct(active7, total),
        "active_30d_pct": _pct(active30, total),
        "active_premium": await _active_premium_count(db, now),
        "expired_premium": await _count(
            db,
            User,
            User.subscription_status == "premium",
            User.subscription_expires_at <= now,
        ),
    }


async def get_premium_over_time(db: AsyncSession, days: int) -> list[dict]:
    """Altas de premium por día (usando subscription_started_at)."""
    since = date.today() - timedelta(days=days)
    rows = (
        await db.execute(
            select(
                cast(User.subscription_started_at, Date).label("day"),
                func.count().label("count"),
            )
            .where(
                User.subscription_started_at.isnot(None),
                cast(User.subscription_started_at, Date) >= since,
            )
            .group_by("day")
            .order_by("day")
        )
    ).all()
    return [{"name": str(r.day), "value": r.count} for r in rows]


async def get_lesson_performance(db: AsyncSession, limit: int) -> list[dict]:
    """Lecciones donde más cuesta: menor score promedio (con ≥1 práctica)."""
    rows = (
        await db.execute(
            select(
                Lesson.title.label("title"),
                func.count(PracticeSession.id).label("attempts"),
                func.avg(PracticeSession.score).label("avg_score"),
            )
            .join(PracticeSession, PracticeSession.lesson_id == Lesson.id)
            .group_by(Lesson.id, Lesson.title)
            .order_by(func.avg(PracticeSession.score).asc())
            .limit(limit)
        )
    ).all()
    return [
        {
            "title": r.title,
            "attempts": r.attempts,
            "avg_score": round(float(r.avg_score or 0), 1),
        }
        for r in rows
    ]


async def get_ai_usage(db: AsyncSession) -> dict:
    """Uso y costo ESTIMADO de la IA (feedback de práctica con Gemini)."""
    now = datetime.now(UTC)
    d30 = now - timedelta(days=30)
    has_feedback = PracticeSession.ai_feedback.isnot(None)
    total = await _count(db, PracticeSession, has_feedback)
    last30 = await _count(db, PracticeSession, has_feedback, PracticeSession.created_at >= d30)

    per_call = _ai_cost_per_call()

    # Uso REAL registrado (tokens de usage_metadata de Gemini).
    real = await ai_usage_service.real_usage_summary(db)
    has_real = real["total"]["calls"] > 0

    return {
        "model": settings.gemini_model,
        "total_feedback_calls": total,
        "feedback_calls_30d": last30,
        "est_cost_per_call_usd": round(per_call, 6),
        "est_total_cost_usd": round(total * per_call, 4),
        "est_cost_30d_usd": round(last30 * per_call, 4),
        "assumptions": {
            "avg_input_tokens": _AI_AVG_INPUT_TOKENS,
            "avg_output_tokens": _AI_AVG_OUTPUT_TOKENS,
            "price_input_per_1m_usd": _AI_PRICE_INPUT_PER_1M,
            "price_output_per_1m_usd": _AI_PRICE_OUTPUT_PER_1M,
        },
        # Datos REALES (a partir de que se instrumentó el logging de tokens).
        "has_real": has_real,
        "real": real,
        "price_input_per_1m_usd": ai_usage_service.PRICE_INPUT_PER_1M,
        "price_output_per_1m_usd": ai_usage_service.PRICE_OUTPUT_PER_1M,
        "note": (
            "Se registran los tokens REALES de cada llamada a Gemini (feedback de "
            "práctica y tutor Vivi). El bloque 'estimado' queda como referencia "
            "histórica (llamadas de feedback × tokens promedio)."
            if has_real
            else "Todavía no hay llamadas con tokens registrados; se muestra el "
            "estimado (llamadas de feedback × tokens promedio × precio de Gemini "
            "Flash). El registro real empieza con las próximas llamadas a la IA."
        ),
    }


async def get_ai_usage_over_time(db: AsyncSession, days: int) -> list[dict]:
    """Uso de IA por día: tokens reales si hay registro; si no, llamadas de feedback."""
    if await ai_usage_service.has_any(db):
        return await ai_usage_service.real_usage_over_time(db, days=days)

    since = date.today() - timedelta(days=days)
    return await _daily_counts(
        db, PracticeSession.created_at, since, PracticeSession.ai_feedback.isnot(None)
    )
