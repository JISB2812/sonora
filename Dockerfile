# Sonora Web: compila la app Flutter para web y el servidor intermedio.
FROM debian:bookworm-slim AS build
ARG FLUTTER_VERSION=3.50.3
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl git xz-utils unzip \
    && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz \
      | tar -xJ -C /opt \
    && git config --global --add safe.directory /opt/flutter
ENV PATH="/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin:${PATH}"
RUN flutter config --no-analytics && flutter precache --web
WORKDIR /app
COPY pubspec.* ./
COPY server/pubspec.yaml server/
RUN flutter pub get
COPY . .
RUN flutter build web --release
WORKDIR /app/server
RUN dart pub get && dart compile exe bin/server.dart -o /app/sonora_server

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /srv
COPY --from=build /app/sonora_server ./sonora_server
COPY --from=build /app/build/web ./web
ENV WEB_DIR=/srv/web PORT=8080
EXPOSE 8080
CMD ["./sonora_server"]
