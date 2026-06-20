# Build + run the Next.js landing. NEXT_PUBLIC_* must exist at build time (inlined into the client
# bundle); APPIDO_API_BASE is used server-side at runtime (also passed as a build arg for safety).
FROM node:20-alpine
WORKDIR /app
COPY package*.json ./
RUN npm ci || npm install
COPY . .
ARG NEXT_PUBLIC_APP_URL
ARG APPIDO_API_BASE
ENV NEXT_PUBLIC_APP_URL=$NEXT_PUBLIC_APP_URL
ENV APPIDO_API_BASE=$APPIDO_API_BASE
RUN npm run build
ENV NODE_ENV=production
ENV PORT=3000
EXPOSE 3000
CMD ["npm", "run", "start"]
