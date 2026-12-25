# Open Campus backend — host-portable image (free tier or $5 VPS, same artifact).
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app ./app
# The shared section catalog (committed static data). catalog.py resolves it at
# <backend>/data/section_catalog.json, which in the image is /app/data/...
# Without this, /catalog/sections serves an empty catalog and the app's Section
# Selection page shows nothing.
COPY data ./data

EXPOSE 8000

# Honor the platform's $PORT if provided (Render/Fly/etc.), default 8000.
CMD ["sh", "-c", "exec uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000}"]
