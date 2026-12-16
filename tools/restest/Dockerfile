# syntax=docker/dockerfile:1
FROM amazoncorretto:21-jdk

ARG VERSION=2.5.0
ARG TAR_FILE=/restest.tar.gz

RUN yum install -y tar gzip && yum clean all

ADD https://github.com/isa-group/RESTest/releases/download/v${VERSION}/restest-${VERSION}.tgz ${TAR_FILE}

# the archive has a top folder restest-${VERSION}/ : strip it, so RESTest ends up directly in /restest
RUN mkdir -p /restest && tar -xzf ${TAR_FILE} -C /restest --strip-components=1 && rm ${TAR_FILE}

RUN chmod +x /restest/bin/restest

# Wrapper run at container start: builds the RESTest command line from environment variables
COPY <<'SCRIPT' /run.sh
#!/bin/sh
set -e

exec /restest/bin/restest run "${SCHEMA_FILE_PATH}" \
    --url "http://${HOST}:${PORT}" \
    --budget "${TIME_SECONDS}s" \
    --out "${OUTPUT_FOLDER}" \
    ${EXTRA_CONFIGS}
SCRIPT

RUN chmod +x /run.sh

ENTRYPOINT ["/run.sh"]
