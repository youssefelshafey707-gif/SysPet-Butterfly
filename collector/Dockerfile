FROM alpine:3.21

RUN apk add --no-cache bash coreutils procps iproute2 gawk

WORKDIR /app
COPY collector/collector.sh /app/collector.sh

RUN chmod +x /app/collector.sh \
    && addgroup -g 1000 syspet \
    && adduser -D -u 1000 -G syspet syspet \
    && mkdir -p /app/data \
    && chown -R syspet:syspet /app

USER 1000:1000

CMD ["bash", "/app/collector.sh"]
