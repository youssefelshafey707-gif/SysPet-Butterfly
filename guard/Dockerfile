FROM alpine:3.21

RUN apk add --no-cache bash coreutils procps iproute2 gawk \
    && addgroup -g 1000 syspet \
    && adduser -D -u 1000 -G syspet syspet

WORKDIR /project

COPY collector/ /project/collector/
COPY brain/ /project/brain/
COPY guard/ /project/guard/

RUN chmod +x /project/guard/guard.sh \
    && mkdir -p /project/data /tmp \
    && chown -R syspet:syspet /project

USER 1000:1000

CMD ["bash", "/project/guard/guard.sh"]
