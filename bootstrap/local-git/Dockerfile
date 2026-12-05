# Minimal smart-HTTP git server for LOCAL_GIT=1: lighttpd runs git-http-backend over /srv/git.
# Local development only. It has no authentication and is reachable only inside the cluster and via port-forward.
FROM docker.io/library/alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc
RUN apk add --no-cache git git-daemon lighttpd \
 && adduser -D -u 10001 -h /srv git \
 && mkdir -p /srv/git && chown git:git /srv/git
COPY lighttpd.conf /etc/lighttpd/relay-git.conf
COPY entrypoint.sh /entrypoint.sh
USER 10001
EXPOSE 8080
ENTRYPOINT ["/bin/sh", "/entrypoint.sh"]
