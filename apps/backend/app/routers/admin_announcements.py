"""Router admin de anuncios: envía una notificación push a un segmento de
usuarios (todos / premium / free), reutilizando el dispatcher FCM existente.
"""

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.dependencies.auth import get_current_admin
from app.models.user import User
from app.services import audit_service, notification_dispatcher, user_service

router = APIRouter(prefix="/api/admin/announcements", tags=["Admin Announcements"])


class AnnouncementRequest(BaseModel):
    title: str = Field(min_length=1, max_length=120)
    body: str = Field(min_length=1, max_length=500)
    segment: str = Field(default="all", pattern=r"^(all|premium|free)$")


@router.post("")
async def send_announcement(
    payload: AnnouncementRequest,
    current_admin: User = Depends(get_current_admin),
    db: AsyncSession = Depends(get_db),
):
    """Envía un anuncio (push + notificación in-app) al segmento elegido.

    Devuelve cuántos usuarios se alcanzaron y a cuántos dispositivos se entregó
    el push (los que no tienen push activado igual reciben la notificación en la
    campanita)."""
    user_ids = await user_service.list_announcement_recipient_ids(db, payload.segment)

    delivered = await notification_dispatcher.notify_users(
        db,
        user_ids=user_ids,
        title=payload.title,
        body=payload.body,
        data={"type": "announcement"},
    )
    await audit_service.log(
        db,
        current_admin,
        "announcement.send",
        "announcement",
        None,
        {
            "segment": payload.segment,
            "title": payload.title,
            "recipients": len(user_ids),
        },
    )
    return {
        "segment": payload.segment,
        "recipients": len(user_ids),
        "delivered": delivered,
    }
