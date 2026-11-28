from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles

from app.core.auth import AuthError
from app.core.config import settings
from app.modules.chat import models as _chat_models  # noqa: F401  (registers tables)
from app.modules.impact import models as _impact_models  # noqa: F401  (registers tables)
from app.modules.photos import models as _photos_models  # noqa: F401  (registers tables)
from app.modules.communities.router import router as communities_router
from app.modules.chat.router import router as chat_router
from app.modules.events.router import router as events_router
from app.modules.impact.router import router as impact_router
from app.modules.news.router import router as news_router
from app.modules.notifications import models as _notification_models  # noqa: F401
from app.modules.notifications.router import router as notifications_router
from app.modules.photos.router import router as photos_router
from app.modules.users.router import router as users_router
from app.modules.users import models as _user_models  # noqa: F401 (registers tables)

app = FastAPI(title="Community API")
app.include_router(communities_router)
app.include_router(events_router)
app.include_router(users_router)
app.include_router(news_router)
app.include_router(impact_router)
app.include_router(chat_router)
app.include_router(notifications_router)
app.include_router(photos_router)

if settings.photo_storage == "local":
    # Development: photo files from LocalStorage. In the cloud they come straight from the bucket.
    Path(settings.media_dir).mkdir(parents=True, exist_ok=True)
    app.mount("/media", StaticFiles(directory=settings.media_dir), name="media")


@app.exception_handler(AuthError)
def auth_error_handler(request: Request, exc: AuthError) -> JSONResponse:
    return JSONResponse(
        status_code=401,
        content={"detail": "Not authenticated"},
        headers={"WWW-Authenticate": "Bearer"},
    )


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}
