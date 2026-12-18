FROM alpine:3.21

RUN apk add --no-cache bash coreutils gawk

WORKDIR /app
COPY brain/brain.sh /app/brain.sh

RUN chmod +x /app/brain.sh \
    && addgroup -g 1000 syspet \
    && adduser -D -u 1000 -G syspet syspet

USER 1000:1000

# The Brain periodically updates its prediction file.
CMD ["sh", "-c", "while true; do bash /app/brain.sh > /app/data/prediction.json.tmp 2>/dev/null && mv /app/data/prediction.json.tmp /app/data/prediction.json; sleep 5; done"]
