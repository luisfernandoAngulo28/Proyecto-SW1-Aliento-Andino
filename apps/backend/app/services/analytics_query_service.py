"""Consultas de analítica pedagógica: leen sesiones de práctica y delegan el
cálculo a las agregaciones puras de `analytics_service`."""

from datetime import UTC, datetime, timedelta

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.lesson import Lesson, PracticeSession
from app.services import analytics_service as svc

# Ventanas temporales soportadas por `date_range`; cualquier otro valor (p. ej.
# "all") desactiva el filtro temporal en lugar de fallar.
_RANGE_DAYS = {"week": 7, "month": 30, "year": 365}


def _since(date_range: str | None) -> datetime | None:
    days = _RANGE_DAYS.get(date_range or "month")
    if days is None:
        return None
    return datetime.now(UTC) - timedelta(days=days)


def _base_query(instrument: str | None, since: datetime | None):
    stmt = select(
        Lesson.instrument.label("instrument"),
        Lesson.title.label("title"),
        PracticeSession.lesson_id.label("lesson_id"),
        PracticeSession.score.label("score"),
        PracticeSession.correct_notes.label("correct_notes"),
        PracticeSession.total_notes.label("total_notes"),
        PracticeSession.tempo_accuracy.label("tempo_accuracy"),
        PracticeSession.completed.label("completed"),
    ).join(Lesson, Lesson.id == PracticeSession.lesson_id)
    if instrument:
        stmt = stmt.where(Lesson.instrument == instrument)
    if since is not None:
        stmt = stmt.where(PracticeSession.created_at >= since)
    return stmt


def _to_sample(row) -> svc.SessionSample:
    return svc.SessionSample(
        instrument=row.instrument,
        lesson_id=str(row.lesson_id),
        score=float(row.score),
        correct_notes=int(row.correct_notes),
        total_notes=int(row.total_notes),
        tempo_accuracy=float(row.tempo_accuracy),
        completed=bool(row.completed),
    )


async def get_instrument_metrics(
    db: AsyncSession, instrument: str | None, date_range: str | None
) -> list[dict]:
    """Precisión de notas y tasa de finalización agregadas por instrumento."""
    rows = (await db.execute(_base_query(instrument, _since(date_range)))).all()

    by_instrument: dict[str, list[svc.SessionSample]] = {}
    for row in rows:
        by_instrument.setdefault(row.instrument, []).append(_to_sample(row))

    return [
        {"instrument": inst, **svc.summarize_instrument(samples)}
        for inst, samples in sorted(by_instrument.items())
    ]


async def get_lesson_dropoff(
    db: AsyncSession, instrument: str | None, date_range: str | None
) -> list[dict]:
    """Tasa de deserción por lección (opcionalmente filtrada por instrumento)."""
    rows = (await db.execute(_base_query(instrument, _since(date_range)))).all()

    titles = {str(row.lesson_id): row.title for row in rows}
    dropoff = svc.lesson_dropoff([_to_sample(row) for row in rows])
    for entry in dropoff:
        entry["title"] = titles.get(entry["lesson_id"], "")
    return dropoff
