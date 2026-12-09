FROM python:3.12.16-slim-bookworm

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    GRADTRACK_TESSERACT_CMD=/usr/bin/tesseract \
    GRADTRACK_TESSDATA_DIR=/usr/share/tesseract-ocr/5/tessdata

RUN apt-get update \
    && apt-get install --no-install-recommends -y tesseract-ocr tesseract-ocr-eng \
    && tesseract --version | grep -Eq '^tesseract 5\.' \
    && tesseract --list-langs | grep -qx 'eng' \
    && test -f /usr/share/tesseract-ocr/5/tessdata/eng.traineddata \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system gradtrack \
    && useradd --system --gid gradtrack --home-dir /nonexistent \
        --shell /usr/sbin/nologin gradtrack \
    && mkdir -p /var/lib/gradtrack/private \
    && chmod 700 /var/lib/gradtrack/private \
    && chown -R gradtrack:gradtrack /var/lib/gradtrack

WORKDIR /app/src/backend

COPY src/backend/requirements.txt ./requirements.txt
RUN python -m pip install --no-cache-dir -r requirements.txt

COPY --chown=gradtrack:gradtrack src/backend/app ./app
COPY --chown=gradtrack:gradtrack src/backend/migrations ./migrations
COPY --chown=gradtrack:gradtrack src/backend/alembic.ini ./alembic.ini

USER gradtrack
EXPOSE 8000

CMD ["python", "-m", "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers", "--root-path", "/api"]
