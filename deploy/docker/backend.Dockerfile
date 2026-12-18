# syntax=docker/dockerfile:1
# Eén Dockerfile voor de backend, met drie doelen:
#   --target api      ASP.NET Core API
#   --target worker   Hangfire-worker
#   --target migrate  EF Core migration bundle (eenmalig per uitrol)
# Bouwcontext: de hoofdmap van de repository.

ARG DOTNET_VERSION=10.0

# ---------- build ----------
FROM mcr.microsoft.com/dotnet/sdk:${DOTNET_VERSION} AS build
WORKDIR /src

# Eerst alleen projectbestanden → restore wordt gecachet zolang die niet wijzigen
COPY backend/global.json backend/Directory.Build.props backend/Werfboek.slnx ./
COPY backend/.config/ ./.config/
COPY backend/src/Werfboek.Domain/Werfboek.Domain.csproj                 src/Werfboek.Domain/
COPY backend/src/Werfboek.Application/Werfboek.Application.csproj       src/Werfboek.Application/
COPY backend/src/Werfboek.Infrastructure/Werfboek.Infrastructure.csproj src/Werfboek.Infrastructure/
COPY backend/src/Werfboek.Api/Werfboek.Api.csproj                       src/Werfboek.Api/
COPY backend/src/Werfboek.Worker/Werfboek.Worker.csproj                 src/Werfboek.Worker/
# Zet je Central Package Management op, voeg dan ook deze regel toe:
# COPY backend/Directory.Packages.props ./
RUN dotnet restore src/Werfboek.Api/Werfboek.Api.csproj -r linux-x64 \
 && dotnet restore src/Werfboek.Worker/Werfboek.Worker.csproj -r linux-x64 \
 && dotnet tool restore

COPY backend/src/ ./src/

ARG WERFBOEK_VERSIE=dev
ARG WERFBOEK_COMMIT=onbekend
RUN dotnet publish src/Werfboek.Api -c Release -r linux-x64 --self-contained false --no-restore \
      -o /out/api /p:InformationalVersion="${WERFBOEK_VERSIE}+${WERFBOEK_COMMIT}" \
 && dotnet publish src/Werfboek.Worker -c Release -r linux-x64 --self-contained false --no-restore \
      -o /out/worker /p:InformationalVersion="${WERFBOEK_VERSIE}+${WERFBOEK_COMMIT}"

RUN dotnet ef migrations bundle \
      --project src/Werfboek.Infrastructure --startup-project src/Werfboek.Api \
      --configuration Release --runtime linux-x64 --self-contained \
      --output /out/efbundle --force

# ---------- gemeenschappelijke runtime ----------
FROM mcr.microsoft.com/dotnet/aspnet:${DOTNET_VERSION} AS runtime
# Lettertypes voor QuestPDF (offertes en facturen)
RUN apt-get update \
 && apt-get install -y --no-install-recommends fontconfig fonts-dejavu-core \
 && rm -rf /var/lib/apt/lists/*
ARG WERFBOEK_VERSIE=dev
ARG WERFBOEK_COMMIT=onbekend
ARG BOUWDATUM
ENV WERFBOEK_VERSIE=${WERFBOEK_VERSIE} \
    WERFBOEK_COMMIT=${WERFBOEK_COMMIT} \
    WERFBOEK_BOUWDATUM=${BOUWDATUM} \
    DOTNET_CLI_TELEMETRY_OPTOUT=1
WORKDIR /app
RUN mkdir -p /data/bestanden && chown "$APP_UID" /data/bestanden
USER $APP_UID

# ---------- api ----------
FROM runtime AS api
COPY --from=build /out/api .
ENV ASPNETCORE_HTTP_PORTS=8080
EXPOSE 8080
ENTRYPOINT ["dotnet", "Werfboek.Api.dll"]

# ---------- worker ----------
FROM runtime AS worker
COPY --from=build /out/worker .
ENTRYPOINT ["dotnet", "Werfboek.Worker.dll"]

# ---------- migrate ----------
FROM mcr.microsoft.com/dotnet/runtime-deps:${DOTNET_VERSION} AS migrate
WORKDIR /app
COPY --from=build /out/efbundle ./efbundle
USER $APP_UID
# MIGRATIE_CONNECTIE wordt door compose meegegeven (databasegebruiker werfboek_migrator)
ENTRYPOINT ["sh", "-c", "exec ./efbundle --connection \"$MIGRATIE_CONNECTIE\""]
