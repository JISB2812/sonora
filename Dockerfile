# Sonora Web: compila la app Flutter para web y el servidor intermedio.
FROM ghcr.io/cirruslabs/flutter:stable AS build
WORKDIR /app
COPY pubspec.* ./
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
