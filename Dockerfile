FROM irinesistiana/mosdns:latest

RUN apk update && apk add --no-cache curl

RUN apk update && \
    apk add --no-cache tzdata && \
    cp /usr/share/zoneinfo/Asia/Shanghai /etc/localtime && \
    echo "Asia/Shanghai" > /etc/timezone && \
    apk del tzdata

COPY ./etc/mosdns/ /etc/mosdns/

RUN curl -fsSL --retry 3 -o /tmp/mosdns-rule.tar.gz \
    "https://github.com/caleee/mosdns/releases/latest/download/mosdns-rule.tar.gz" \
    && tar -xzf /tmp/mosdns-rule.tar.gz -C / \
    && rm -f /tmp/mosdns-rule.tar.gz

COPY ./docker/mosdns-rule-update_for_docker.sh /etc/periodic/daily/

RUN chmod +x /etc/periodic/daily/mosdns-rule-update_for_docker.sh

CMD sh -c "crond -f -l 2 & /usr/bin/mosdns start --dir /etc/mosdns"
