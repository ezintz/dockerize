FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e

LABEL org.opencontainers.image.source="https://github.com/ezintz/dockerize"

# Alpine publishes fixed packages before it rebuilds the base image.
RUN apk upgrade --no-cache && \
    rm -f /etc/group- /etc/passwd- /etc/shadow- /lib/apk/db/lock /var/log/apk.log

ARG TARGETPLATFORM
COPY LICENSE LICENSE.MIT THIRD_PARTY_NOTICES /usr/share/licenses/dockerize/
COPY $TARGETPLATFORM/dockerize /usr/local/bin

ENTRYPOINT ["/usr/local/bin/dockerize"]
CMD ["--help"]
