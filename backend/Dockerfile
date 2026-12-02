FROM node:22-trixie-slim AS base
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates openjdk-21-jre-headless     && apt-get clean
WORKDIR /workspace/backend
COPY backend/package.json backend/package-lock.json ./

FROM base AS demo
RUN npm ci --no-audit --no-fund
COPY firebase.json firestore.rules firestore.indexes.json /workspace/
COPY backend/*.js ./
ENV HOST=0.0.0.0
EXPOSE 8787
CMD ["npm", "run", "demo"]

FROM node:22-trixie-slim AS cloud
WORKDIR /app
COPY backend/package.json backend/package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund
COPY backend/*.js ./
USER node
ENV HOST=0.0.0.0
EXPOSE 8787
CMD ["npm", "start"]
