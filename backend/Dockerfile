# Dahaby backend. Node 24 has SQLite built in (node:sqlite), so there is
# nothing native to compile.
FROM node:24-alpine

WORKDIR /app
ENV NODE_ENV=production DATA_DIR=/data PORT=8080

COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

COPY src ./src
COPY admin ./admin
COPY docs ./docs

# The database and price history live in /data, a volume that survives updates.
RUN mkdir -p /data && chown node:node /data
VOLUME /data
USER node

EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s \
  CMD wget -qO- http://127.0.0.1:8080/health >/dev/null || exit 1
CMD ["node", "src/index.js"]
