FROM alpine:3.21
RUN apk add --no-cache bash procps grep coreutils util-linux iproute2
WORKDIR /app
COPY guard.sh ./
RUN chmod 0555 /app/guard.sh && adduser -D -u 10003 syspet
USER syspet
CMD ["/bin/bash", "/app/guard.sh"]
