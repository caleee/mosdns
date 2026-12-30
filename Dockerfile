# Requires BuildKit (docker buildx / DOCKER_BUILDKIT=1): the base image declares
# VOLUME /etc/mosdns, so the legacy builder discards writes under /etc/mosdns.
FROM irinesistiana/mosdns:latest

RUN apk add --no-cache curl tzdata && \
    cp /usr/share/zoneinfo/Asia/Shanghai /etc/localtime && \
    echo "Asia/Shanghai" > /etc/timezone && \
    apk del tzdata

COPY ./etc/mosdns/ /etc/mosdns/

RUN curl -fsSL --retry 3 -o /tmp/mosdns-rule.tar.gz \
    "https://github.com/caleee/mosdns/releases/latest/download/mosdns-rule.tar.gz" \
    && curl -fsSL --retry 3 -o /tmp/mosdns-rule.tar.gz.sha256sum \
    "https://github.com/caleee/mosdns/releases/latest/download/mosdns-rule.tar.gz.sha256sum" \
    && (cd /tmp && sha256sum -c mosdns-rule.tar.gz.sha256sum) \
    && tar -xzf /tmp/mosdns-rule.tar.gz -C / \
    && cp /tmp/mosdns-rule.tar.gz.sha256sum /etc/mosdns/rule-release.sha256 \
    && rm -f /tmp/mosdns-rule.tar.gz /tmp/mosdns-rule.tar.gz.sha256sum

COPY ./docker/mosdns-rule-update_for_docker.sh /etc/periodic/daily/

RUN chmod +x /etc/periodic/daily/mosdns-rule-update_for_docker.sh

CMD ["/bin/sh", "-c", "crond -f -l 2 & exec /usr/bin/mosdns start --dir /etc/mosdns"]
