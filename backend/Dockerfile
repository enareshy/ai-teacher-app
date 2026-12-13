# Container for Cloud Run, Render, Railway or any Docker host.
FROM node:22-slim
WORKDIR /app
COPY package*.json ./
RUN npm ci --omit=dev
COPY server.mjs make-packs.mjs ./
ENV PORT=8080 CACHE_DIR=/tmp/cache
EXPOSE 8080
CMD ["node", "server.mjs"]
