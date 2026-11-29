"""Where photo files live. The database only keeps the object name (photos.storage_key).

PHOTO_STORAGE=local  -> files in MEDIA_DIR, served by this backend at /media (development, tests, smoke test)
PHOTO_STORAGE=gcs    -> objects in the Cloud Storage bucket PHOTO_BUCKET, publicly readable by URL only
                        (the bucket grants allUsers objects.get but not list; keys are random UUIDs)
"""
from functools import lru_cache
from pathlib import Path
from typing import Protocol

from app.core.config import settings


class Storage(Protocol):
    def save(self, key: str, data: bytes, content_type: str) -> None: ...
    def delete(self, key: str) -> None: ...


class LocalStorage:
    def __init__(self, root: str) -> None:
        self.root = Path(root)

    def save(self, key: str, data: bytes, content_type: str) -> None:
        path = self.root / key
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    def delete(self, key: str) -> None:
        (self.root / key).unlink(missing_ok=True)


class GCSStorage:
    def __init__(self, bucket: str) -> None:
        from google.cloud import storage  # imported lazily: only the cloud needs it

        self.bucket = storage.Client().bucket(bucket)

    def save(self, key: str, data: bytes, content_type: str) -> None:
        blob = self.bucket.blob(key)
        # Keys never change their content, so clients and caches may keep a photo for a long time.
        blob.cache_control = "public, max-age=31536000, immutable"
        blob.upload_from_string(data, content_type=content_type)

    def delete(self, key: str) -> None:
        from google.api_core.exceptions import NotFound

        try:
            self.bucket.blob(key).delete()
        except NotFound:
            pass


@lru_cache
def get_storage() -> Storage:
    if settings.photo_storage == "gcs":
        if not settings.photo_bucket:
            raise RuntimeError("PHOTO_STORAGE=gcs needs PHOTO_BUCKET")
        return GCSStorage(settings.photo_bucket)
    return LocalStorage(settings.media_dir)


def photo_url(key: str) -> str:
    return f"{settings.photo_base_url}/{key}"


def with_photo_url(data, key_field: str = "photo_key", url_field: str = "photo_url"):
    """Pydantic `before` validator helper: turns a row's object name into the public URL (None without a photo)."""
    if isinstance(data, dict) and key_field in data:
        key = data[key_field]
        data = {**data, url_field: photo_url(key) if key else None}
    return data
