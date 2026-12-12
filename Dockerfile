# Robot Combat - Docker
#   - cible "server"    : serveur de jeu Godot sans fenetre (WebSocket, port 9080)
#   - cible "web-files" : l'export Web du jeu, a envoyer en FTP sur le site :
#        docker build --target web-files --output build/web .
#   - cible "web"       : (optionnel) Caddy, si aucun serveur web n'existe deja sur la machine

ARG GODOT_VERSION=4.7.2

# ------------------------------------------------------------------ Godot (Linux, sans fenetre)
FROM debian:bookworm-slim AS godot
ARG GODOT_VERSION
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl unzip libfontconfig1 \
 && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL -o /tmp/godot.zip \
      "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" \
 && unzip -q /tmp/godot.zip -d /opt \
 && mv /opt/Godot_v${GODOT_VERSION}-stable_linux.x86_64 /usr/local/bin/godot \
 && chmod +x /usr/local/bin/godot \
 && rm /tmp/godot.zip

# ------------------------------------------------------------------ export Web
FROM godot AS web-export
ARG GODOT_VERSION
# Modeles d'export : le fichier est gros (~1,3 Go), on ne garde que le modele Web.
RUN curl -fsSL -o /tmp/tpl.tpz \
      "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_export_templates.tpz" \
 && mkdir -p /root/.local/share/godot/export_templates/${GODOT_VERSION}.stable \
 && unzip -q -j /tmp/tpl.tpz "templates/web_nothreads_*" "templates/version.txt" \
      -d /root/.local/share/godot/export_templates/${GODOT_VERSION}.stable \
 && rm /tmp/tpl.tpz
COPY . /game
WORKDIR /game
RUN godot --headless --path /game --import >/dev/null 2>&1 || true
RUN mkdir -p /out && godot --headless --path /game --export-release "Web" /out/index.html \
 && test -f /out/index.wasm

# ------------------------------------------------------------------ fichiers Web seuls (pour FTP)
FROM scratch AS web-files
COPY --from=web-export /out /

# ------------------------------------------------------------------ serveur de jeu
FROM godot AS server
COPY . /game
WORKDIR /game
RUN godot --headless --path /game --import >/dev/null 2>&1 || true
ENV MASTER_CODE=prof
EXPOSE 9080
CMD ["sh", "-c", "exec godot --headless --path /game -- --server --no-web --code=\"$MASTER_CODE\""]

# ------------------------------------------------------------------ site web (Caddy)
FROM caddy:2-alpine AS web
COPY --from=web-export /out /srv/web
COPY docker/Caddyfile /etc/caddy/Caddyfile
