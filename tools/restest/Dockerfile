FROM amazoncorretto:21-jdk

ARG VERSION=2.5.0
ARG TAR_FILE=/restest.tar.gz

RUN yum install -y tar gzip && yum clean all

ADD https://github.com/isa-group/RESTest/releases/download/v${VERSION}/restest-${VERSION}.tgz ${TAR_FILE}

RUN tar -xzf ${TAR_FILE} -C /restest && rm ${TAR_FILE}

RUN chmod +x restest/bin/restest

ENTRYPOINT ["restest/bin/restest",
    "run", "${SCHEMA_FILE_PATH}",
    "--url", "http://${HOST}:${PORT}",
    "--budget", "${TIME_SECONDS}s",
    "--out", "${OUTPUT_FOLDER}",
    "${EXTRA_CONFIGS}"
]

