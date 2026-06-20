# Build the Vite SPA, then serve static dist via nginx. The API origin is injected into config.js
# at build time so LIVE mode points at your deployed API (overrides the committed default).
FROM node:20-alpine AS build
WORKDIR /app
COPY package*.json ./
RUN npm ci || npm install
COPY . .
RUN npm run build
ARG APPIDO_API_BASE=""
RUN printf 'window.APPIDO_API_BASE = "%s";\n' "$APPIDO_API_BASE" > dist/config.js

FROM nginx:1.27-alpine
COPY --from=build /app/dist /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
