FROM python:3.13-slim-bookworm
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates gnupg unixodbc \
 && install -d /etc/apt/keyrings \
 && curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor -o /etc/apt/keyrings/microsoft.gpg \
 && echo 'deb [arch=amd64,arm64 signed-by=/etc/apt/keyrings/microsoft.gpg] https://packages.microsoft.com/debian/12/prod bookworm main' > /etc/apt/sources.list.d/mssql-release.list \
 && apt-get update && ACCEPT_EULA=Y apt-get install -y --no-install-recommends msodbcsql18 \
 && rm -rf /var/lib/apt/lists/*
COPY requirements.txt ./
COPY certs/dev/ca.crt /usr/local/share/ca-certificates/societas-dev-ca.crt
RUN update-ca-certificates
RUN pip install --no-cache-dir -r requirements.txt
COPY app ./app
COPY scripts/verify_sql_tls.py ./scripts/verify_sql_tls.py
RUN useradd --system --uid 10001 societas
RUN install -d -o 10001 -g 10001 /var/lib/societas/documents
ENV SOCIETAS_DOCUMENT_STORAGE_PATH=/var/lib/societas/documents
USER 10001
EXPOSE 5057
CMD ["gunicorn", "--bind", "0.0.0.0:5057", "--workers", "2", "--access-logfile", "-", "--error-logfile", "-", "app:create_app()"]
