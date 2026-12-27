# Open Campus backend — host-portable image (free tier or $5 VPS, same artifact).
# Pinned by digest so a rebuild can't silently change the base. To update:
#   docker buildx imagetools inspect python:3.12-slim
FROM python:3.12-slim@sha256:df5f432ededef71dda688441d1e57f631b2427541ac6cce5cf65da41745d3f76

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir --require-hashes -r requirements.txt

COPY app ./app
# The shared section catalog (committed static data). catalog.py resolves it at
# <backend>/data/section_catalog.json, which in the image is /app/data/...
# Without this, /catalog/sections serves an empty catalog and the app's Section
# Selection page shows nothing.
COPY data ./data

# The app only reads its files, so they stay owned by root.
RUN useradd --system --no-create-home --shell /usr/sbin/nologin app
USER app

EXPOSE 8000

# Honor the platform's $PORT if provided (Render/Fly/etc.), default 8000.
# One worker: sessions and rate limits live in this process's memory.
# Idle connections stay open longer than the proxy in front keeps them. Otherwise one
# can close just as the proxy sends a request, which then fails.
CMD ["sh", "-c", "exec uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000} --workers 1 --timeout-keep-alive 120"]
