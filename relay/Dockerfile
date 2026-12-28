FROM python:3.13-slim
WORKDIR /app
RUN pip install --no-cache-dir gunicorn==23.0.0 && useradd --system --uid 10001 relay
COPY app.py /app/app.py
USER 10001
EXPOSE 8080
CMD ["gunicorn", "--bind", "0.0.0.0:8080", "--workers", "1", "--threads", "4", "--timeout", "15", "app:create_app()"]
