FROM alpine:3.21
RUN apk add --no-cache bash coreutils gawk util-linux
WORKDIR /app
COPY metrics.sh collector.sh ./
RUN chmod 0555 /app/*.sh && adduser -D -u 10001 syspet
USER syspet
ENTRYPOINT ["/bin/bash", "/app/collector.sh"]
