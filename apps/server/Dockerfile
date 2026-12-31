# Stage 1: Install dependencies and compile TypeScript
FROM node:22-alpine AS builder

WORKDIR /app

COPY package.json tsconfig.json tsconfig.build.json ./
RUN npm install

COPY src ./src
RUN npm run build

# Stage 2: Minimal production runtime
FROM node:22-alpine AS runner

WORKDIR /app

ENV NODE_ENV=production
ENV HOST=0.0.0.0
ENV PORT=8080
ENV DB_PATH=/data/crooks-bar.sqlite
ENV UPDATES_DIR=/updates

COPY package.json ./
RUN npm install --omit=dev && mkdir -p /data /updates

COPY --from=builder /app/dist ./dist

EXPOSE 8080
VOLUME ["/data", "/updates"]

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/healthz || exit 1

CMD ["node", "dist/index.js"]
