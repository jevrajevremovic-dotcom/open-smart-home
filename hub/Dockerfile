# Open Smart Home hub: one small native binary plus the web pages.
FROM dart:stable AS build
WORKDIR /src
COPY pubspec.yaml pubspec.lock ./
RUN dart pub get
COPY bin bin
COPY lib lib
RUN mkdir -p /out && dart pub get --offline && dart compile exe bin/hub.dart -o /out/hub

FROM debian:bookworm-slim
# ca-certificates: checks the certificates of clients' https addresses.
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --system --uid 10001 --home-dir /data hub \
 && mkdir -p /data && chown hub /data && chmod 700 /data
COPY --from=build /out/hub /app/hub
COPY web /app/web
ENV OSH_HUB_DATA=/data \
    OSH_HUB_WEB=/app/web \
    OSH_HUB_HOST=0.0.0.0 \
    OSH_HUB_PORT=8180
USER hub
VOLUME /data
EXPOSE 8180
CMD ["/app/hub"]
