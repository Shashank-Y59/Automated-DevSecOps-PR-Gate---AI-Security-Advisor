FROM python:3.12-slim AS builder

WORKDIR /build
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip "setuptools>=78.1.1" && \
    pip install --no-cache-dir -r requirements.txt && \
    pip uninstall -y setuptools wheel

FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH"

WORKDIR /app

# Upgrade global setuptools to >=78.1.1 and remove residual build metadata
RUN pip install --no-cache-dir --upgrade pip "setuptools>=78.1.1" && \
    pip uninstall -y setuptools wheel && \
    find /usr -name "*setuptools*" -o -name "*wheel*" | xargs rm -rf

COPY --from=builder /opt/venv /opt/venv

RUN groupadd -g 10001 appgroup && \
    useradd -u 10001 -g appgroup -s /sbin/nologin -M appuser

COPY main.py .
RUN chown -R 10001:10001 /app

USER 10001
EXPOSE 8000
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
