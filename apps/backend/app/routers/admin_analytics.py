"""Router admin de analytics: métricas y series temporales para gráficos."""

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.dependencies.auth import get_current_admin
from app.models.user import User
from app.services import admin_analytics_service as svc

router = APIRouter(prefix="/api/admin/analytics", tags=["Admin Analytics"])


@router.get("/overview")
async def get_overview(
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """KPIs globales del sistema."""
    return await svc.get_overview(db)


@router.get("/users-over-time")
async def get_users_over_time(
    days: int = Query(30, ge=7, le=365),
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Usuarios registrados agrupados por día."""
    return await svc.get_users_over_time(db, days)


@router.get("/practice-over-time")
async def get_practice_over_time(
    days: int = Query(30, ge=7, le=365),
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Sesiones de práctica por día."""
    return await svc.get_practice_over_time(db, days)


@router.get("/social-over-time")
async def get_social_over_time(
    days: int = Query(30, ge=7, le=365),
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Actividad social (posts, comentarios, likes) por día."""
    return await svc.get_social_over_time(db, days)


@router.get("/lessons-by-category")
async def get_lessons_by_category(
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Lecciones agrupadas por categoría (para pie chart)."""
    return await svc.get_lessons_by_category(db)


@router.get("/lessons-by-difficulty")
async def get_lessons_by_difficulty(
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Lecciones agrupadas por dificultad."""
    return await svc.get_lessons_by_difficulty(db)


@router.get("/reports-by-status")
async def get_reports_by_status(
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Reportes agrupados por estado (pie chart)."""
    return await svc.get_reports_by_status(db)


@router.get("/reports-over-time")
async def get_reports_over_time(
    days: int = Query(30, ge=7, le=365),
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Reportes creados por día."""
    return await svc.get_reports_over_time(db, days)


@router.get("/top-lessons")
async def get_top_lessons(
    limit: int = Query(10, ge=1, le=50),
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Lecciones más practicadas."""
    return await svc.get_top_lessons(db, limit)


# ---------------------------------------------------------------------------
# Inteligencia de negocio: embudo, retención, ingresos y dificultad.
# ---------------------------------------------------------------------------


@router.get("/funnel")
async def get_funnel(
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Embudo de conversión: registrados → practicaron → premium."""
    return await svc.get_funnel(db)


@router.get("/retention")
async def get_retention(
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Usuarios activos (con práctica) en los últimos 7 y 30 días + premium."""
    return await svc.get_retention(db)


@router.get("/premium-over-time")
async def get_premium_over_time(
    days: int = Query(90, ge=7, le=365),
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Altas de premium por día (usando subscription_started_at)."""
    return await svc.get_premium_over_time(db, days)


@router.get("/lesson-performance")
async def get_lesson_performance(
    limit: int = Query(10, ge=1, le=50),
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Lecciones donde más cuesta: menor score promedio (con ≥1 práctica)."""
    return await svc.get_lesson_performance(db, limit)


# ---------------------------------------------------------------------------
# Costo de IA (Gemini). El feedback de práctica SÍ se guarda, así que las
# llamadas se cuentan de verdad; el costo es ESTIMADO (no se loguean tokens).
# ---------------------------------------------------------------------------


@router.get("/ai-usage")
async def get_ai_usage(
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Uso y costo ESTIMADO de la IA (feedback de práctica con Gemini)."""
    return await svc.get_ai_usage(db)


@router.get("/ai-usage-over-time")
async def get_ai_usage_over_time(
    days: int = Query(30, ge=7, le=365),
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Uso de IA por día: tokens reales si hay registro; si no, llamadas de feedback."""
    return await svc.get_ai_usage_over_time(db, days)
