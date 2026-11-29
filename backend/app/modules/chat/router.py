import uuid
from datetime import datetime

import asyncio
import json
from collections import defaultdict

import jwt
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Response, WebSocket, WebSocketDisconnect
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.auth import current_user
from app.core.config import settings
from app.core.db import get_session
from app.modules.chat.schemas import ChatOut, DirectChatCreate, MessageCreate, MessageOut
from app.modules.notifications import apns
from app.modules.users.models import User

# Chats are polled by the app (no WebSockets). Who is in a chat:
# event chat     -> accepted participants of the post
# community chat -> members of the community
# direct chat    -> the two rows in chat_members
router = APIRouter(prefix="/chats")


class ChatSocketHub:
    def __init__(self) -> None:
        self._connections: dict[uuid.UUID, set[WebSocket]] = defaultdict(set)
        self._lock = asyncio.Lock()

    async def join(self, chat_id: uuid.UUID, websocket: WebSocket) -> None:
        async with self._lock:
            self._connections[chat_id].add(websocket)

    async def leave(self, chat_id: uuid.UUID, websocket: WebSocket) -> None:
        async with self._lock:
            self._connections[chat_id].discard(websocket)
            if not self._connections[chat_id]:
                self._connections.pop(chat_id, None)

    async def broadcast(self, chat_id: uuid.UUID, payload: dict, exclude: WebSocket | None = None) -> None:
        async with self._lock:
            sockets = tuple(self._connections.get(chat_id, ()))
        results = await asyncio.gather(
            *(socket.send_json(payload) for socket in sockets if socket is not exclude),
            return_exceptions=True,
        )
        for socket, result in zip((s for s in sockets if s is not exclude), results):
            if isinstance(result, Exception):
                await self.leave(chat_id, socket)


socket_hub = ChatSocketHub()

_MY_CHAT_IDS = """
    SELECT c.id FROM chats c JOIN event_participants p ON p.event_id = c.event_id
     WHERE c.kind = 'event' AND p.user_id = :me AND p.status = 'accepted'
    UNION
    SELECT c.id FROM chats c JOIN memberships m ON m.community_id = c.community_id
     WHERE c.kind = 'community' AND m.user_id = :me
    UNION
    SELECT chat_id FROM chat_members WHERE user_id = :me
"""

_COLUMNS = """
    c.id, c.kind, c.event_id, e.kind AS event_kind, e.type AS event_type,
    coalesce(e.community_id, c.community_id) AS community_id,
    CASE c.kind
        WHEN 'event' THEN e.name
        WHEN 'community' THEN co.name
        ELSE (SELECT u.name FROM chat_members cm JOIN users u ON u.id = cm.user_id
               WHERE cm.chat_id = c.id AND cm.user_id <> :me LIMIT 1)
    END AS title,
    (SELECT coalesce(json_agg(json_build_object('id', u.id, 'name', u.name, 'photo_key', u.photo_key) ORDER BY u.name, u.id), '[]')
       FROM users u
      WHERE u.id IN (
          SELECT p.user_id FROM event_participants p
           WHERE c.kind = 'event' AND p.event_id = c.event_id AND p.status = 'accepted'
          UNION
          SELECT m.user_id FROM memberships m WHERE c.kind = 'community' AND m.community_id = c.community_id
          UNION
          SELECT cm.user_id FROM chat_members cm WHERE c.kind = 'direct' AND cm.chat_id = c.id
      )) AS members,
    (SELECT json_build_object('id', m.id, 'chat_id', m.chat_id, 'user_id', m.user_id,
                              'user_name', u.name, 'user_photo_key', u.photo_key, 'text', m.text, 'created_at', m.created_at)
       FROM messages m LEFT JOIN users u ON u.id = m.user_id
      WHERE m.chat_id = c.id ORDER BY m.created_at DESC, m.id DESC LIMIT 1) AS last_message,
    (SELECT count(*) FROM messages m
      WHERE m.chat_id = c.id AND m.user_id IS DISTINCT FROM :me
        AND m.created_at > coalesce((SELECT r.last_read_at FROM chat_reads r
                                      WHERE r.chat_id = c.id AND r.user_id = :me), '-infinity'))
        AS unread
"""

_FROM = """
    FROM chats c
    LEFT JOIN events e ON e.id = c.event_id
    LEFT JOIN communities co ON co.id = c.community_id
"""


def _get_chat_or_404(session: Session, chat_id: uuid.UUID, me: uuid.UUID) -> dict:
    """The chat if the caller may see it: 404 if it does not exist, 403 if they are not in it."""
    row = session.execute(
        text(f"SELECT {_COLUMNS} {_FROM} WHERE c.id = :id"), {"id": chat_id, "me": me}
    ).mappings().first()
    if row is None:
        raise HTTPException(status_code=404, detail="Chat not found")
    allowed = session.execute(
        text(f"SELECT 1 FROM ({_MY_CHAT_IDS}) mine WHERE mine.id = :id"), {"id": chat_id, "me": me}
    ).first()
    if allowed is None:
        raise HTTPException(status_code=403, detail="You are not in this chat")
    return dict(row)


@router.get("", response_model=list[ChatOut])
def list_chats(user: User = Depends(current_user), session: Session = Depends(get_session)) -> list[dict]:
    """Every chat the caller is in, the most recently active first."""
    rows = session.execute(
        text(
            f"""
            SELECT {_COLUMNS} {_FROM}
            WHERE c.id IN ({_MY_CHAT_IDS})
            ORDER BY (SELECT max(m.created_at) FROM messages m WHERE m.chat_id = c.id) DESC NULLS LAST,
                     c.created_at DESC, c.id
            """
        ),
        {"me": user.id},
    ).mappings()
    return [dict(r) for r in rows]


@router.post("/direct", response_model=ChatOut)
def open_direct_chat(
    body: DirectChatCreate,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    """Returns the private chat between the caller and another user, creating it the first time."""
    if body.user_id == user.id:
        raise HTTPException(status_code=422, detail="You cannot open a chat with yourself")
    if session.get(User, body.user_id) is None:
        raise HTTPException(status_code=404, detail="User not found")
    key = ":".join(sorted([str(user.id), str(body.user_id)]))
    chat_id = session.execute(
        text(
            "INSERT INTO chats (kind, direct_key) VALUES ('direct', :k) "
            "ON CONFLICT (direct_key) DO NOTHING RETURNING id"
        ),
        {"k": key},
    ).scalar()
    if chat_id is None:
        chat_id = session.execute(
            text("SELECT id FROM chats WHERE direct_key = :k"), {"k": key}
        ).scalar_one()
    else:
        for member in (user.id, body.user_id):
            session.execute(
                text("INSERT INTO chat_members (chat_id, user_id) VALUES (:c, :u)"),
                {"c": chat_id, "u": member},
            )
    result = _get_chat_or_404(session, chat_id, user.id)
    session.commit()
    return result


@router.get("/{chat_id}", response_model=ChatOut)
def get_chat(
    chat_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    return _get_chat_or_404(session, chat_id, user.id)


@router.get("/{chat_id}/messages", response_model=list[MessageOut])
def list_messages(
    chat_id: uuid.UUID,
    since: datetime | None = None,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> list[dict]:
    """Oldest first. Poll with since=<created_at of the newest message you have> to get only new ones."""
    _get_chat_or_404(session, chat_id, user.id)
    rows = session.execute(
        text(
            """
            SELECT * FROM (
                SELECT m.id, m.chat_id, m.user_id, u.name AS user_name, u.photo_key AS user_photo_key, m.text, m.created_at
                FROM messages m LEFT JOIN users u ON u.id = m.user_id
                WHERE m.chat_id = :c AND (CAST(:since AS timestamptz) IS NULL OR m.created_at > :since)
                ORDER BY m.created_at DESC, m.id DESC
                LIMIT 200
            ) latest ORDER BY created_at, id
            """
        ),
        {"c": chat_id, "since": since},
    ).mappings()
    return [dict(r) for r in rows]


@router.post("/{chat_id}/messages", response_model=MessageOut, status_code=201)
async def send_message(
    chat_id: uuid.UUID,
    body: MessageCreate,
    background: BackgroundTasks,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> dict:
    chat = _get_chat_or_404(session, chat_id, user.id)
    row = session.execute(
        text(
            """
            INSERT INTO messages (chat_id, user_id, text, created_at)
            VALUES (:c, :u, :t, clock_timestamp())
            RETURNING id, chat_id, user_id, :name AS user_name, :photo_key AS user_photo_key, text, created_at
            """
        ),
        {"c": chat_id, "u": user.id, "t": body.text, "name": user.name, "photo_key": user.photo_key},
    ).mappings().one()
    _mark_read(session, chat_id, user.id)
    session.commit()
    # Fan-out is best effort; the HTTP response remains the source of truth.
    await socket_hub.broadcast(chat_id, {"type": "message", "message": MessageOut.model_validate(dict(row)).model_dump(mode="json")})
    # Push to the other members' devices (a no-op when APNs is not configured).
    others = [uuid.UUID(str(m["id"])) for m in chat["members"] if str(m["id"]) != str(user.id)]
    tokens = apns.tokens_for_users(session, others)
    if tokens:
        # Direct chats are titled with the other person's name, i.e. the sender for the recipient.
        title, text_ = (user.name, body.text) if chat["kind"] == "direct" else (chat["title"], f"{user.name}: {body.text}")
        background.add_task(apns.send_chat_message, tokens, title, text_, chat_id)
    return dict(row)


def _websocket_user(websocket: WebSocket, session: Session) -> User | None:
    token = websocket.query_params.get("token")
    if not token:
        return None
    try:
        claims = jwt.decode(token, settings.jwt_secret, algorithms=["HS256"], options={"require": ["exp", "sub"]})
        return session.get(User, uuid.UUID(claims["sub"]))
    except (jwt.PyJWTError, ValueError, KeyError):
        return None


@router.websocket("/{chat_id}/socket")
async def chat_socket(websocket: WebSocket, chat_id: uuid.UUID) -> None:
    """Live chat stream. Authenticate with ?token=<JWT>; messages are still sent over HTTP."""
    await websocket.accept()
    session = next(get_session())
    user = _websocket_user(websocket, session)
    try:
        if user is None:
            await websocket.close(code=4401)
            return
        _get_chat_or_404(session, chat_id, user.id)
        await socket_hub.join(chat_id, websocket)
        await websocket.send_json({"type": "ready"})
        while True:
            event = json.loads(await websocket.receive_text())
            if event.get("type") == "typing":
                await socket_hub.broadcast(
                    chat_id,
                    {"type": "typing", "user_id": str(user.id), "is_typing": bool(event.get("is_typing"))},
                    exclude=websocket,
                )
    except (WebSocketDisconnect, json.JSONDecodeError, HTTPException):
        pass
    finally:
        await socket_hub.leave(chat_id, websocket)
        session.close()


@router.post("/{chat_id}/read", status_code=204)
def mark_read(
    chat_id: uuid.UUID,
    user: User = Depends(current_user),
    session: Session = Depends(get_session),
) -> Response:
    _get_chat_or_404(session, chat_id, user.id)
    _mark_read(session, chat_id, user.id)
    session.commit()
    return Response(status_code=204)


def _mark_read(session: Session, chat_id: uuid.UUID, user_id: uuid.UUID) -> None:
    session.execute(
        text(
            "INSERT INTO chat_reads (chat_id, user_id, last_read_at) VALUES (:c, :u, clock_timestamp()) "
            "ON CONFLICT (chat_id, user_id) DO UPDATE SET last_read_at = EXCLUDED.last_read_at"
        ),
        {"c": chat_id, "u": user_id},
    )
