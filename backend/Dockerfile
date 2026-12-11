FROM python:3.12-slim
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends tesseract-ocr tesseract-ocr-ben && rm -rf /var/lib/apt/lists/*
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app app
COPY static static
RUN useradd --create-home medai && mkdir /data && chown medai:medai /data
USER medai
ENV MEDAI_DATA_DIR=/data
EXPOSE 8000
# Render (and most hosts) give the port in $PORT and end HTTPS at their proxy:
# --proxy-headers makes the app see the original https scheme, which the
# ambulance dispatch requires.
CMD ["sh", "-c", "exec uvicorn app.server:app --host 0.0.0.0 --port ${PORT:-8000} --proxy-headers --forwarded-allow-ips='*'"]
