"""[SUB-21-A] Router de analítica pedagógica por instrumento (HU-21).

Endpoints en FastAPI con consultas agregadas en PostgreSQL que calculan la
precisión de notas y la tasa de deserción por instrumento y por lección. Un
filtro inválido o sin datos devuelve una estructura vacía con HTTP 200 (nunca
un error 500).
"""

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.dependencies.auth import get_current_admin
from app.models.user import User
from app.services import analytics_query_service

router = APIRouter(prefix="/api/v1/analytics", tags=["Analytics"])


@router.get("/instruments")
async def get_instrument_metrics(
    instrument: str | None = Query(None, description="quena | zampona | tarka"),
    date_range: str = Query("month", description="week | month | year | all"),
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
) -> list[dict]:
    """Precisión de notas y tasa de finalización agregadas por instrumento.

    La *precisión* es la proporción de notas acertadas (`correct_notes /
    total_notes`); la desviación en cents por nota se infiere on-device y no se
    persiste, por lo que no se agrega aquí.
    """
    return await analytics_query_service.get_instrument_metrics(db, instrument, date_range)


@router.get("/lessons/dropoff")
async def get_lesson_dropoff(
    instrument: str | None = Query(None, description="quena | zampona | tarka"),
    date_range: str = Query("month", description="week | month | year | all"),
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
) -> list[dict]:
    """Tasa de deserción por lección (opcionalmente filtrada por instrumento)."""
    return await analytics_query_service.get_lesson_dropoff(db, instrument, date_range)
