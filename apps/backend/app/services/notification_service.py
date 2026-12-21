"""Lógica de acceso a datos de tokens FCM y del historial in-app de notificaciones."""

import uuid

from sqlalchemy import delete, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.notification import Notification, NotificationToken


async def register_token(db: AsyncSession, user_id: uuid.UUID, token: str, platform: str) -> None:
    """Registra un token FCM; si ya existe (otro usuario/cuenta), lo reasigna."""
    result = await db.execute(select(NotificationToken).where(NotificationToken.token == token))
    existing = result.scalar_one_or_none()
    if existing:
        existing.user_id = user_id
        existing.platform = platform
    else:
        db.add(NotificationToken(user_id=user_id, token=token, platform=platform))
    await db.commit()


async def unregister_token(db: AsyncSession, user_id: uuid.UUID, token: str) -> None:
    """Elimina un token FCM del usuario."""
    await db.execute(
        delete(NotificationToken).where(
            NotificationToken.token == token,
            NotificationToken.user_id == user_id,
        )
    )
    await db.commit()


async def get_user_tokens(db: AsyncSession, user_id: uuid.UUID) -> list[str]:
    """Devuelve todos los tokens FCM registrados del usuario."""
    result = await db.execute(
        select(NotificationToken.token).where(NotificationToken.user_id == user_id)
    )
    return [row[0] for row in result.all()]


async def delete_invalid_tokens(db: AsyncSession, tokens: list[str]) -> None:
    """Elimina tokens que FCM reportó como inválidos."""
    if not tokens:
        return
    await db.execute(delete(NotificationToken).where(NotificationToken.token.in_(tokens)))
    await db.commit()


async def list_notifications(
    db: AsyncSession, user_id: uuid.UUID, limit: int
) -> tuple[list[Notification], int, int]:
    """Últimas [limit] notificaciones del usuario, total y no leídas."""
    result = await db.execute(
        select(Notification)
        .where(Notification.user_id == user_id)
        .order_by(Notification.created_at.desc())
        .limit(limit)
    )
    items = list(result.scalars().all())
    total = await _count(db, Notification.user_id == user_id)
    unread = await count_unread(db, user_id)
    return items, total, unread


async def count_unread(db: AsyncSession, user_id: uuid.UUID) -> int:
    """Cantidad de notificaciones no leídas del usuario."""
    return await _count(db, Notification.user_id == user_id, Notification.is_read.is_(False))


async def mark_read(db: AsyncSession, user_id: uuid.UUID, notification_id: uuid.UUID) -> bool:
    """Marca una notificación como leída. Devuelve False si no existe o no es del usuario."""
    result = await db.execute(
        update(Notification)
        .where(Notification.id == notification_id, Notification.user_id == user_id)
        .values(is_read=True)
    )
    await db.commit()
    return result.rowcount > 0


async def mark_all_read(db: AsyncSession, user_id: uuid.UUID) -> int:
    """Marca como leídas todas las notificaciones del usuario. Devuelve cuántas cambiaron."""
    result = await db.execute(
        update(Notification)
        .where(Notification.user_id == user_id, Notification.is_read.is_(False))
        .values(is_read=True)
    )
    await db.commit()
    return result.rowcount


async def _count(db: AsyncSession, *conditions) -> int:
    result = await db.execute(select(func.count()).select_from(Notification).where(*conditions))
    return result.scalar() or 0
