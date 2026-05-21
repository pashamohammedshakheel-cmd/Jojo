# ── Stage 1: Web build ────────────────────────────────────────────────────────
FROM node:22-alpine AS web-builder
WORKDIR /app/web
COPY apps/web/package*.json apps/web/pnpm-lock.yaml ./
RUN npm install -g pnpm && pnpm install --frozen-lockfile
COPY apps/web .
RUN pnpm build

# ── Stage 2: API build ────────────────────────────────────────────────────────
FROM node:22-alpine AS api-builder
WORKDIR /app/api
COPY apps/api/package*.json apps/api/pnpm-lock.yaml ./
RUN npm install -g pnpm && pnpm install --frozen-lockfile
COPY apps/api .
RUN pnpm build

# ── Stage 3: Python workers ───────────────────────────────────────────────────
FROM python:3.12-slim AS worker-base
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc libpq-dev curl && rm -rf /var/lib/apt/lists/*
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# ── Stage 4: Production API image ─────────────────────────────────────────────
FROM node:22-alpine AS api
WORKDIR /app
COPY --from=api-builder /app/api/dist ./dist
COPY --from=api-builder /app/api/node_modules ./node_modules
COPY --from=api-builder /app/api/package.json .
EXPOSE 4000
ENV NODE_ENV=production
CMD ["node", "dist/index.js"]

# ── Stage 5: Production Web image ─────────────────────────────────────────────
FROM node:22-alpine AS web
WORKDIR /app
COPY --from=web-builder /app/web/.next ./.next
COPY --from=web-builder /app/web/public ./public
COPY --from=web-builder /app/web/node_modules ./node_modules
COPY --from=web-builder /app/web/package.json .
EXPOSE 3000
ENV NODE_ENV=production
CMD ["node_modules/.bin/next", "start"]
