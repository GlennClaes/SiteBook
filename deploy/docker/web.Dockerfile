# syntax=docker/dockerfile:1
# React-app bouwen en serveren met Caddy. Bouwcontext: de hoofdmap van de repository.

FROM node:26-alpine AS build
WORKDIR /app
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY frontend/ ./
ARG WERFBOEK_VERSIE=dev
ENV VITE_WERFBOEK_VERSIE=${WERFBOEK_VERSIE}
RUN npm run build

FROM caddy:2-alpine
COPY deploy/docker/Caddyfile /etc/caddy/Caddyfile
COPY --from=build /app/dist /srv
EXPOSE 80
