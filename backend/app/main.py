from fastapi import FastAPI

app = FastAPI(title="Community API")


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}
