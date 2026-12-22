FROM alpine:3.21
RUN apk add --no-cache bash gawk coreutils
WORKDIR /app
COPY brain.sh ./
RUN chmod 0555 /app/brain.sh && adduser -D -u 10002 syspet
USER syspet
CMD ["/bin/bash", "-c", "while true; do /app/brain.sh; sleep 15; done"]
