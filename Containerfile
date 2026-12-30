# Eclipse Temurin 21 on Ubuntu 24.04, linux/amd64.
FROM docker.io/library/eclipse-temurin:21-jdk-noble@sha256:06f327270060467879f070294ecf79e41423a181d275cebc5d8c8b9dcf3f2cde

ENV FLUTTER_ROOT=/opt/flutter \
    ANDROID_HOME=/opt/android-sdk \
    ANDROID_SDK_ROOT=/opt/android-sdk \
    CI=true \
    GRADLE_OPTS="-Dorg.gradle.jvmargs=-Xmx4g -Dorg.gradle.workers.max=2"
ENV PATH="${FLUTTER_ROOT}/bin:${ANDROID_HOME}/cmdline-tools/24.0/bin:${PATH}"

RUN apt-get update \
    && apt-get install -y --no-install-recommends curl git make unzip xz-utils zip \
    && rm -rf /var/lib/apt/lists/*

# Flutter's Gradle wrapper archive contains UIDs that rootless Podman cannot map.
RUN git clone --depth 1 --branch 3.50.4 https://github.com/flutter/flutter.git "$FLUTTER_ROOT" \
    && test "$(git -C "$FLUTTER_ROOT" rev-parse HEAD)" = fd84ba6db81a704a5cc59ea539c3ecc244c930b3 \
    && TAR_OPTIONS=--no-same-owner flutter precache --android

RUN curl --fail --silent --show-error --location \
        https://dl.google.com/android/repository/commandlinetools-linux-17093898_latest.zip \
        -o /tmp/android-tools.zip \
    && echo 'c71a5ad028f8cd0ed744b0876beb0007f93d082a7ba3e215685bb2b6420da9d3  /tmp/android-tools.zip' | sha256sum -c - \
    && mkdir -p "$ANDROID_HOME/cmdline-tools" \
    && unzip -q /tmp/android-tools.zip -d /tmp/android-tools \
    && mv /tmp/android-tools/cmdline-tools "$ANDROID_HOME/cmdline-tools/24.0" \
    && rm /tmp/android-tools.zip \
    && yes | sdkmanager --licenses >/dev/null \
    && sdkmanager --install 'platforms;android-36' 'platforms;android-35' \
        'build-tools;36.0.0' 'ndk;28.2.13676358' 'cmake;3.22.1'

WORKDIR /src
COPY . .
RUN make HEAVY= apk-unsigned
CMD ["cat", "build/app/outputs/flutter-apk/app-arm64-v8a-release-unsigned.apk"]
