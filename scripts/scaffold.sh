#!/usr/bin/env bash
# Maakt de lege projectstructuur aan: backend (onion) en frontend. Eén keer draaien, in fase 0.
#
#   ./scripts/scaffold.sh             backend + frontend
#   ./scripts/scaffold.sh backend
#   ./scripts/scaffold.sh frontend
#
# Pakketten worden in hun laatste stabiele versie toegevoegd. Daarna zet je in fase 0
# Central Package Management op (Directory.Packages.props) — zie CLAUDE.md.

source "$(dirname "$0")/lib/common.sh"

WAT="${1:-alles}"

scaffold_backend() {
  vereist dotnet
  local B="$WB_ROOT/backend"
  [[ -e "$B/Werfboek.slnx" ]] && die "backend/Werfboek.slnx bestaat al."
  mkdir -p "$B" && cd "$B"

  local sdk
  sdk="$(dotnet --version)"
  [[ "$sdk" == 10.* ]] || die ".NET 10 SDK nodig (gevonden: $sdk)."

  titel "Solution en globale instellingen"
  dotnet new globaljson --sdk-version "$sdk" --roll-forward latestFeature
  dotnet new sln -n Werfboek --format slnx
  dotnet new editorconfig
  dotnet new gitignore
  cat > Directory.Build.props <<'EOF'
<Project>
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
    <LangVersion>latest</LangVersion>
    <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
    <AnalysisLevel>latest</AnalysisLevel>
    <EnforceCodeStyleInBuild>true</EnforceCodeStyleInBuild>
    <GenerateDocumentationFile>false</GenerateDocumentationFile>
    <Deterministic>true</Deterministic>
    <InvariantGlobalization>false</InvariantGlobalization>
  </PropertyGroup>
</Project>
EOF

  titel "Projecten (onion)"
  dotnet new classlib -n Werfboek.Domain         -o src/Werfboek.Domain
  dotnet new classlib -n Werfboek.Application    -o src/Werfboek.Application
  dotnet new classlib -n Werfboek.Infrastructure -o src/Werfboek.Infrastructure
  dotnet new web      -n Werfboek.Api            -o src/Werfboek.Api
  dotnet new worker   -n Werfboek.Worker         -o src/Werfboek.Worker
  rm -f src/*/Class1.cs

  dotnet new install xunit.v3.templates >/dev/null
  local t
  for t in Domain Application Infrastructure Api Architecture; do
    dotnet new xunit3 -n "Werfboek.$t.Tests" -o "tests/Werfboek.$t.Tests"
    rm -f "tests/Werfboek.$t.Tests/UnitTest1.cs"
  done

  dotnet sln add src/*/*.csproj tests/*/*.csproj

  titel "Verwijzingen: altijd naar binnen"
  dotnet add src/Werfboek.Application    reference src/Werfboek.Domain
  dotnet add src/Werfboek.Infrastructure reference src/Werfboek.Application
  dotnet add src/Werfboek.Api            reference src/Werfboek.Application src/Werfboek.Infrastructure
  dotnet add src/Werfboek.Worker         reference src/Werfboek.Application src/Werfboek.Infrastructure
  dotnet add tests/Werfboek.Domain.Tests         reference src/Werfboek.Domain
  dotnet add tests/Werfboek.Application.Tests    reference src/Werfboek.Application
  dotnet add tests/Werfboek.Infrastructure.Tests reference src/Werfboek.Infrastructure
  dotnet add tests/Werfboek.Api.Tests            reference src/Werfboek.Api
  dotnet add tests/Werfboek.Architecture.Tests   reference src/Werfboek.Api src/Werfboek.Worker

  titel "Pakketten"
  add() { local p="$1"; shift; for pkg in "$@"; do dotnet add "$p" package "$pkg" >/dev/null && log "  $p ← $pkg"; done; }
  add src/Werfboek.Application    FluentValidation FluentValidation.DependencyInjectionExtensions
  add src/Werfboek.Infrastructure Npgsql.EntityFrameworkCore.PostgreSQL Microsoft.EntityFrameworkCore.Design \
                                  Microsoft.AspNetCore.Identity.EntityFrameworkCore \
                                  Hangfire.Core Hangfire.PostgreSql QuestPDF Anthropic MailKit
  add src/Werfboek.Api            Microsoft.AspNetCore.OpenApi Scalar.AspNetCore Serilog.AspNetCore \
                                  Hangfire.AspNetCore AspNetCore.HealthChecks.NpgSql
  add src/Werfboek.Worker         Hangfire.AspNetCore Serilog.Extensions.Hosting Serilog.Sinks.Console
  local tp
  for tp in tests/*/; do add "${tp%/}" Shouldly NSubstitute Bogus coverlet.collector; done
  add tests/Werfboek.Infrastructure.Tests Testcontainers.PostgreSql Testcontainers.XunitV3
  add tests/Werfboek.Api.Tests            Testcontainers.PostgreSql Testcontainers.XunitV3 Microsoft.AspNetCore.Mvc.Testing
  add tests/Werfboek.Architecture.Tests   TngTech.ArchUnitNET.xUnitV3

  titel "Lokale tools (dotnet-ef, sonarscanner)"
  dotnet new tool-manifest
  dotnet tool install dotnet-ef
  dotnet tool install dotnet-sonarscanner

  titel "Controle"
  dotnet build Werfboek.slnx -c Release
  ok "Backend aangemaakt in backend/"
}

scaffold_frontend() {
  vereist node npm
  local F="$WB_ROOT/frontend"
  [[ -e "$F/package.json" ]] && die "frontend/package.json bestaat al."
  mkdir -p "$F/src" "$F/e2e" "$F/public" && cd "$F"

  titel "Frontend: Vite + React + TypeScript"
  cat > package.json <<'EOF'
{
  "name": "werfboek-web",
  "private": true,
  "version": "0.0.0",
  "type": "module",
  "scripts": {
    "dev": "vite",
    "build": "tsc -b && vite build",
    "preview": "vite preview",
    "lint": "eslint . --max-warnings 0",
    "typecheck": "tsc -b --noEmit",
    "test": "vitest",
    "test:coverage": "vitest run --coverage",
    "e2e": "playwright test"
  }
}
EOF
  npm install --save react react-dom @tanstack/react-query @tanstack/react-router openapi-fetch \
    react-hook-form zod @hookform/resolvers motion lucide-react
  # TypeScript 5.9: nog niet elk pakket (typescript-eslint, openapi-typescript) ondersteunt 6.x/7.x.
  # Verhoog later, als "npm install typescript@latest" zonder conflicten lukt.
  npm install --save-dev typescript@~5.9 vite @vitejs/plugin-react @types/react @types/react-dom \
    tailwindcss @tailwindcss/vite vite-plugin-pwa @tanstack/router-plugin \
    vitest @vitest/coverage-v8 jsdom @testing-library/react @testing-library/jest-dom @testing-library/user-event msw \
    @playwright/test openapi-typescript \
    eslint @eslint/js typescript-eslint eslint-plugin-react-hooks eslint-plugin-react-refresh globals prettier

  cat > tsconfig.json <<'EOF'
{
  "compilerOptions": {
    "target": "ES2022",
    "lib": ["ES2023", "DOM", "DOM.Iterable"],
    "module": "ESNext",
    "moduleResolution": "bundler",
    "jsx": "react-jsx",
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "noUnusedLocals": true,
    "noUnusedParameters": true,
    "noFallthroughCasesInSwitch": true,
    "skipLibCheck": true,
    "isolatedModules": true,
    "noEmit": true,
    "types": ["vitest/globals", "@testing-library/jest-dom"],
    "baseUrl": ".",
    "paths": { "@/*": ["src/*"] }
  },
  "include": ["src", "e2e", "vite.config.ts", "playwright.config.ts"]
}
EOF

  cat > vite.config.ts <<'EOF'
/// <reference types="vitest/config" />
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'
import { VitePWA } from 'vite-plugin-pwa'
import { fileURLToPath, URL } from 'node:url'

export default defineConfig({
  plugins: [
    react(),
    tailwindcss(),
    VitePWA({
      registerType: 'autoUpdate',
      manifest: {
        name: 'Werfboek',
        short_name: 'Werfboek',
        lang: 'nl-BE',
        theme_color: '#1F2A37',
        background_color: '#111418',
        display: 'standalone',
        start_url: '/',
        icons: [],
      },
    }),
  ],
  resolve: { alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) } },
  server: { proxy: { '/api': 'http://localhost:8080' } },
  test: {
    environment: 'jsdom',
    globals: true,
    setupFiles: ['./src/test-setup.ts'],
    include: ['src/**/*.test.{ts,tsx}'],
    coverage: { provider: 'v8', reporter: ['text', 'lcov'], include: ['src/**'], exclude: ['src/lib/api/generated/**'] },
  },
})
EOF

  cat > playwright.config.ts <<'EOF'
import { defineConfig, devices } from '@playwright/test'

const smoke = !!process.env.E2E_SMOKE

export default defineConfig({
  testDir: './e2e',
  grep: smoke ? /@smoke/ : undefined,
  fullyParallel: true,
  retries: process.env.CI ? 1 : 0,
  use: {
    baseURL: process.env.E2E_BASE_URL ?? 'http://localhost:8080',
    trace: 'retain-on-failure',
    locale: 'nl-BE',
    timezoneId: 'Europe/Brussels',
  },
  projects: [
    { name: 'gsm', use: { ...devices['iPhone 15'] } },
    { name: 'laptop', use: { ...devices['Desktop Chrome'] } },
  ],
})
EOF

  cat > eslint.config.js <<'EOF'
import js from '@eslint/js'
import globals from 'globals'
import reactHooks from 'eslint-plugin-react-hooks'
import reactRefresh from 'eslint-plugin-react-refresh'
import tseslint from 'typescript-eslint'

export default tseslint.config(
  { ignores: ['dist', 'coverage', 'playwright-report', 'src/lib/api/generated'] },
  {
    extends: [js.configs.recommended, ...tseslint.configs.strict],
    files: ['**/*.{ts,tsx}'],
    languageOptions: { globals: globals.browser },
    plugins: { 'react-hooks': reactHooks, 'react-refresh': reactRefresh },
    rules: {
      ...reactHooks.configs.recommended.rules,
      'react-refresh/only-export-components': ['warn', { allowConstantExport: true }],
    },
  },
)
EOF

  cat > index.html <<'EOF'
<!doctype html>
<html lang="nl-BE">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover" />
    <meta name="theme-color" content="#1F2A37" />
    <title>Werfboek</title>
  </head>
  <body>
    <div id="root"></div>
    <script type="module" src="/src/main.tsx"></script>
  </body>
</html>
EOF

  mkdir -p src/lib src/app
  cat > src/index.css <<'EOF'
@import "tailwindcss";
EOF
  cat > src/test-setup.ts <<'EOF'
import '@testing-library/jest-dom/vitest'
EOF
  cat > src/lib/geld.ts <<'EOF'
const opmaak = new Intl.NumberFormat('nl-BE', { style: 'currency', currency: 'EUR' })

/** Bedrag in centen → "€ 1.234,56" */
export function formatGeld(centen: number): string {
  return opmaak.format(centen / 100)
}
EOF
  cat > src/lib/geld.test.ts <<'EOF'
import { formatGeld } from './geld'

describe('formatGeld', () => {
  it('toont centen als Belgisch bedrag', () => {
    expect(formatGeld(123456)).toMatch(/1\.234,56/)
  })
})
EOF
  cat > src/app/App.tsx <<'EOF'
export function App() {
  return (
    <main className="min-h-dvh grid place-items-center p-6">
      <h1 className="text-3xl font-bold">Werfboek</h1>
    </main>
  )
}
EOF
  cat > src/main.tsx <<'EOF'
import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { App } from './app/App'
import './index.css'

const root = document.getElementById('root')
if (!root) throw new Error('#root ontbreekt')
createRoot(root).render(
  <StrictMode>
    <App />
  </StrictMode>,
)
EOF
  cat > e2e/start.spec.ts <<'EOF'
import { test, expect } from '@playwright/test'

test('startpagina toont Werfboek @smoke', async ({ page }) => {
  await page.goto('/')
  await expect(page.getByRole('heading', { name: 'Werfboek' })).toBeVisible()
})
EOF
  cat > .gitignore <<'EOF'
node_modules
dist
coverage
playwright-report
test-results
*.local
EOF

  titel "Controle"
  npm run lint
  npm run typecheck
  npm run test:coverage
  npm run build
  ok "Frontend aangemaakt in frontend/"
}

case "$WAT" in
  backend)  scaffold_backend ;;
  frontend) scaffold_frontend ;;
  alles)    scaffold_backend; scaffold_frontend ;;
  *)        sed -n '2,10p' "$0"; exit 1 ;;
esac
