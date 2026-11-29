import uuid

from fastapi import APIRouter, Depends, Form, HTTPException, Response, UploadFile
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.auth import current_user
from app.core.db import get_session
from app.core.storage import get_storage, photo_url
from app.modules.photos.schemas import PhotoOut
from app.modules.users.models import User

# Photos of a post (event, need, offer). The app shrinks and re-encodes images to JPEG before uploading
# (max ~1600 px, no location metadata); the backend only checks size, type and permissions.
router = APIRouter()

MAX_BYTES = 5 * 1024 * 1024
MAX_PHOTOS_PER_POST = 20


def detect_type(head: bytes) -> tuple[str, str] | None:
    """(content type, file extension) from the file's first bytes, or None if it is not an image we accept."""
    if head.startswith(b"\xff\xd8\xff"):
        return "image/jpeg", "jpg"
    if head.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png", "png"
    if head[4:8] == b"ftyp" and head[8:12] in (b"heic", b"heix", b"mif1", b"msf1"):
        return "image/heic", "heic"
    return None


def photo_out(row: dict) -> dict:
    return {**row, "url": photo_url(row["storage_key"])}


@router.post("/events/{event_id}/photos", response_model=PhotoOut, status_code=201)
async def upload_photo(
    event_id: uuid.UUID,
    file: UploadFile,
    width: int | None = Form(default=None, gt=0),
    height: int | None = Form(default=None, gt=0),
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    """Events and needs: every accepted participant may add photos. Offers: only the owner."""
    post = session.execute(
        text("SELECT kind, created_by FROM events WHERE id = :e"), {"e": event_id}
    ).mappings().first()
    if post is None:
        raise HTTPException(status_code=404, detail="Event not found")
    if post["kind"] == "offer":
        if post["created_by"] != user.id:
            raise HTTPException(status_code=403, detail="Only the owner can add photos to an offer")
    else:
        joined = session.execute(
            text(
                "SELECT 1 FROM event_participants "
                "WHERE event_id = :e AND user_id = :u AND status = 'accepted'"
            ),
            {"e": event_id, "u": user.id},
        ).first()
        if joined is None:
            raise HTTPException(status_code=403, detail="Only people who joined can add photos")

    data = await file.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise HTTPException(status_code=413, detail="Photos can be at most 5 MB")
    detected = detect_type(data[:16])
    if detected is None:
        raise HTTPException(status_code=415, detail="Only JPEG, PNG or HEIC photos")
    content_type, extension = detected

    count, last = session.execute(
        text("SELECT count(*), coalesce(max(position), -1) FROM photos WHERE event_id = :e"),
        {"e": event_id},
    ).one()
    if count >= MAX_PHOTOS_PER_POST:
        raise HTTPException(status_code=409, detail=f"A post can have at most {MAX_PHOTOS_PER_POST} photos")

    photo_id = uuid.uuid4()
    key = f"events/{event_id}/{photo_id}.{extension}"
    get_storage().save(key, data, content_type)
    row = session.execute(
        text(
            """
            INSERT INTO photos (id, event_id, uploaded_by, storage_key, content_type, position, width, height)
            VALUES (:id, :e, :u, :key, :ct, :pos, :w, :h)
            RETURNING id, storage_key, uploaded_by, width, height, position, created_at
            """
        ),
        {"id": photo_id, "e": event_id, "u": user.id, "key": key, "ct": content_type,
         "pos": last + 1, "w": width, "h": height},
    ).mappings().one()
    session.commit()
    return photo_out(dict(row))


class PhotoOrder(BaseModel):
    ids: list[uuid.UUID]


@router.put("/events/{event_id}/photos/order", status_code=204)
def reorder_photos(
    event_id: uuid.UUID,
    body: PhotoOrder,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    """The organizer sets the photo order: `ids` must be exactly the post's photos. The first is the cover."""
    post = session.execute(
        text("SELECT created_by FROM events WHERE id = :e"), {"e": event_id}
    ).mappings().first()
    if post is None:
        raise HTTPException(status_code=404, detail="Event not found")
    if post["created_by"] != user.id:
        raise HTTPException(status_code=403, detail="Only the organizer can reorder photos")
    existing = {r[0] for r in session.execute(text("SELECT id FROM photos WHERE event_id = :e"), {"e": event_id})}
    if len(body.ids) != len(set(body.ids)) or set(body.ids) != existing:
        raise HTTPException(status_code=422, detail="ids must list each photo of the event exactly once")
    for position, photo_id in enumerate(body.ids):
        session.execute(
            text("UPDATE photos SET position = :p WHERE id = :id AND event_id = :e"),
            {"p": position, "id": photo_id, "e": event_id},
        )
    session.commit()
    return Response(status_code=204)


@router.delete("/photos/{photo_id}", status_code=204)
def delete_photo(
    photo_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    """The uploader or the post's organizer."""
    row = session.execute(
        text(
            "SELECT p.storage_key, p.uploaded_by, e.created_by FROM photos p "
            "JOIN events e ON e.id = p.event_id WHERE p.id = :id"
        ),
        {"id": photo_id},
    ).mappings().first()
    if row is None:
        raise HTTPException(status_code=404, detail="Photo not found")
    if user.id not in (row["uploaded_by"], row["created_by"]):
        raise HTTPException(status_code=403, detail="Only the uploader or the organizer can delete a photo")
    session.execute(text("DELETE FROM photos WHERE id = :id"), {"id": photo_id})
    session.commit()
    get_storage().delete(row["storage_key"])
    return Response(status_code=204)
