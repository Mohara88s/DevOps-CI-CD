FROM python:3.10-slim
WORKDIR /app

COPY app/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

ENV POSTGRES_HOST=${POSTGRES_HOST}
ENV POSTGRES_PORT=${POSTGRES_PORT}
ENV POSTGRES_NAME=${POSTGRES_DB}
ENV POSTGRES_USER=${POSTGRES_USER}
ENV POSTGRES_PASSWORD=${POSTGRES_PASSWORD}

COPY app/ .

CMD ["sh", "-c", "until python -c \"import socket; s=socket.create_connection(('${POSTGRES_HOST:-db}', int('${POSTGRES_PORT:-5432}')), timeout=2); s.close()\"; do echo 'Waiting for DB...'; sleep 2; done && python manage.py migrate --noinput && python manage.py runserver 0.0.0.0:8000"]