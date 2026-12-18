FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1

RUN apt-get update \
    && apt-get install -y --no-install-recommends bash coreutils procps iproute2 \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd -g 1000 syspet \
    && useradd -m -u 1000 -g syspet syspet

WORKDIR /app

COPY web/requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

COPY web/ /app/web/
COPY brain/brain.sh /app/brain/brain.sh
COPY collector/collector.sh /app/collector/collector.sh
COPY guard/guard.sh /app/guard/guard.sh

RUN chmod +x /app/brain/brain.sh /app/collector/collector.sh /app/guard/guard.sh \
    && mkdir -p /app/data \
    && chown -R syspet:syspet /app

USER 1000:1000

EXPOSE 5000

CMD ["python", "/app/web/app.py"]
