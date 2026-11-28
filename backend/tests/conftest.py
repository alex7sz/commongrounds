import os

os.environ.setdefault("JWT_SECRET", "test-secret")
os.environ.setdefault("APPLE_BUNDLE_ID", "com.szuminska.commonground")
os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://app:app@localhost:5432/app")

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy.orm import Session  # noqa: E402

from app.core.db import engine, get_session  # noqa: E402
from app.main import app  # noqa: E402


@pytest.fixture
def db():
    connection = engine.connect()
    transaction = connection.begin()
    session = Session(bind=connection, join_transaction_mode="create_savepoint")
    try:
        yield session
    finally:
        session.close()
        transaction.rollback()
        connection.close()


@pytest.fixture
def client(db):
    app.dependency_overrides[get_session] = lambda: db
    try:
        yield TestClient(app)
    finally:
        app.dependency_overrides.clear()


@pytest.fixture(autouse=True)
def _reset_rate_limits():
    from app.modules.users import charity_trust

    charity_trust._hits.clear()
